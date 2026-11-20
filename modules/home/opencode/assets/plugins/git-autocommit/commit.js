// Git-часть автокоммита. Без opencode-API, чтобы проверялась обычным
// node (commit.test.js): репозиторий, состояние, коммит, текст запроса.

import { execFileSync } from "node:child_process"
import { existsSync, lstatSync, readFileSync } from "node:fs"
import { join } from "node:path"

const TIMEOUT = 30_000

function git(root, args, input) {
  return execFileSync("git", ["-C", root, ...args], {
    encoding: "utf8",
    input,
    timeout: TIMEOUT,
    stdio: [ "pipe", "pipe", "pipe" ],
  })
}

function tryGit(root, args, input) {
  try {
    return git(root, args, input)
  } catch {
    return null
  }
}

export function repoRoot(dir) {
  const out = tryGit(dir, [ "rev-parse", "--show-toplevel" ])
  return out ? out.trim() : null
}

// По умолчанию включено; `git config opencode.autocommit false`
// в репозитории выключает.
export function isEnabled(root) {
  const out = tryGit(root, [ "config", "--bool", "opencode.autocommit" ])
  return out === null || out.trim() !== "false"
}

// Коммит во время merge/rebase/cherry-pick может завершить чужую
// операцию, поэтому такие состояния пропускаем.
export function guard(root) {
  const dir = tryGit(root, [ "rev-parse", "--absolute-git-dir" ])
  if (!dir) return "не git-репозиторий"
  for (const name of [
    "MERGE_HEAD",
    "rebase-merge",
    "rebase-apply",
    "CHERRY_PICK_HEAD",
    "REVERT_HEAD",
    "BISECT_LOG",
  ]) {
    if (existsSync(join(dir.trim(), name))) return name
  }
  return null
}

// Карта «путь -> отпечаток содержимого» всех грязных файлов.
// null вместо отпечатка: файла нет (удалён или это старая сторона
// переименования).
export function capture(root) {
  const out = tryGit(root, [ "status", "--porcelain=v1", "-z", "--untracked-files=all" ])
  if (out === null) return null

  const parts = out.split("\0")
  const records = []
  for (let i = 0; i < parts.length; i++) {
    const raw = parts[i]
    if (raw.length < 4) continue
    const xy = raw.slice(0, 2)
    if (xy.includes("U")) continue
    const from = xy[0] === "R" || xy[0] === "C" ? parts[++i] : undefined
    records.push({ path: raw.slice(3), from, untracked: xy === "??" })
  }

  const files = records
    .map((record) => record.path)
    .filter((path) => {
      try {
        return lstatSync(join(root, path)).isFile()
      } catch {
        return false
      }
    })
  // shortcut: имена с переводом строки сломают --stdin-paths, таких файлов нет
  const hashes = files.length > 0 ? tryGit(root, [ "hash-object", "--stdin-paths" ], files.join("\n") + "\n") : ""
  const byPath = new Map(files.map((path, i) => [ path, (hashes ?? "").split("\n")[i] ?? null ]))

  const state = new Map()
  for (const record of records) {
    state.set(record.path, {
      hash: byPath.get(record.path) ?? null,
      untracked: record.untracked,
      from: record.from,
    })
    if (record.from) state.set(record.from, { hash: null, untracked: false, from: undefined })
  }
  return state
}

// Только то, что появилось или изменилось за ход. Файлы, ставшие
// чистыми (например, пользователь закоммитил их сам), не трогаем.
export function changed(base, now) {
  if (!base || !now) return []
  const out = []
  for (const [ path, value ] of now) {
    const before = base.get(path)
    if (!before || before.hash !== value.hash) out.push({ path, ...value })
  }
  return out
}

export function commit(root, entries, message) {
  const paths = entries.map((entry) => entry.path)
  const all = [ ...new Set([ ...paths, ...entries.map((entry) => entry.from).filter(Boolean) ]) ]
  tryGit(root, [ "add", "-A", "--", ...paths ])
  const out = tryGit(root, [ "commit", "-m", message, "--", ...all ])
  if (out === null) throw new Error("git commit не прошёл")
  return out
}

function head(path, lines = 40) {
  try {
    return readFileSync(path, "utf8").split("\n").slice(0, lines).join("\n").replace(/\0/g, "")
  } catch {
    return ""
  }
}

export function promptFor(root, entries) {
  const tracked = entries.filter((entry) => !entry.untracked).map((entry) => entry.path)
  let diff = tracked.length > 0 ? tryGit(root, [ "diff", "--no-color", "HEAD", "-U2", "--", ...tracked ]) ?? "" : ""
  if (!diff && tracked.length > 0) diff = tryGit(root, [ "diff", "--no-color", "-U2", "--", ...tracked ]) ?? ""
  for (const entry of entries.filter((item) => item.untracked)) {
    diff += `\nnew file: ${entry.path}\n${head(join(root, entry.path))}\n`
  }
  const log = tryGit(root, [ "log", "-5", "--format=%s", "--no-color" ]) ?? ""
  const clipped = diff.length > 12_000 ? `${diff.slice(0, 12_000)}\n… (обрезано)` : diff

  return [
    "Ниже изменения, которые агент только что сделал в git-репозитории.",
    "Напиши одну строку сообщения коммита на русском в стиле Conventional Commits",
    "(fix:, feat:, refactor:, docs:, chore:, test:).",
    "Не длиннее 72 символов, без кавычек, без markdown, без точки в конце.",
    "Опиши, что изменено и зачем, а не просто список файлов.",
    "",
    "Последние сообщения коммитов:",
    log.trim(),
    "",
    "Изменения:",
    clipped,
    "",
    "Ответ — только строка коммита.",
  ].join("\n")
}
