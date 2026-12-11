"""Records the game's voices with Qwen3-TTS, a free text-to-speech model that runs on this PC's graphics card.

    generate.py OUT_DIR [--chapter chapter2] [--all] [speaker..]

Makes a WAV for every line that has no recording yet (--all: every line), then pack.gd puts them in the game.

Who they are:   "voice" in tools/voice/cast.json describes each character. Characters who aren't in it are skipped.
How they say it: "voice" on the line in data/dialogue, in plain English:
    {"speaker": "Linnet", "text": "Yes. Don't tell Papa.", "voice": "Whispering a secret, being brave."}

The model plays the same description a little differently every time, so a character can drift into someone else.
A character with "steady" in cast.json can't: every line copies their clip <name>_voice.wav in tools/voice/anchors, and
"steady" is what they say in it. The catch is that they ignore the directions on the lines. For everyone else, each line is recorded several times, and the take that sounds most like the character's clips in
tools/voice/anchors is kept. An anchor named after a line (perrin_262d0376.wav) is also used as that line's recording,
so to keep a take for good, copy it there. A character with no anchor gets one the first time they speak.

Needs Python 3.12 with qwen-tts and a CUDA build of PyTorch, and about 6 GB of graphics memory. The models are looked
for in ~/.cache/embers-voice/qwen/models, or the folder named by QWEN_TTS_MODELS.
"""
import argparse
import gc
import json
import os
from pathlib import Path

import numpy as np
import soundfile as sf
import torch
from qwen_tts import Qwen3TTSModel

from list_lines import all_lines, has_recording

HERE = Path(__file__).resolve().parent
ANCHORS = HERE / "anchors"
MODELS = Path(os.environ.get("QWEN_TTS_MODELS", Path.home() / ".cache" / "embers-voice" / "qwen" / "models"))
TAKES = 8
# Said once by each new character, to settle what they sound like
FIRST_WORDS = "I've walked this road before. It was a long time ago, and there were more people on it then."


def load(kind):
    folder = next(MODELS.glob(f"hub/*Qwen3-TTS-12Hz-1.7B-{kind}/snapshots/*"))
    return Qwen3TTSModel.from_pretrained(str(folder), device_map="cuda:0", dtype=torch.bfloat16, attn_implementation="sdpa")


def unload(model):
    del model
    gc.collect()
    torch.cuda.empty_cache()


def slug(speaker):
    return speaker.lower().replace(" ", "_")


def perform(model, text, instruct, takes, seed):
    torch.manual_seed(seed)
    torch.cuda.manual_seed_all(seed)
    wavs, rate = model.generate_voice_design(text=[text] * takes, language=["English"] * takes, instruct=[instruct] * takes)
    return [np.asarray(w, dtype=np.float32) for w in wavs], rate


def copy_voice(model, clip, says, text, takes, seed):
    audio, rate = sf.read(clip, dtype="float32")
    prompt = model.create_voice_clone_prompt(ref_audio=(audio, rate), ref_text=says, x_vector_only_mode=False)
    torch.manual_seed(seed)
    torch.cuda.manual_seed_all(seed)
    wavs, rate = model.generate_voice_clone(text=[text] * takes, language=["English"] * takes, voice_clone_prompt=prompt * takes)
    return [np.asarray(w, dtype=np.float32) for w in wavs], rate


def voiceprint(model, audio, rate):
    prompt = model.create_voice_clone_prompt(ref_audio=(audio, rate), ref_text=None, x_vector_only_mode=True)[0]
    return prompt.ref_spk_embedding.float().cpu().numpy().ravel()


def unit(v):
    return v / np.linalg.norm(v)


