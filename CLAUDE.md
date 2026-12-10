# Embers of Grace

Godot 4.5.1 tactical RPG. Story content is JSON in `data/`; see `README.md`.

## Running the game

Godot isn't on PATH. Launch it in the background with:

```powershell
& "$env:USERPROFILE\Godot_v4.5.1-stable_win64.exe\Godot_v4.5.1-stable_win64_console.exe" --path .
```

**Relaunch after every change.** A running game doesn't pick up script changes. When you finish changing
and testing the game, stop the copy you launched, start a fresh one, and confirm its window is up before
telling the user it's ready. If the open copy is one the user started, ask before closing it: there is
no saving yet, so closing it loses their progress.
