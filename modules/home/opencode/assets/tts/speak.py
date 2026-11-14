"""Озвучка последнего ответа агента в сессии opencode.

Локальный Piper: текст берётся через API opencode, синтез идёт потоком
в pw-play. Повторный запуск останавливает текущую озвучку.

Пути к piper/pw-play/opencode и модели приходят из обёртки
(writeShellApplication в modules/home/opencode/default.nix).
"""

import json
import os
import re
import signal
import sqlite3
import subprocess
import sys
from pathlib import Path

PIPER = os.environ["PIPER"]
PW_PLAY = os.environ["PW_PLAY"]
VOICE = os.environ["VOICE"]

PID_FILE = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / "opencode-tts.pid"
MAX_CHARS = 8000


def stop_running() -> bool:
    """Возвращает True, если предыдущая озвучка была остановлена."""
    try:
        pid = int(PID_FILE.read_text().strip())
        cmdline = Path(f"/proc/{pid}/cmdline").read_bytes().decode("utf-8", "replace")
    except (OSError, ValueError):
        PID_FILE.unlink(missing_ok=True)
        return False
    if "speak.py" not in cmdline:
        PID_FILE.unlink(missing_ok=True)
        return False
    try:
        os.killpg(pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    PID_FILE.unlink(missing_ok=True)
    return True


def fetch_last_text(session_id: str) -> str:
    """Последнее завершённое сообщение ассистента с текстовыми частями.

    Читаем локальную БД, а не `opencode api`: CLI обрезает JSON на ~250 КБ,
    если stdout — не файл (проверено). Чтение WAL-базы на ходу безопасно.
    """
    db = (
        Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
        / "opencode/opencode.db"
    )
    try:
        conn = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
    except sqlite3.Error:
        return ""
    try:
        rows = conn.execute(
            "select data from session_message"
            " where session_id=? and type='assistant'"
            " order by seq desc limit 50",
            (session_id,),
        ).fetchall()
    finally:
        conn.close()
    for (raw,) in rows:
        try:
            message = json.loads(raw)
        except ValueError:
            continue
        if not message.get("time", {}).get("completed"):
            continue
        parts = [
            part.get("text", "")
            for part in message.get("content", [])
            if part.get("type") == "text"
        ]
        text = "\n".join(part for part in parts if part.strip())
        if text:
            return text
    return ""


def clean(text: str) -> str:
    """Убирает markdown и символы, которые синтезатор читает мусором."""
    text = re.sub(r"```.*?```", "", text, flags=re.S)
    text = re.sub(r"`([^`]*)`", r"\1", text)
    text = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", text)
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"https?://\S+", "", text)
    text = re.sub(r"^\s*\|.*\|\s*$", "", text, flags=re.M)
    text = re.sub(r"^\s*[-+*]\s+", "", text, flags=re.M)
    text = re.sub(r"^\s*[-*_]{3,}\s*$", "", text, flags=re.M)
    text = re.sub(r"^\s*#+\s*", "", text, flags=re.M)
    text = re.sub(r"<[^>]+>", "", text)
    text = re.sub(r"[*_#>]+", "", text)
    # Всё, что не буквы, цифры и обычная пунктуация (эмодзи, стрелки, рамки).
    text = re.sub(r"[^\w\s.,!?;:()\-–—«»\"'…№]", "", text)
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r"\n{3,}", "\n\n", text)
    return text.strip()[:MAX_CHARS]


def sample_rate() -> int:
    try:
        cfg = json.loads(Path(VOICE + ".json").read_text())
        return int(cfg["audio"]["sample_rate"])
    except (OSError, ValueError, KeyError, TypeError):
        return 22050


def main() -> int:
    if stop_running():
        return 0
    if len(sys.argv) < 2:
        return 2
    text = clean(fetch_last_text(sys.argv[1]))
    if not text:
        return 3

    # Два ядра и низкий приоритет: на этом ThinkPad синтез всё равно
    # быстрее реального времени, а остальная система не тормозит.
    try:
        os.sched_setaffinity(0, {0, 1})
    except OSError:
        pass
    os.nice(10)

    try:
        os.setsid()
    except OSError:
        # Уже лидер группы (например, запуск из интерактивного шелла):
        # killpg тогда бьёт ровно по этой группе.
        pass
    PID_FILE.write_text(str(os.getpid()))
    try:
        piper = subprocess.Popen(  # noqa: S603
            [PIPER, "-m", VOICE, "--output-raw"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
        )
        player = subprocess.Popen(  # noqa: S603
            [
                PW_PLAY,
                "--raw",
                "--rate",
                str(sample_rate()),
                "--channels",
                "1",
                "--format",
                "s16",
                "-",
            ],
            stdin=piper.stdout,
        )
        piper.stdout.close()
        piper.stdin.write(text.encode())
        piper.stdin.close()
        player.wait()
        piper.wait()
    finally:
        PID_FILE.unlink(missing_ok=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
