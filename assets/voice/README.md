# Voice recordings

A spoken line plays a recording from here if there is one; otherwise it's just text.

Files are named `<speaker>_<code>` (`.ogg`, `.mp3` or `.wav`), where the code comes from the exact text. If you reword
a line, its old recording stops playing instead of saying the wrong words. Captions and cutscenes
aren't voiced.

To get the list of every line with its file name, as a spreadsheet to record from:

```powershell
python tools/voice/list_lines.py voice_lines.csv
```

After adding files, open the project in the Godot editor once so it imports them.

## Generating voices

The voices are generated on this PC's graphics card with Qwen3-TTS (free, Apache 2.0). The tools live outside the repo in
`~/.cache/embers-voice/qwen`. The sick man in Chapter 1 is the exception: his line was made with the previous tool, Kokoro, and kept.

- **Who they are:** `tools/voice/cast.json` describes each character's voice in plain English.
- **How they say a line:** `"voice"` on the line in `data/dialogue`, for example `"voice": "Whispering a secret, being brave."`
- **Staying the same person:** `tools/voice/anchors` holds the clips each character is matched against. Aldric and Father Osric
  are `"steady"`: every line copies one clip, so they never drift, but they ignore the directions on their lines.

```powershell
$py = "$env:USERPROFILE\.cache\embers-voice\qwen\venv\Scripts\python.exe"
$godot = "$env:USERPROFILE\Godot_v4.5.1-stable_win64.exe\Godot_v4.5.1-stable_win64_console.exe"

# Voice every line that has no recording yet, then pack them for the game
& $py tools/voice/generate.py builds/voice
& $godot --headless --path . -s tools/voice/pack.gd -- builds/voice
```

To redo one line, delete its recording here first. Add names to redo only those characters, `--chapter chapter2` for one
chapter, and `--all` to redo lines that already have a recording. Expect about 10 seconds a line. Every take is kept in
`builds/voice/takes`; if you prefer another one, copy it to `tools/voice/anchors/<file name>.wav` and run it again.

Empty `builds/voice` first, so old takes aren't used again. A recording you drop in as `.ogg`, `.mp3` or `.wav` is used
instead of the generated one.
