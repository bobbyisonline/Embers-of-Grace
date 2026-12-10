# Voice recordings

A spoken line, caption or cutscene card plays a recording from here if there is one; otherwise it's just text.

Files are named `<speaker>_<code>` (`.ogg`, `.mp3` or `.wav`), where the code comes from the exact text. If you reword
a line, its old recording stops playing instead of saying the wrong words. Captions and cutscenes use the speaker `Narrator`.

To get the list of every line with its file name, as a spreadsheet to record from:

```powershell
python tools/voice/list_lines.py voice_lines.csv
```

After adding files, open the project in the Godot editor once so it imports them.

## Generating voices

The voices are generated on this PC with Kokoro (free, Apache 2.0). The tools live outside the repo in `~/.cache/embers-voice`.
Each character's voice is set in `tools/voice/cast.json`; change `"pick"` or add an option.

```powershell
$py = "$env:USERPROFILE\.cache\embers-voice\venv\Scripts\python.exe"
$godot = "$env:USERPROFILE\Godot_v4.5.1-stable_win64.exe\Godot_v4.5.1-stable_win64_console.exe"

# A page to compare the options for each character
& $py tools/voice/generate.py audition builds/voice_auditions.html

# Voice every line that has no recording yet (add --all to redo every line), then pack them for the game
& $py tools/voice/generate.py make builds/voice
& $godot --headless --path . -s tools/voice/pack.gd -- builds/voice
```

Empty `builds/voice` before changing voices, so old takes aren't packed again. A recording you drop in as `.ogg`, `.mp3`
or `.wav` is used instead of the generated one.
