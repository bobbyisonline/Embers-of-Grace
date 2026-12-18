# Dialogue portraits

These PNGs are baked from the 3D character models by `tools/portraits/portrait_bake.gd`
(head-and-shoulders shot of each rigged figure on a tinted backdrop). After changing a
character's model, rerun it so their portrait follows:

    Godot --path . res://tools/portraits/PortraitBake.tscn [-- --only=perrin]
    Godot --headless --path . --import

Aldric's in-game suit is helmeted, so his portrait is built separately by `tools/portraits/aldric_face.gd`: a realistic (MakeHuman) bare head with
painted wrinkles, tan and a scar, a beard shell built from the head's own jaw and cheek triangles (`_bw` weights), and the plate gorget and pauldrons. Add a speaker with a row in `BUSTS` in the
script and a `"portrait"` id in `data/characters.json`. To use hand-painted art instead, just
overwrite the PNG.

Drop an illustrated portrait here as `<id>.png` and the dialogue box uses it instead of
the generated pixel placeholder. Ids are set per speaker in `data/characters.json`:

aldric, elara, wat, maud, gravedigger, brigand_hungry, brigand_thin, sick_man, osric

- Square images, head and shoulders, at least 296x296 px (shown at 148 px; 2x for sharpness).
- Open the project in the Godot editor once after adding files so it imports them.