def finish(audio, rate):
    """Trims the silence, and evens out the loudness while leaving a whisper quieter than a shout"""
    n = rate // 50
    level = np.array([np.sqrt((audio[i:i + n] ** 2).mean()) for i in range(0, len(audio) - n, n)])
    on = np.flatnonzero(level > level.max() * 0.02)
    audio = audio[max(on[0] * n - rate // 50, 0):(on[-1] + 1) * n + rate // 10].astype(np.float64)
    loud = np.sqrt((audio[np.abs(audio) > 0.02] ** 2).mean())
    audio = np.tanh(audio * (0.12 / loud) ** 0.75 / 0.9) * 0.9
    edge = rate // 100
    audio[:edge] *= np.linspace(0, 1, edge)
    audio[-edge * 3:] *= np.linspace(1, 0, edge * 3)
    return np.concatenate([audio, np.zeros(rate // 10)])


def main():
    args = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    args.add_argument("out", type=Path)
    args.add_argument("speakers", nargs="*")
    args.add_argument("--chapter")
    args.add_argument("--all", action="store_true")
    args = args.parse_args()
    cast = json.loads((HERE / "cast.json").read_text(encoding="utf-8"))
    takes_dir = args.out / "takes"
    takes_dir.mkdir(parents=True, exist_ok=True)
    (args.out / ".gdignore").touch()
    ANCHORS.mkdir(exist_ok=True)

    todo = []
    for key, speaker, text, _, how in all_lines(args.chapter):
        if (args.speakers and speaker not in args.speakers) or (has_recording(key) and not args.all):
            continue
        if speaker not in cast:
            print(f"Skipped, {speaker} isn't in cast.json: {text}")
        else:
            todo.append((key, speaker, text, how))

    # Every take of every line
    model = load("VoiceDesign")
    for speaker in {t[1]: 0 for t in todo}:
        if not list(ANCHORS.glob(slug(speaker) + "_*.wav")):
            says = cast[speaker].get("steady")
            takes, rate = perform(model, says or FIRST_WORDS, cast[speaker]["voice"] + ("" if says else " Plain and quiet."), 1, 7)
            sf.write(ANCHORS / f"{slug(speaker)}_voice.wav", takes[0], rate)
    for n, (key, speaker, text, how) in enumerate(todo, 1):
        if "steady" in cast[speaker]:
            continue   # done below, by the model that copies voices
        if (ANCHORS / f"{key}.wav").exists() or (takes_dir / f"{key}_{TAKES - 1}.wav").exists():
            continue   # already have it, or picking up where an earlier run stopped
        takes, rate = perform(model, text, f"{cast[speaker]['voice']} {how}".strip(), TAKES, 100)
        for i, take in enumerate(takes):
            sf.write(takes_dir / f"{key}_{i}.wav", take, rate)
        print(f"[{n}/{len(todo)}] {speaker}: {text}", flush=True)
    unload(model)
    model = None

    # Keep the take that sounds most like the character
    model = load("Base")
    prints = {f: voiceprint(model, *sf.read(f, dtype="float32")) for f in sorted(ANCHORS.glob("*.wav"))}
    # All voiceprints are mostly alike. What tells people apart is how they differ from the cast's average.
    by_speaker = {s: [p for f, p in prints.items() if f.name.startswith(slug(s) + "_")] for s in cast}
    average = np.mean([np.mean(p, axis=0) for p in by_speaker.values() if p], axis=0)
    report = []
    for key, speaker, text, _ in todo:
        if (ANCHORS / f"{key}.wav").exists():
            audio, rate = sf.read(ANCHORS / f"{key}.wav", dtype="float32")
            likeness = others = None
        else:
            if "steady" in cast[speaker]:
                copies, rate = copy_voice(model, ANCHORS / f"{slug(speaker)}_voice.wav", cast[speaker]["steady"], text, TAKES, 100)
                for i, take in enumerate(copies):
                    sf.write(takes_dir / f"{key}_{i}.wav", take, rate)
            takes = [sf.read(takes_dir / f"{key}_{i}.wav", dtype="float32") for i in range(TAKES)]
            usual = np.median([len(a) for a, _ in takes])
            scored = []
            for i, (a, rate) in enumerate(takes):
                if not 0.65 * usual < len(a) < 1.5 * usual:
                    continue   # dropped words, or rambled on
                mine = unit(voiceprint(model, a, rate) - average)
                like = {s: np.mean([mine @ unit(p - average) for p in ps]) for s, ps in by_speaker.items() if ps}
                scored.append((like[speaker], -i, like))
            likeness, best, like = max(scored, key=lambda s: s[:2])
            others = max(v for s, v in like.items() if s != speaker)
            audio, rate = takes[-best]
        sf.write(args.out / f"{key}.wav", finish(audio, rate), rate, subtype="PCM_16")
        report.append({"key": key, "speaker": speaker, "text": text, "seconds": round(len(audio) / rate, 2),
                       "likeness": None if likeness is None else round(float(likeness), 2),
                       "closest_other": None if others is None else round(float(others), 2)})
    (args.out / "report.json").write_text(json.dumps(report, indent=1, ensure_ascii=False), encoding="utf-8")
    for r in sorted((r for r in report if r["likeness"] is not None), key=lambda r: r["likeness"]):
        print(f"{r['likeness']:5.2f} (closest other {r['closest_other']:5.2f}) {r['seconds']:4.1f}s  {r['speaker']}: {r['text']}")
    print(f"{len(report)} lines")


if __name__ == "__main__":
    main()
