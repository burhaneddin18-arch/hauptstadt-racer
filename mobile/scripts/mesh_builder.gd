class_name MeshBuilder
## Sammelt Vierecke je Material und baut daraus ein ArrayMesh mit Tangenten.

var v := {}
var n := {}
var t := {}
var uv := {}
var c := {}
var ix := {}

func _prep(m: String) -> void:
	if not v.has(m):
		v[m] = PackedVector3Array()
		n[m] = PackedVector3Array()
		t[m] = PackedFloat32Array()
		uv[m] = PackedVector2Array()
		c[m] = PackedColorArray()
		ix[m] = PackedInt32Array()

## Ecken gegen den Uhrzeigersinn (von vorne gesehen): links unten, rechts unten, rechts oben, links oben.
func quad(m: String, a: Vector3, b: Vector3, d: Vector3, e: Vector3, ua: Vector2, ub: Vector2, ud: Vector2, ue: Vector2, col := Color.WHITE) -> void:
	_prep(m)
	var nn := (b - a).cross(e - a)
	if nn.length_squared() < 1e-9:
		nn = (d - b).cross(e - b)
	nn = nn.normalized()
	var tg := (b - a).normalized() if ub.x >= ua.x else (a - b).normalized()
	var i: int = v[m].size()
	v[m].append_array(PackedVector3Array([a, b, d, e]))
	n[m].append_array(PackedVector3Array([nn, nn, nn, nn]))
	for k in 4:
		t[m].append_array(PackedFloat32Array([tg.x, tg.y, tg.z, 1.0]))
	uv[m].append_array(PackedVector2Array([ua, ub, ud, ue]))
	c[m].append_array(PackedColorArray([col, col, col, col]))
	ix[m].append_array(PackedInt32Array([i, i + 2, i + 1, i, i + 3, i + 2]))

## Waagerechtes Band zwischen zwei Linien (links/rechts in Fahrtrichtung), UV in Metern oder 0..1.
func strip(m: String, l: PackedVector3Array, r: PackedVector3Array, u0: float, u1: float, vs: PackedFloat32Array, closed := true) -> void:
	_prep(m)
	var i0: int = v[m].size()
	var cnt := l.size()
	var total := cnt + 1 if closed else cnt
	for k in total:
		var j := k % cnt
		var nx := (j + 1) % cnt if closed or j < cnt - 1 else j
		var pv := (j - 1 + cnt) % cnt if closed or j > 0 else j
		var along := (l[nx] - l[pv]).normalized()
		var side := (r[j] - l[j]).normalized()
		var nn := side.cross(along).normalized()
		v[m].append(l[j]); v[m].append(r[j])
		n[m].append(nn); n[m].append(nn)
		for q in 2:
			t[m].append_array(PackedFloat32Array([side.x, side.y, side.z, 1.0]))
			c[m].append(Color.WHITE)
		uv[m].append(Vector2(u0, -vs[k])); uv[m].append(Vector2(u1, -vs[k]))
	for k in total - 1:
		var i := i0 + k * 2
		ix[m].append_array(PackedInt32Array([i, i + 2, i + 1, i + 1, i + 2, i + 3]))

## Quader mit Fassaden-UVs. o: Mitte der Grundfläche, ax: Richtung Breite, az: Richtung Tiefe.
func box(m: String, o: Vector3, ax: Vector3, az: Vector3, w: float, d: float, h: float, us: float, vs: float, col := Color.WHITE, top := "") -> void:
	var x := ax * w * 0.5
	var z := az * d * 0.5
	var up := Vector3.UP * h
	var p := [o - x + z, o + x + z, o + x - z, o - x - z]
	var u := 0.0
	for k in 4:
		var a: Vector3 = p[k]
		var b: Vector3 = p[(k + 1) % 4]
		var ln := w if k % 2 == 0 else d
		quad(m, a, b, b + up, a + up, Vector2(u, h) * Vector2(us, vs), Vector2(u + ln, h) * Vector2(us, vs), Vector2(u + ln, 0) * Vector2(us, vs), Vector2(u, 0) * Vector2(us, vs), col)
		u += ln
	if top != "":
		quad(top, p[0] + up, p[1] + up, p[2] + up, p[3] + up, Vector2(0, d) * 0.25, Vector2(w, d) * 0.25, Vector2(w, 0) * 0.25, Vector2.ZERO, col)

func build(lib: Mats) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for m in v:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v[m]
		a[Mesh.ARRAY_NORMAL] = n[m]
		a[Mesh.ARRAY_TANGENT] = t[m]
		a[Mesh.ARRAY_TEX_UV] = uv[m]
		a[Mesh.ARRAY_COLOR] = c[m]
		a[Mesh.ARRAY_INDEX] = ix[m]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(mesh.get_surface_count() - 1, lib.get_mat(m))
	return mesh
