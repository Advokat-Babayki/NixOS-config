// Самопроверка git-части на настоящем временном репозитории:
// node commit.test.js

import assert from "node:assert/strict"
import { execFileSync } from "node:child_process"
import { mkdtempSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { capture, changed, commit, guard, isEnabled, promptFor, repoRoot } from "./commit.js"

const dir = mkdtempSync(join(tmpdir(), "git-autocommit-"))
const git = (...args) => execFileSync("git", [ "-C", dir, ...args ], { encoding: "utf8" }).trim()
const write = (name, text) => writeFileSync(join(dir, name), text)

try {
  git("init", "-q")
  git("config", "user.email", "test@local")
  git("config", "user.name", "test")
  write("a.txt", "a\n")
  write("b.txt", "b\n")
  git("add", ".")
  git("commit", "-qm", "init")

  assert.equal(repoRoot(dir), dir)
  assert.equal(guard(dir), null)
  assert.equal(isEnabled(dir), true)

  // Чистый репозиторий: ни одного изменения.
  const clean = capture(dir)
  assert.equal(clean.size, 0)

  // Правка, новый файл и удаление за один ход.
  write("a.txt", "aa\n")
  write("c.txt", "c\n")
  rmSync(join(dir, "b.txt"))
  const entries = changed(clean, capture(dir)).sort((x, y) => x.path.localeCompare(y.path))
  assert.deepEqual(entries.map((entry) => entry.path), [ "a.txt", "b.txt", "c.txt" ])
  assert.equal(entries.find((entry) => entry.path === "c.txt").untracked, true)

  const prompt = promptFor(dir, entries)
  assert.match(prompt, /new file: c\.txt/)
  assert.match(prompt, /Последние сообщения коммитов:\ninit/)

  commit(dir, entries, "test: первый")
  assert.equal(git("log", "-1", "--format=%s"), "test: первый")
  assert.equal(git("status", "--porcelain"), "")

  // Чужой staged-файл не должен попасть в коммит агента.
  write("d.txt", "d\n")
  git("add", "d.txt")
  const staged = capture(dir)
  write("a.txt", "aaa\n")
  const second = changed(staged, capture(dir))
  assert.deepEqual(second.map((entry) => entry.path), [ "a.txt" ])
  commit(dir, second, "test: второй")
  assert.equal(git("status", "--porcelain"), "A  d.txt")

  // Переименование коммитится вместе со старой стороной.
  const beforeRename = capture(dir)
  git("mv", "a.txt", "a2.txt")
  const rename = changed(beforeRename, capture(dir))
  assert.deepEqual(rename.map((entry) => entry.path).sort(), [ "a.txt", "a2.txt" ])
  commit(dir, rename, "test: переименование")
  assert.equal(git("log", "-1", "--format=%s"), "test: переименование")
  assert.equal(git("status", "--porcelain"), "A  d.txt")
  assert.equal(git("log", "-1", "--name-status", "--format=").split("\n")[0], "R100\ta.txt\ta2.txt")

  // Выключатель на репозиторий.
  git("config", "opencode.autocommit", "false")
  assert.equal(isEnabled(dir), false)

  console.log("commit.test.js: ok")
} finally {
  rmSync(dir, { recursive: true, force: true })
}
