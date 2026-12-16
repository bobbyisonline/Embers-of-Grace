extends SceneTree
## Arm and leg centrelines of the helmeted suit, in metres at 1.83 m tall
func _initialize():
	var root: Node = (load("res://assets/models/aldric_armour/knight-breastplate.glb") as PackedScene).instantiate()
	var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0]
	var vs := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		vs.append_array(mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	var k := 1.83 / 0.555
	var y := 0.0
	while y < 1.83:
		var outer := []  # |x| > 0.2 m: arms (above hips)
		var ax := 0.0; var az := 0.0; var an := 0; var lx := 0.0; var ln := 0; var lz := 0.0
		var mn := 9.0; var mx := -9.0
		for v in vs:
			var p := v * k
			if p.y >= y and p.y < y + 0.04:
				mn = min(mn, p.x); mx = max(mx, p.x)
				if p.x < -0.2: ax += p.x; az += p.z; an += 1
				if p.x < 0.0 and p.x > -0.2: lx += p.x; lz += p.z; ln += 1
		print("y=%.2f  x[%.2f,%.2f]  rightarm(x<-.2) n=%d c=(%.3f,%.3f)  right-of-centre n=%d c=(%.3f,%.3f)" % [y, mn, mx, an, ax / max(an, 1), az / max(an, 1), ln, lx / max(ln, 1), lz / max(ln, 1)])
		y += 0.04
	root.free()
	quit()
