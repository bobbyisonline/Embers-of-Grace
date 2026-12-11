class_name PixelFont
extends RefCounted

## Hand-drawn pixel lettering, so words can sit inside the pixel art instead of over it.
##   TITLE: a broken, angular book-hand for the game's name (only the letters it needs), 15 rows,
##          x-height from row 5, ascenders and capitals from row 0.
##   CAPS:  small square capitals, 5x7, for signs and labels.
## mask() returns white pixels on transparent; color it however you like.

const TITLE := {
	"E": ["..XXXXXX.", ".XX....XX", "XX......X", "XX.......", "XX.......", "XX...X...", "XXXXXXX..", "XX...X...",
		"XX.......", "XX.......", "XX.......", "XX......X", "XX.....XX", ".XX..XXX.", "..XXXX..."],
	"G": ["..XXXXXX.", ".XX....XX", "XX......X", "XX.......", "XX.......", "XX.......", "XX.......", "XX...XXXX",
		"XX....XX.", "XX....XX.", "XX....XX.", "XX....XX.", "XX....XX.", ".XX..XXX.", "..XXXX..."],
	"m": ["", "", "", "", "", ".X...X...X", "XXX.XXX.XX", "XX.XXX.XXX", "XX..XX..XX", "XX..XX..XX",
		"XX..XX..XX", "XX..XX..XX", "XX..XX..XX", "XX..XX..XX", "X...X...XX"],
	"b": [".X....", "XX....", "XX....", "XX....", "XX....", "XX.X..", "XXXXX.", "XX..XX", "XX..XX", "XX..XX",
		"XX..XX", "XX..XX", "XX..XX", "XXXXX.", "XX.X.."],
	"e": ["", "", "", "", "", "..XX..", ".XXXX.", "XX..XX", "XX.XX.", "XXXX..", "XX....", "XX....", "XX...X",
		".XXXX.", "..XX.."],
	"r": ["", "", "", "", "", ".X.XX", "XXXX.", "XX...", "XX...", "XX...", "XX...", "XX...", "XX...", "XX...", "X...."],
	"s": ["", "", "", "", "", "..XXX.", ".XX.XX", "XX....", ".XX...", "..XX..", "...XX.", "....XX", "XX..XX",
		".XXXX.", "..XX.."],
	"o": ["", "", "", "", "", "..XX..", ".XXXX.", "XX..XX", "XX..XX", "XX..XX", "XX..XX", "XX..XX", "XX..XX",
		".XXXX.", "..XX.."],
	"f": ["..XXX.", ".XX.XX", "XX....", "XX....", "XX....", "XXXX..", "XX....", "XX....", "XX....", "XX....",
		"XX....", "XX....", "XX....", "XX....", "X....."],
	"a": ["", "", "", "", "", ".XXXX.", "X...XX", "....XX", ".XXXXX", "XX..XX", "XX..XX", "XX..XX", "XX.XXX",
		".XXXXX", "....XX"],
	"c": ["", "", "", "", "", "..XXXX", ".XXXX.", "XX....", "XX....", "XX....", "XX....", "XX....", "XX...X",
		".XXXX.", "..XXX."],
}
const TITLE_HEIGHT := 15

