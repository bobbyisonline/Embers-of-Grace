extends Node3D

## Bakes Aldric's plate suit (a static sculpt) onto the animation library's skeleton:
##   Godot --path . res://tools/BakePlateRig.tscn [-- --preview=C:/some/folder]
## Writes assets/models/aldric/plate_mesh.res and plate_skin.res. Each vertex is bound
## to the nearest of the skeleton's bone segments, measured against how thick the body
## is there (a torso is wider than an arm), and blended with the next nearest at joints,
## so the plates mostly move rigidly. With --preview, renders the suit in its bind pose
## and through a sword attack, to check the fit.

const SUIT := "res://assets/models/aldric_armour/knight-breastplate.glb"
const UAL := "res://assets/models/ual/UAL1_Standard.glb"
const OUT := "res://assets/models/aldric/"

## [bone, end (child bone, or a length along the bone's +Y), body radius there (m)].
## The torso's are the armour's, not the body's: thinner, and the breast- and backplate
## were seeded by nothing, so the arms' labels flooded over them and the plates
## ballooned out when the arms swung.
const SEGMENTS := [
	["pelvis", "spine_01", 0.2], ["spine_01", "spine_02", 0.21], ["spine_02", "spine_03", 0.21],
	["spine_03", "neck_01", 0.21], ["neck_01", "Head", 0.09], ["Head", 0.22, 0.12],
	["clavicle_l", "upperarm_l", 0.07], ["upperarm_l", "lowerarm_l", 0.075],
	["lowerarm_l", "hand_l", 0.065], ["hand_l", "middle_01_l", 0.06],
	["clavicle_r", "upperarm_r", 0.07], ["upperarm_r", "lowerarm_r", 0.075],
	["lowerarm_r", "hand_r", 0.065], ["hand_r", "middle_01_r", 0.06],
	["thigh_l", "calf_l", 0.095], ["calf_l", "foot_l", 0.075], ["foot_l", "ball_l", 0.06], ["ball_l", "ball_leaf_l", 0.05],
	["thigh_r", "calf_r", 0.095], ["calf_r", "foot_r", 0.075], ["foot_r", "ball_r", 0.06], ["ball_r", "ball_leaf_r", 0.05],
]

const TORSO := ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01"]

## The scan is one welded surface: the arms' plates are joined to the torso's and the
## thighs' where they touch in its stance. Triangles joining an "arm" bone's vertices to a
## "body" bone's are cut (they'd stretch into a web as the arm swings away), and the
## weights aren't smoothed across the cut. The clavicles are neither: the shoulder bends.
static func _kind(bone: String) -> String:
	for a in ["upperarm", "lowerarm", "hand"]:
		if bone.begins_with(a):
			return "arm"
	if bone.begins_with("clavicle"):
		return ""
	return "body"

