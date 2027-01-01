"""Bereitet "Car Concept" (CC BY 4.0, Khronos Sample Assets) für das Handy auf:
Logos raus, Räder einzeln, Teile je Material zusammengefasst, zwei Detailstufen.
Aufruf: python car.py CarConcept.glb ausgabe-ordner
"""
import bpy, sys, math
from mathutils import Vector, Matrix

SRC, OUT = sys.argv[-2:]
MAT = {  # Quellmaterial -> Spielmaterial
    "Paint 1 Carmine": "paint", "Paint 2 Carmine": "trim", "Material_2": "black", "Mechanical": "black", "Glass": "glass",
    "Interior 1": "interior", "Interior 2": "interior", "Panel Sides": "interior", "Floormat": "interior", "Dashboard": "interior",
    "Interior 3 Carmine": "accent", "Hardware": "chrome", "Mirror": "chrome", "Headlight": "headlight", "Brakelight": "brakelight",
    "Signallight": "signal", "Rim1": "black", "Rim2": "rim", "Disc": "chrome", "Brake": "caliper", "Tireside": "tire", "Tiretread": "tread",
}
DROP = ("License Plate", "InteriorFloormats", "InteriorSteeringEmblem", "Engine", "InteriorPedal", "InteriorSteeringDash", "BodyHoodInterior")
AXLES = {"FL": (.985, -1.487), "FR": (-.985, -1.487), "RL": (.985, 1.315), "RR": (-.985, 1.315)}


def build(ratio, name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    mats = {}
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        if o.name.startswith(DROP):
            bpy.data.objects.remove(o); continue
        mw = o.matrix_world.copy(); o.parent = None; o.data.transform(mw); o.matrix_world = Matrix()
        for s in o.material_slots:
            k = MAT.get(s.material.name.split(".")[0], "black")
            mats.setdefault(k, bpy.data.materials.get("m_" + k) or bpy.data.materials.new("m_" + k))
            s.material = mats[k]
        while len(o.data.uv_layers) > 1: o.data.uv_layers.remove(o.data.uv_layers[1])
    objs = [o for o in bpy.data.objects if o.type == "MESH"]

    def verts(l): return [v.co for o in l for v in o.data.vertices]
    rear = [o for o in objs if all(.6 < c[1] < 2.0 and c[0] > .8 and c[2] < .95 for c in [v.co for v in o.data.vertices]) and ("RearL" in o.name or o.name.startswith(("Mesh_93", "Mesh_94")))]
    wheelish = [o for o in objs if o.name.startswith("Wheel") or o.name.startswith("Mesh_")]
    tire = max((o for o in rear), key=lambda o: max(v.co.z for v in o.data.vertices))
    print("rear", [o.name for o in rear], "other", [o.name for o in wheelish if o not in rear])
    vs = verts([tire]); c = Vector([(min(v[i] for v in vs) + max(v[i] for v in vs)) / 2 for i in range(3)])
    R = (max(v.z for v in vs) - min(v.z for v in vs)) / 2
    print("wheel centre", c, "radius", R)
    for o in wheelish:
        if o not in rear: bpy.data.objects.remove(o)
    body = [o for o in bpy.data.objects if o.type == "MESH" and o not in rear]

    def dec(o, r):
        if r < 1 and len(o.data.polygons) > 60:
            bpy.context.view_layer.objects.active = o
            m = o.modifiers.new("d", "DECIMATE"); m.ratio = r; bpy.ops.object.modifier_apply(modifier="d")

    def join(l, nm):
        bpy.ops.object.select_all(action="DESELECT")
        for o in l: o.select_set(True)
        bpy.context.view_layer.objects.active = l[0]; bpy.ops.object.join(); l[0].name = nm; l[0].data.name = nm
        return l[0]
    for o in body:
        r = ratio
        if "Wiper" in o.name: r = .04 * (1 if ratio > .3 else .5)
        elif o.name.startswith("Interior"): r = ratio * (.55 if ratio > .3 else .25)
        elif o.name.startswith("BodyRoof") or "Window" in o.name or "Wind" in o.name: r = min(1, ratio * 1.2)
        dec(o, r)
    for o in rear: dec(o, .30 * (1 if ratio > .3 else .25) if "Brake" not in o.name else .15)
    b = join(body, "Body")
    w = join(rear, "WheelRL")
    w.data.transform(Matrix.Translation(-c))
    # alles so verschieben, dass die Räder auf z=0 stehen
    b.data.transform(Matrix.Translation((0, 0, R - c.z)))
    for k, (x, y) in AXLES.items():
        o = w if k == "RL" else w.copy()
        if o is not w: bpy.context.collection.objects.link(o)
        o.name = "Wheel" + k
        o.location = (c.x if x > 0 else -c.x, y if k[0] == "F" else c.y, R)
        if x < 0: o.rotation_euler = (0, 0, math.pi)
    for o in list(bpy.data.objects):
        if o.type != "MESH": bpy.data.objects.remove(o)
    n = sum(len(p.vertices) - 2 for o in bpy.data.objects for p in o.data.polygons)
    print(name, "dreiecke", n)
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_materials="EXPORT", export_apply=True)


build(.42, "car_hi")
build(.10, "car_lo")
