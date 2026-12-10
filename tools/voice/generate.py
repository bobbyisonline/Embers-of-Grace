"""Generates the game's voices with Kokoro, a free text-to-speech model that runs on this PC.

    generate.py audition OUT.html        a page comparing the voice options for each character
    generate.py make OUT_DIR [speaker..] a WAV for every line that has no recording yet (--all: every line)

tools/voice/cast.json lists each character's options and which one is picked. An option has:
    voice   a Kokoro voice, or a blend such as "bm_george:0.5+bm_lewis:0.5"
    speed   1 is normal, lower is slower
    pitch   1 is unchanged, lower is deeper (the speed stays as set)
    pause   seconds of silence for "..." (0.5 if left out)
    rest    seconds of silence between sentences (Kokoro's own timing if left out)
    volume  1 is normal

Needs Python 3.10-3.13 with kokoro-onnx and scipy. The model files are looked for in
~/.cache/embers-voice/models, or the folder named by KOKORO_MODELS.
"""
import base64
import html
import io
import json
import os
import re
import sys
from fractions import Fraction
from pathlib import Path

import numpy as np
from kokoro_onnx import Kokoro
from scipy.io import wavfile
from scipy.signal import resample_poly

from list_lines import all_lines, has_recording

HERE = Path(__file__).resolve().parent
MODELS = Path(os.environ.get("KOKORO_MODELS", Path.home() / ".cache" / "embers-voice" / "models"))
LINES_PER_CLIP = 2   # lines per audition clip

# Written one way, spoken another
SAY = {
    "1349": "thirteen forty-nine",
    "LORD HAVE MERCY ON US": "Lord have mercy on us",
    "STAITHE, 2.": "Staithe, two miles.",
    "GOD LIVES THERE": "God lives there",
    "\n": " ",
}


class Booth:
    def __init__(self):
        self.kokoro = Kokoro(str(MODELS / "kokoro-v1.0.onnx"), str(MODELS / "voices-v1.0.bin"))

    def style(self, spec):
        if "+" not in spec:
            return self.kokoro.get_voice_style(spec)
        parts = [p.split(":") for p in spec.split("+")]
        return sum(self.kokoro.get_voice_style(name) * float(w) for name, w in parts).astype(np.float32)

    def speak(self, text, option):
        for written, spoken in SAY.items():
            text = text.replace(written, spoken)
        pitch = option.get("pitch", 1.0)
        # Played back faster or slower to shift the pitch, so ask for the opposite speed first
        # Kokoro runs straight through "...", so speak the pieces separately with silence between
        pieces = []
        rate = 24000
        text = text.replace("...", "\u2026")
        if "rest" in option:
            text = re.sub(r"(?<=[.?!]) +", "\n", text)
        chunks = re.split("([\u2026\n])", text)   # part, break, part, break, part ...
        for i, part in enumerate(chunks[::2]):
            mark = chunks[i * 2 - 1] if i > 0 else ""
            if i > 0:
                # A line that opens with "..." only needs a short breath
                seconds = option["rest"] if mark == "\n" else option.get("pause", 0.5) * (1.0 if pieces else 0.5)
                pieces.append(np.zeros(int(rate * seconds * pitch)))   # the pitch shift below undoes this
            part = part.strip()
            if not any(c.isalnum() for c in part):
                continue
            if part[-1].isalnum() and i * 2 + 1 < len(chunks):
                part += ","   # trailing off, not finishing
            spoken, rate = self.kokoro.create(part, voice=self.style(option["voice"]),
                                              speed=option.get("speed", 1.0) / pitch, lang="en-gb")
            pieces.append(np.asarray(spoken, dtype=np.float64).reshape(-1))
        audio = np.concatenate(pieces)
        if pitch != 1.0:
            ratio = Fraction(1 / pitch).limit_denominator(100)
            audio = resample_poly(audio, ratio.numerator, ratio.denominator)
        loud = audio[np.abs(audio) > 0.02]
        if len(loud):
            audio = audio * (0.12 * option.get("volume", 1.0) / np.sqrt((loud ** 2).mean()))
        audio = np.tanh(audio / 0.9) * 0.9
        edge = int(rate * 0.01)
        audio[:edge] *= np.linspace(0, 1, edge)
        audio[-edge:] *= np.linspace(1, 0, edge)
        return np.concatenate([audio, np.zeros(int(rate * 0.1))]), rate


def write_wav(target, audio, rate):
    wavfile.write(target, rate, np.round(audio * 32767).astype(np.int16))


def audition(out, cast):
    booth = Booth()
    by_speaker = {}
    for _, speaker, text, _ in all_lines():
        by_speaker.setdefault(speaker, []).append(text)
    rows = []
    for speaker, role in cast.items():
        # The lines closest to a comfortable length say the most about a voice
        lines = sorted(by_speaker[speaker], key=lambda t: abs(len(t) - 90))[:LINES_PER_CLIP]
        clips = []
        for name, option in role["options"].items():
            parts = []
            for text in lines:
                audio, rate = booth.speak(text, option)
                parts += [audio, np.zeros(int(rate * 0.35))]
            clip = np.concatenate(parts)
            buf = io.BytesIO()
            write_wav(buf, clip, rate)
            print(f"{speaker:15} {name}  {len(clip) / rate:4.1f}s  {option['voice']}")
            checked = " checked" if name == role["pick"] else ""
            clips.append(
                f'<label><input type="radio" name="{html.escape(speaker)}" value="{name}"{checked}> {name}</label>'
                f'<audio controls preload="metadata" src="data:audio/wav;base64,{base64.b64encode(buf.getvalue()).decode()}"></audio>')
        quote = " ".join(html.escape(t) for t in lines)
        rows.append(f"<section><h2>{html.escape(speaker)}</h2><p>{quote}</p>"
                    + "".join(f'<div class="clip">{c}</div>' for c in clips) + "</section>")
    page = (HERE / "audition.html").read_text(encoding="utf-8").replace("<!--ROLES-->", "\n".join(rows))
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    Path(out).write_text(page, encoding="utf-8")


def make(out_dir, cast, speakers, everything):
    booth = Booth()
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / ".gdignore").touch()
    for key, speaker, text, _ in all_lines():
        if (speakers and speaker not in speakers) or (has_recording(key) and not everything):
            continue
        role = cast[speaker]
        audio, rate = booth.speak(text, role["options"][role["pick"]])
        write_wav(out_dir / f"{key}.wav", audio, rate)
        print(f"{key}  {len(audio) / rate:4.1f}s  {text[:60]}")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--all"]
    if len(args) < 2 or args[0] not in ("audition", "make"):
        sys.exit(__doc__)
    sys.stdout.reconfigure(encoding="utf-8")
    casting = json.loads((HERE / "cast.json").read_text(encoding="utf-8"))
    if args[0] == "audition":
        audition(args[1], casting)
    else:
        make(args[1], casting, args[2:], "--all" in sys.argv)