func _ready() -> void:
	var preview := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preview="):
			preview = arg.substr(10)

	var ual: Node3D = (load(UAL) as PackedScene).instantiate()
	add_child(ual)
	var sk: Skeleton3D = ual.find_child("Skeleton3D", true, false)
	sk.get_node("Mannequin").free()
	PlateRig.fit(sk)
	PlateRig.pose_to_suit(sk)

	# The skeleton's bones as segments, in the suit's stance
	var segs := []
	for s in SEGMENTS:
		var b := sk.find_bone(s[0])
		var g := sk.get_bone_global_pose(b)
		var end: Vector3
		if s[1] is String:
			end = sk.get_bone_global_pose(sk.find_bone(s[1])).origin
		else:
			end = g.origin + g.basis.y.normalized() * float(s[1])
		# Torso bones don't compete with each other for a seed: neighbours along the spine
		# are always about as near as each other, so no breastplate vertex was ever seeded
		var group: String = "torso" if s[0] in TORSO else s[0]
		segs.append([b, g.origin, end, float(s[2]), group, _kind(s[0])])

	var suit_root: Node3D = (load(SUIT) as PackedScene).instantiate()
	var src: MeshInstance3D = suit_root.find_children("*", "MeshInstance3D", true, false)[0]
	var k := PlateRig.HEIGHT / src.mesh.get_aabb().size.y
	var mesh := ArrayMesh.new()
	for si in src.mesh.get_surface_count():
		var arr: Array = src.mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		bones.resize(vs.size() * 4)
		weights.resize(vs.size() * 4)
		for vi in vs.size():
			vs[vi] = vs[vi] * k
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var got := _surface_weights(segs, vs, idx)
		var ws: Array = got[0]
		arr[Mesh.ARRAY_INDEX] = got[1]
		for vi in vs.size():
			var best: Array = ws[vi]
			for q in 4:
				bones[vi * 4 + q] = best[q][0]
				weights[vi * 4 + q] = best[q][1]
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_NORMAL] = ns
		arr[Mesh.ARRAY_BONES] = bones
		arr[Mesh.ARRAY_WEIGHTS] = weights
		if arr[Mesh.ARRAY_TANGENT] != null and (arr[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty():
			arr[Mesh.ARRAY_TANGENT] = null
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(si, src.mesh.surface_get_material(si))

	# Bound in the suit's stance: each bind undoes its bone's pose there
	var skin := Skin.new()
	for b in sk.get_bone_count():
		skin.add_named_bind(sk.get_bone_name(b), sk.get_bone_global_pose(b).affine_inverse())
	print("bake: ", ResourceSaver.save(mesh, OUT + "plate_mesh.res"), " ", ResourceSaver.save(skin, OUT + "plate_skin.res"))
	suit_root.free()

	if preview == "":
		get_tree().quit()
		return
	await _preview(ual, sk, load(OUT + "plate_mesh.res"), load(OUT + "plate_skin.res"), preview)
	get_tree().quit()

## Weights spread over the surface: vertices that are plainly part of one limb (close
## to its bone, and much further from any other) seed it, and each limb's label floods
## outward along the mesh's edges, so a hip plate the hand happens to hang beside stays
## the hip's. The labels are then smoothed along the surface, which blends them at joints.
## Pieces no seed reaches fall back to the nearest bone.
static func _surface_weights(segs: Array, vs: PackedVector3Array, idx: PackedInt32Array) -> Array:
	## Returns [weights per vertex, the index array with the cut triangles gone]
	var kind := {}
	for sg in segs:
		kind[sg[0]] = sg[5]
	var n := vs.size()
	# Weld duplicates (UV seams) so the flood crosses them
	var weld := PackedInt32Array()
	weld.resize(n)
	var at := {}
	for i in n:
		var key := Vector3i((vs[i] * 2000.0).round())
		if not at.has(key):
			at[key] = i
		weld[i] = at[key]
	var nbr := []
	nbr.resize(n)
	for i in n:
		nbr[i] = []                # plain Arrays: a Packed array in an Array is copied on read
	if idx.is_empty():
		idx.resize(n)
		for i in n: idx[i] = i
	for t in range(0, idx.size(), 3):
		for e in 3:
			var a := weld[idx[t + e]]
			var b := weld[idx[t + (e + 1) % 3]]
			if a != b:
				nbr[a].append(b)
				nbr[b].append(a)
	# Seeds, and the nearest-bone fallback
	var near := []
	near.resize(n)
	var label := PackedInt32Array()
	label.resize(n)
	label.fill(-1)
	var dist := PackedFloat64Array()
	dist.resize(n)
	dist.fill(INF)
	var heap := []   # [distance, vertex]
	for i in n:
		if weld[i] != i:
			continue
		var d := _distances(segs, vs[i])
		near[i] = d
		var rival: Array = d[1]
		for e in d:
			if e[2] != d[0][2]:
				rival = e
				break
		if d[0][1] < 1.1 and rival[1] > d[0][1] * 1.6:
			label[i] = d[0][0]
			dist[i] = 0.0
			heap.append([0.0, i])
	print("bake: ", n, " vertices, ", heap.size(), " seeds  t=", Time.get_ticks_msec())
	# Flood (Dijkstra over the welded edges)
	var h := _Heap.new(heap)
	while not h.empty():
		var top: Array = h.pop()
		var i: int = top[1]
		if top[0] > dist[i]:
			continue
		for j in nbr[i]:
			var nd: float = dist[i] + vs[i].distance_to(vs[j])
			if nd < dist[j]:
				dist[j] = nd
				label[j] = label[i]
				h.push([nd, j])
	# One-hot labels (or nearest-bone weights where unreached), smoothed along the surface
	print("bake: flooded t=", Time.get_ticks_msec())
	# A separate piece no seed reached (a loose plate) goes rigidly to the bone it is
	# nearest on average
	var pieces := 0
	var sizes := []
	for i in n:
		if weld[i] != i or label[i] >= 0:
			continue
		var piece := [i]
		label[i] = -2
		var q := 0
		while q < piece.size():
			for j in nbr[piece[q]]:
				if label[j] == -1:
					label[j] = -2
					piece.append(j)
			q += 1
		var sum := {}
		for v in piece:
			for e in near[v]:
				sum[e[0]] = sum.get(e[0], 0.0) + e[1]
		var bone := -1
		for b in sum:
			if bone < 0 or sum[b] < sum[bone]:
				bone = b
		for v in piece:
			label[v] = bone
		pieces += 1
		sizes.append(piece.size())
	sizes.sort()
	print("bake: ", pieces, " loose pieces bound whole; largest ", sizes.slice(-8), " singles ", sizes.count(1))
	# Specks: a vertex whose neighbours are mostly the other side of the arm/body line
	# joins them (else it'd be cut loose as a shard)
	for it in 6:
		var flips := {}
		for i in n:
			if weld[i] != i or kind.get(label[i], "") == "":
				continue
			var tally := {}
			for j in nbr[i]:
				var kj: String = kind.get(label[j], "")
				if kj != "":
					tally[kj] = tally.get(kj, 0) + 1
			var mine: String = kind[label[i]]
			var other := "body" if mine == "arm" else "arm"
			if tally.get(other, 0) > tally.get(mine, 0):
				for j in nbr[i]:
					if kind.get(label[j], "") == other:
						flips[i] = label[j]
						break
		for i in flips:
			label[i] = flips[i]
		if flips.is_empty():
			break
	# Cut where an arm's plates meet the body's
	var apart := func(a: int, b: int) -> bool:
		var ka: String = kind.get(label[a], "")
		var kb: String = kind.get(label[b], "")
		return ka != "" and kb != "" and ka != kb
	var kept := PackedInt32Array()
	var cut := 0
	for t in range(0, idx.size(), 3):
		var a := weld[idx[t]]
		var b := weld[idx[t + 1]]
		var c := weld[idx[t + 2]]
		if apart.call(a, b) or apart.call(b, c) or apart.call(a, c):
			cut += 1
			continue
		kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
	print("bake: cut ", cut, " of ", idx.size() / 3, " triangles between arms and body")
	idx.resize(kept.size())
	for q in kept.size():
		idx[q] = kept[q]
	for i in n:
		if weld[i] == i:
			nbr[i] = (nbr[i] as Array).filter(func(j): return not apart.call(i, j))
	var w := []
	w.resize(n)
	for i in n:
		if weld[i] == i:
			w[i] = {label[i]: 1.0}
	for it in 4:
		var nw := []
		nw.resize(n)
		for i in n:
			if weld[i] != i:
				continue
			var acc: Dictionary = (w[i] as Dictionary).duplicate()
			var nb: Array = nbr[i]
			for j in nb:
				for b in (w[j] as Dictionary):
					acc[b] = acc.get(b, 0.0) + w[j][b] / nb.size()
			nw[i] = acc
		w = nw
	print("bake: smoothed t=", Time.get_ticks_msec())
	var out := []
	out.resize(n)
	for i in n:
		out[i] = _top4(w[weld[i]])
	return [out, idx]

static func _top4(d: Dictionary) -> Array:
	var items := []
	for b in d:
		items.append([b, d[b]])
	items.sort_custom(func(x, y): return x[1] > y[1])
	var total := 0.0
	var out := []
	for q in 4:
		if q < items.size():
			out.append([items[q][0], items[q][1]])
			total += items[q][1]
		else:
			out.append([0, 0.0])
	for q in 4:
		out[q][1] /= total
	return out

## [bone, distance over the body's radius] for every segment, nearest first
static func _distances(segs: Array, p: Vector3) -> Array:
	var found := []
	for s in segs:
		var a: Vector3 = s[1]
		var ab: Vector3 = s[2] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
		found.append([s[0], maxf(p.distance_to(a + ab * t) / float(s[3]), 0.05), s[4]])
	found.sort_custom(func(x, y): return x[1] < y[1])
	return found

static func _blend(found: Array) -> Dictionary:
	var out := {}
	for q in 4:
		var wq := pow(found[0][1] / found[q][1], 10.0)
		if wq >= 0.03:
			out[found[q][0]] = wq
	return out

class _Heap:
	var a: Array
	func _init(items: Array) -> void:
		a = []
		for x in items:
			push(x)
	func empty() -> bool:
		return a.is_empty()
	func push(x: Array) -> void:
		a.append(x)
		var i := a.size() - 1
		while i > 0:
			var p := (i - 1) / 2
			if a[p][0] <= a[i][0]:
				break
			var t = a[p]; a[p] = a[i]; a[i] = t
			i = p
	func pop() -> Array:
		var top: Array = a[0]
		var last: Array = a.pop_back()
		if not a.is_empty():
			a[0] = last
			var i := 0
			while true:
				var l := i * 2 + 1
				var r := l + 1
				var m := i
				if l < a.size() and a[l][0] < a[m][0]: m = l
				if r < a.size() and a[r][0] < a[m][0]: m = r
				if m == i:
					break
				var t = a[m]; a[m] = a[i]; a[i] = t
				i = m
		return top

## The four nearest segments, [bone, weight]: distance over the body's radius there,
## weighted steeply so a plate follows one bone except near a joint
static func _nearest(segs: Array, p: Vector3) -> Array:
	var found := []
	for s in segs:
		var a: Vector3 = s[1]
		var ab: Vector3 = s[2] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
		var d := p.distance_to(a + ab * t) / float(s[3])
		found.append([s[0], maxf(d, 0.05)])
	found.sort_custom(func(x, y): return x[1] < y[1])
	var out := []
	var total := 0.0
	for q in 4:
		var w := pow(found[0][1] / found[q][1], 10.0)
		if w < 0.03:
			w = 0.0
		out.append([found[q][0], w])
		total += w
	for q in 4:
		out[q][1] /= total
	return out

func _preview(ual: Node3D, sk: Skeleton3D, mesh: Mesh, skin: Skin, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.skin = skin
	sk.add_child(mi)
	mi.skeleton = mi.get_path_to(sk)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#2a2a30")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)
	sun.look_at_from_position(Vector3(3, 4, 4), Vector3(0, 1, 0))
	var cam := Camera3D.new()
	cam.fov = 35.0
	add_child(cam)
	cam.look_at_from_position(Vector3(2.2, 1.4, 4.2), Vector3(0, 0.95, 0))
	await _shot(dir + "/bind.png")
	cam.look_at_from_position(Vector3(4.8, 1.1, 0), Vector3(0, 0.95, 0))
	await _shot(dir + "/bind_side.png")
	cam.look_at_from_position(Vector3(2.2, 1.4, 4.2), Vector3(0, 0.95, 0))
	var ap: AnimationPlayer = ual.find_child("AnimationPlayer", true, false)
	for clip in ["Sword_Idle", "Sword_Attack"]:
		var a := ap.get_animation(clip)
		for i in 6:
			ap.play(clip)
			ap.seek(a.length * i / 6.0, true)
			ap.pause()
			await _shot("%s/%s_%d.png" % [dir, clip, i])

func _shot(path: String) -> void:
	for i in 3:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path)
