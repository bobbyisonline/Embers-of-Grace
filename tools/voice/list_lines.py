"""Lists every line that can be voiced, with the file name its recording needs.

    python tools/voice/list_lines.py [OUT.csv]

The names must match voice_key() in autoload/Sound.gd.
"""
import csv
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VOICE_DIR = ROOT / "assets" / "voice"


def voice_key(speaker, text):
    return f"{speaker.lower().replace(' ', '_')}_{hashlib.md5(text.encode('utf-8')).hexdigest()[:8]}"


def all_lines():
    """Yields (file name, speaker, text, where it's used), each recording once"""
    seen = set()
    found = []
    for path in sorted((ROOT / "data" / "cutscenes").glob("*.json")):
        for card in json.loads(path.read_text(encoding="utf-8"))["cards"]:
            if not card.get("title"):
                # The heading is read first; must match spoken_text() in scripts/cutscene/Cutscene.gd
                text = f"{card['heading']}. ... {card['text']}" if "heading" in card else card["text"]
                found.append(("Narrator", text, path.stem))
    for path in sorted((ROOT / "data" / "dialogue").glob("*.json")):
        for scene, lines in json.loads(path.read_text(encoding="utf-8")).items():
            for line in lines:
                if "text" in line:
                    found.append((line.get("speaker", "Narrator"), line["text"], scene))
    for speaker, text, where in found:
        key = voice_key(speaker, text)
        if key not in seen and any(c.isalpha() for c in text):   # nothing to say in "..."
            seen.add(key)
            yield key, speaker, text, where


def has_recording(key):
    return any((VOICE_DIR / f"{key}.{ext}").exists() for ext in ("ogg", "mp3", "wav", "res"))


if __name__ == "__main__":
    rows = list(all_lines())
    if len(sys.argv) > 1:
        with open(sys.argv[1], "w", newline="", encoding="utf-8-sig") as f:
            out = csv.writer(f)
            out.writerow(["file", "speaker", "line", "scene", "recorded"])
            out.writerows([*row, "yes" if has_recording(row[0]) else ""] for row in rows)
    print(f"{len(rows)} lines, {sum(has_recording(r[0]) for r in rows)} recorded")
