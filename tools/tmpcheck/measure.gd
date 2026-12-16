extends SceneTree
func _hist(verts: PackedVector3Array, label: String, lo: float, hi: float, step: float):
	var y := lo
	while y < hi:
		var mnx := 1e9; var mxx := -1e9; var mnz := 1e9; var mxz := -1e9; var n := 0
		for v in verts:
			if v.y >= y and v.y < y + step:
				mnx = min(mnx, v.x); mxx = max(mxx, v.x); mnz = min(mnz, v.z); mxz = max(mxz, v.z); n += 1
		if n > 0: print(label, " y=%.3f x[%.3f,%.3f] z[%.3f,%.3f] n=%d" % [y, mnx, mxx, mnz, mxz, n])
		y += step
func _initialize():
	var mesh: ArrayMesh = load("res://assets/models/aldric_head/aldric.obj")
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		var nm: String = m.resource_name if m else ""
		if "skin" in nm or "cauasian" in nm or "caucasian" in nm:
			var verts: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			_hist(verts, "body", 1.2, 1.95, 0.025)
	var scn: PackedScene = load("res://assets/models/aldric_armour/knight-breastplate.glb")
	var root := scn.instantiate()
	var mis := root.find_children("*", "MeshInstance3D", true, false)
	for mi in mis:
		var xf: Transform3D = (mi as MeshInstance3D).transform
		var p := mi.get_parent()
		while p and p != root:
			if p is Node3D: xf = p.transform * xf
			p = p.get_parent()
		var mm: Mesh = mi.mesh
		var all := PackedVector3Array()
		for s in mm.get_surface_count():
			for v in mm.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]: all.append(xf * v)
		_hist(all, "suit", 0.0, 0.6, 0.02)
	quit()
