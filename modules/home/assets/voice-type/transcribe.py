"""Распознавание речи из raw PCM (s16, моно, 16 кГц) для голосового ввода.

Формат записи совпадает с тем, что пишет
`pw-record --raw --rate 16000 --channels 1 --format s16`, поэтому
никакой WAV-обвязки здесь не нужно: numpy читает файл как есть.

Коды возврата:
    0 — текст распознан, он напечатан в stdout
    2 — неверные аргументы
    3 — вставить нечего: тишина, слишком коротко или мусор от модели
    1 — прочая ошибка
"""

import argparse
import os
import sys
import unicodedata

import numpy as np

# Потолок тишины: VAD и так выкинет пустые сегменты, но без этих
# проверок мы бы потратили несколько секунд на заведомо пустой файл.
MIN_SECONDS = 0.5
MIN_RMS = 3e-4

SAMPLE_RATE = 16000

# На тишине whisper выдаёт не пустоту, а уверенные фразы
# ("Спасибо за просмотр", "Please subscribe"). В документе такая
# вставка хуже, чем её отсутствие, поэтому отсекаем.
JUNK = (
    "спасибо за просмотр",
    "спасибо что слушали",
    "пожалуйста подпишитесь",
    "не забудьте подписаться",
    "смотрите новые видео",
    "субтитры предоставлены",
    "субтитры сделаны",
    "благодарю за внимание",
    "thank you",
    "thanks for watching",
    "please subscribe",
    "see you next time",
)

# Начальный промпт: заставляет модель ставить знаки препинания и
# заглавные буквы там, где диктовка — обычный текст, а не ответ
# на вопрос. Без него фразы выходят капсом без точек.
DEFAULT_PROMPT = (
    "Распознавание русской диктовки, обычный текст для редактора. "
    "Знаки препинания, заглавные буквы, абзацы."
)


def fold(text):
    """Текст без регистра и знаков препинания — для сравнения."""
    normalized = unicodedata.normalize("NFC", text).lower()
    return " ".join("".join(c if c.isalnum() else " " for c in normalized).split())


JUNK_KEYS = frozenset(fold(item) for item in JUNK)


def read_pcm(path):
    """raw PCM -> float32 в диапазоне -1..1."""
    samples = np.fromfile(path, dtype="<i2")
    if samples.size == 0:
        return np.zeros(0, dtype=np.float32)
    return samples.astype(np.float32) / 32768.0


def clean(text):
    """Схлопнуть переносы, убрать края, поправить первую букву."""
    text = " ".join(text.split())
    if not text:
        return ""
    head = text[0]
    if head.isalpha() and head.islower():
        text = head.upper() + text[1:]
    return text.strip()


def load_model(name, threads):
    from faster_whisper import WhisperModel

    cache = os.environ.get("VOICE_TYPE_CACHE") or os.path.expanduser("~/.cache")
    return WhisperModel(
        name,
        device="cpu",
        compute_type=os.environ.get("VOICE_TYPE_COMPUTE_TYPE", "int8"),
        cpu_threads=max(1, threads),
        download_root=os.path.join(cache, "voice-type", "huggingface"),
    )


def parse_args(argv):
    parser = argparse.ArgumentParser(
        prog="voice-type-transcribe",
        description="Распознать речь из raw PCM (s16, mono, 16 кГц)",
    )
    parser.add_argument(
        "audio",
        nargs="?",
        help="путь к raw PCM; не нужен вместе с --preload",
    )
    parser.add_argument(
        "--model",
        default=os.environ.get("VOICE_TYPE_MODEL", "base"),
        help="tiny | base | small или путь к модели",
    )
    parser.add_argument(
        "--lang",
        default=os.environ.get("VOICE_TYPE_LANG", "ru"),
        help="код языка или auto",
    )
    parser.add_argument(
        "--threads",
        type=int,
        default=int(os.environ.get("VOICE_TYPE_THREADS", "4")),
        help="потоков ctranslate2",
    )
    parser.add_argument(
        "--preload",
        action="store_true",
        help="только скачать и загрузить модель, аудио не читать",
    )
    return parser.parse_args(argv)


def main(argv):
    for stream in (sys.stdout, sys.stderr):
        # В пользовательском systemd-юните нет локали, и обычный
        # print() кириллицу не выведет.
        stream.reconfigure(encoding="utf-8")

    args = parse_args(argv)
    model = load_model(args.model, args.threads)

    if args.preload:
        print(args.model)
        return 0

    if not args.audio:
        print("не указан файл с записью", file=sys.stderr)
        return 2

    audio = read_pcm(args.audio)
    seconds = audio.size / SAMPLE_RATE
    if seconds < MIN_SECONDS:
        print("запись слишком короткая: {:.2f} с".format(seconds), file=sys.stderr)
        return 3
    if float(np.sqrt(np.mean(np.square(audio)))) < MIN_RMS:
        print("микрофон молчит", file=sys.stderr)
        return 3

    segments, _info = model.transcribe(
        audio,
        language=None if args.lang == "auto" else args.lang,
        # Диктовка — короткие фразы, перебор гипотез тут не нужен.
        beam_size=1,
        best_of=1,
        temperature=0.0,
        # Без этого модель цепляется за собственные предыдущие слова и
        # на второй фразе начинает повторять первую.
        condition_on_previous_text=False,
        vad_filter=True,
        vad_parameters={
            "min_silence_duration_ms": 400,
            "speech_pad_ms": 200,
        },
        initial_prompt=os.environ.get("VOICE_TYPE_PROMPT", DEFAULT_PROMPT),
        no_speech_threshold=0.6,
    )
    text = clean("".join(segment.text for segment in segments))

    if len(text) < 2:
        print("речь не распознана", file=sys.stderr)
        return 3
    if fold(text) in JUNK_KEYS:
        print("похоже на мусор: {}".format(text), file=sys.stderr)
        return 3

    print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