const CAPS := {
	"A": [".XXX.", "X...X", "X...X", "XXXXX", "X...X", "X...X", "X...X"],
	"B": ["XXXX.", "X...X", "X...X", "XXXX.", "X...X", "X...X", "XXXX."],
	"C": [".XXX.", "X...X", "X....", "X....", "X....", "X...X", ".XXX."],
	"D": ["XXXX.", "X...X", "X...X", "X...X", "X...X", "X...X", "XXXX."],
	"E": ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "XXXXX"],
	"F": ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "X...."],
	"G": [".XXX.", "X...X", "X....", "X.XXX", "X...X", "X...X", ".XXXX"],
	"H": ["X...X", "X...X", "X...X", "XXXXX", "X...X", "X...X", "X...X"],
	"I": ["XXX", ".X.", ".X.", ".X.", ".X.", ".X.", "XXX"],
	"J": ["..XXX", "...X.", "...X.", "...X.", "X..X.", "X..X.", ".XX.."],
	"K": ["X...X", "X..X.", "X.X..", "XX...", "X.X..", "X..X.", "X...X"],
	"L": ["X....", "X....", "X....", "X....", "X....", "X....", "XXXXX"],
	"M": ["X...X", "XX.XX", "X.X.X", "X.X.X", "X...X", "X...X", "X...X"],
	"N": ["X...X", "XX..X", "X.X.X", "X..XX", "X...X", "X...X", "X...X"],
	"O": [".XXX.", "X...X", "X...X", "X...X", "X...X", "X...X", ".XXX."],
	"P": ["XXXX.", "X...X", "X...X", "XXXX.", "X....", "X....", "X...."],
	"Q": [".XXX.", "X...X", "X...X", "X...X", "X.X.X", "X..X.", ".XX.X"],
	"R": ["XXXX.", "X...X", "X...X", "XXXX.", "X.X..", "X..X.", "X...X"],
	"S": [".XXXX", "X....", "X....", ".XXX.", "....X", "....X", "XXXX."],
	"T": ["XXXXX", "..X..", "..X..", "..X..", "..X..", "..X..", "..X.."],
	"U": ["X...X", "X...X", "X...X", "X...X", "X...X", "X...X", ".XXX."],
	"V": ["X...X", "X...X", "X...X", "X...X", "X...X", ".X.X.", "..X.."],
	"W": ["X...X", "X...X", "X...X", "X.X.X", "X.X.X", "XX.XX", "X...X"],
	"X": ["X...X", "X...X", ".X.X.", "..X..", ".X.X.", "X...X", "X...X"],
	"Y": ["X...X", "X...X", ".X.X.", "..X..", "..X..", "..X..", "..X.."],
	"Z": ["XXXXX", "....X", "...X.", "..X..", ".X...", "X....", "XXXXX"],
	"0": [".XXX.", "X...X", "X..XX", "X.X.X", "XX..X", "X...X", ".XXX."],
	"1": [".X.", "XX.", ".X.", ".X.", ".X.", ".X.", "XXX"],
	"2": [".XXX.", "X...X", "....X", "...X.", "..X..", ".X...", "XXXXX"],
	"3": ["XXXX.", "....X", "....X", ".XXX.", "....X", "....X", "XXXX."],
	"4": ["...X.", "..XX.", ".X.X.", "X..X.", "XXXXX", "...X.", "...X."],
	"5": ["XXXXX", "X....", "XXXX.", "....X", "....X", "X...X", ".XXX."],
	"6": [".XXX.", "X....", "X....", "XXXX.", "X...X", "X...X", ".XXX."],
	"7": ["XXXXX", "....X", "...X.", "..X..", ".X...", ".X...", ".X..."],
	"8": [".XXX.", "X...X", "X...X", ".XXX.", "X...X", "X...X", ".XXX."],
	"9": [".XXX.", "X...X", "X...X", ".XXXX", "....X", "....X", ".XXX."],
	",": ["..", "..", "..", "..", "..", ".X", "X."],
	".": [".", ".", ".", ".", ".", ".", "X"],
	"-": ["...", "...", "...", "XXX", "...", "...", "..."],
	"'": ["X", "X", ".", ".", ".", ".", "."],
}
const CAPS_HEIGHT := 7

static func _width(glyphs: Dictionary, ch: String) -> int:
	var rows: Array = glyphs.get(ch, [])
	var w := 0
	for r in rows:
		w = max(w, r.length())
	return w

## Width in pixels of text set in a face
static func measure(text: String, glyphs: Dictionary, spacing: int = 1, space: int = 4) -> int:
	var w := 0
	for i in text.length():
		var ch := text[i]
		w += space if ch == " " else _width(glyphs, ch if glyphs.has(ch) else ch.to_upper())
		if i < text.length() - 1:
			w += spacing
	return w

## White letters on a transparent image just big enough to hold them
static func mask(text: String, glyphs: Dictionary, spacing: int = 1, space: int = 4) -> Image:
	var height := TITLE_HEIGHT if glyphs.has("m") else CAPS_HEIGHT
	var img := Image.create(max(1, measure(text, glyphs, spacing, space)), height, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var x := 0
	for i in text.length():
		var ch := text[i]
		if ch == " ":
			x += space + spacing
			continue
		if not glyphs.has(ch):
			ch = ch.to_upper()
		var rows: Array = glyphs.get(ch, [])
		for y in rows.size():
			var row: String = rows[y]
			for cx in row.length():
				if row[cx] == "X":
					img.set_pixel(x + cx, y, Color.WHITE)
		x += _width(glyphs, ch) + spacing
	return img
