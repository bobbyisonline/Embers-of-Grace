# Music

Each area, battle and cutscene in `data/` names its track with `"music": "<id>"`, and the game plays
`assets/music/<id>`. Leave `"music"` out to keep the current track playing; `""` fades to silence.

| Track | Plays in |
|---|---|
| embers | Title screen, prologue |
| ditch_road | The Ditch Road |
| skirmish | The road fight, the river fight |
| ashby | Ashby |
| chapel | The chapel |
| nightfall | The night battle |
| dawn | The endings of both chapters |
| river_road | The River Road |
| staithe | Staithe |
| tollhouse | The tollhouse |
| bridge | The bridge battle |

**To replace a track,** drop in `<id>.ogg`, `.mp3` or `.wav`. It's used instead of the generated `.res`.

**To change a generated track,** edit the notes in `tools/music/compose.py`, then:

```powershell
python tools/music/compose.py builds/music
& "$env:USERPROFILE\Godot_v4.5.1-stable_win64.exe\Godot_v4.5.1-stable_win64_console.exe" --headless --path . -s tools/music/pack.gd -- builds/music
```

The generated tracks are original and synthesized from scratch, with no samples.
