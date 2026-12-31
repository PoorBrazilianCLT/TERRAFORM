"""Arte do jogo renderizada no Blender (Cycles), no mesmo enquadramento e nas mesmas alturas que
o código usa para efeitos e tiros. Rodar (categorias: buildings turrets props creatures):
  blender -b --factory-startup --python tools/art/blender/make_art.py -- art/sprites buildings ..."""
import math, os, random, re, sys
import bpy, bmesh
import mathutils
from mathutils.kdtree import KDTree
from mathutils import Vector, noise

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
TEX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")
PPU = 90.51
BACK = Vector((math.cos(math.pi / 6) * 0.7071068, -math.cos(math.pi / 6) * 0.7071068, 0.5))
TO_SUN = Vector((-0.211, -0.579, 0.788))
random.seed(5)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in () if os.environ.get("ART_CPU") else ("OPTIX", "CUDA", "HIP", "ONEAPI"):
        try:
            prefs.compute_device_type = kind
        except TypeError:
            continue
        prefs.get_devices()
        if any(d.type == kind for d in prefs.devices):
            for d in prefs.devices:
                d.use = d.type == kind
            scene.cycles.device = "GPU"
            break
    print("dispositivo:", scene.cycles.device)
    scene.cycles.samples = 96
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "Medium High Contrast"
    scene.view_settings.exposure = -0.05
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.35, 0.47, 0.65, 1)
    bg.inputs["Strength"].default_value = 0.7
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.2
    sun.data.color = (1.0, 0.90, 0.76)
    sun.data.angle = math.radians(6)
    sun.rotation_euler = TO_SUN.to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)
    return scene


def camera(scene, w, h, anchor_y):
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(w, h) / PPU
    cam.data.shift_y = (anchor_y - h * 0.5) / max(w, h)
    cam.location = BACK * 20
    cam.rotation_euler = BACK.to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = w, h


def mat(name, color=(1, 1, 1), metal=0.0, rough=0.5, tex=None, scale=1.0, glow=0.0):
    """Cor, ou foto CC0 projetada em caixa; quinas gastas e sujeira nas frestas."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    if glow:
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = glow
        return m
    if not tex:
        return m
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (scale,) * 3
    nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])

    def image(file, data):
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(os.path.join(TEX, tex, file), check_existing=True)
        if data:
            node.image.colorspace_settings.name = "Non-Color"
        node.projection = "BOX"
        node.projection_blend = 0.3
        nt.links.new(mapping.outputs["Vector"], node.inputs["Vector"])
        return node

    tint = nt.nodes.new("ShaderNodeMixRGB")
    tint.blend_type = "MULTIPLY"
    tint.inputs["Fac"].default_value = 1.0
    tint.inputs["Color2"].default_value = (*color, 1)
    nt.links.new(image("color.jpg", False).outputs["Color"], tint.inputs["Color1"])
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.22
    nt.links.new(tint.outputs["Color"], ao.inputs["Color"])
    dirt = nt.nodes.new("ShaderNodeMixRGB")
    dirt.blend_type = "MULTIPLY"
    dirt.inputs["Fac"].default_value = 0.65
    nt.links.new(tint.outputs["Color"], dirt.inputs["Color1"])
    nt.links.new(ao.outputs["AO"], dirt.inputs["Color2"])
    nt.links.new(dirt.outputs["Color"], bsdf.inputs["Base Color"])
    normal = nt.nodes.new("ShaderNodeNormalMap")
    normal.inputs["Strength"].default_value = 0.8
    nt.links.new(image("normalgl.jpg", True).outputs["Color"], normal.inputs["Color"])
    nt.links.new(normal.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def obj(mesh_or_bm, material, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.0, smooth=False, parent=None):
    mesh = bpy.data.meshes.new("m")
    mesh_or_bm.to_mesh(mesh)
    mesh_or_bm.free()
    o = bpy.data.objects.new("o", mesh)
    bpy.context.scene.collection.objects.link(o)
    mesh.materials.append(material)
    o.location, o.rotation_euler, o.parent = loc, rot, parent
    for p in mesh.polygons:
        p.use_smooth = smooth
    if bevel:
        mod = o.modifiers.new("b", "BEVEL")
        mod.width, mod.segments, mod.limit_method = bevel, 3, "ANGLE"
    return o


def box(size, loc, m, bevel=0.04, rot=(0, 0, 0), parent=None, top=1.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        k = top if v.co.z > 0 else 1.0
        v.co = Vector((v.co.x * size[0] * k, v.co.y * size[1] * k, v.co.z * size[2]))
    return obj(bm, m, loc, rot, bevel, parent=parent)


def cyl(r0, r1, height, loc, m, sides=32, bevel=0.025, rot=(0, 0, 0), parent=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=r0, radius2=r1, depth=height)
    return obj(bm, m, loc, rot, bevel, parent=parent)


def ball(r, loc, m, parent=None, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
    return obj(bm, m, loc, smooth=True, parent=parent)


def pipe(points, radius, m, parent=None):
    curve = bpy.data.curves.new("c", "CURVE")
    curve.dimensions, curve.bevel_depth, curve.use_fill_caps = "3D", radius, True
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for point, co in zip(spline.bezier_points, points):
        point.co = co
        point.handle_left_type = point.handle_right_type = "AUTO"
    curve.materials.append(m)
    o = bpy.data.objects.new("p", curve)
    o.parent = parent
    bpy.context.scene.collection.objects.link(o)


def mat_glass(name, color, glow):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = 0.06
    bsdf.inputs["Transmission Weight"].default_value = 0.92
    bsdf.inputs["IOR"].default_value = 1.35
    bsdf.inputs["Emission Color"].default_value = (*color, 1)
    bsdf.inputs["Emission Strength"].default_value = glow
    return m


def materials():
    return dict(
        hull=mat("hull", (0.50, 0.58, 0.68), 0.6, 0.36, "Metal032", 0.8),
        dark=mat("dark", (0.13, 0.14, 0.16), 0.7, 0.45, "Metal032", 1.2),
        plate=mat("plate", (0.55, 0.57, 0.60), 0.8, 0.4, "DiamondPlate009", 0.9),
        stone=mat("stone", (0.50, 0.49, 0.46), 0.0, 0.9, "Rock058", 0.6),
        yellow=mat("yellow", (1.9, 0.92, 0.015), 0.1, 0.32, "Metal032", 1.0),
        copper=mat("copper", (0.85, 0.42, 0.18), 1.0, 0.28),
        warm=mat("warm", (1.0, 0.28, 0.006), glow=2.2),
        red=mat("red", (1.0, 0.012, 0.004), glow=1.3),
        core=mat("core", (1.0, 0.58, 0.08), glow=2.6),
        white=mat("white", (0.95, 0.95, 0.92), 0.25, 0.4, "Metal032", 0.9),
        black=mat("black", (0.02, 0.022, 0.026), 0.6, 0.35),
        steel=mat("steel", (0.62, 0.64, 0.66), 1.0, 0.25),
        blue=mat("blue", (0.004, 0.22, 1.0), glow=1.5),
        green=mat("green", (0.01, 1.0, 0.06), glow=1.2),
        cyan=mat("cyan", (0.004, 0.62, 1.0), glow=1.7),
        violet=mat("violet", (0.30, 0.02, 1.0), glow=1.8),
        mint=mat("mint", (0.01, 1.0, 0.35), glow=1.4),
        ice=mat_glass("ice", (0.004, 0.16, 1.0), 0.55),
        glass=mat_glass("glass", (0.55, 1.0, 0.75), 0.08),
        dome=mat("dome", (0.22, 0.08, 0.55), 0.6, 0.18),
        amber=mat_glass("amber", (1.0, 0.30, 0.005), 0.7),
        sprout=mat("sprout", (0.05, 0.75, 0.02), glow=0.55),
        moss=mat("moss", (0.09, 0.22, 0.03), 0.5, 0.35),
        pearl=mat_glass("pearl", (0.85, 0.92, 1.0), 0.12),
        spark=mat("spark", (0.75, 0.9, 1.0), glow=2.5),
        leaf=mat("leaf", (0.07, 0.30, 0.06), 0.0, 0.55),
    )


def platform(M, light):
    """Base comum: poucos volumes grandes, legíveis de longe."""
    cyl(1.74, 1.60, 0.22, (0, 0, 0.11), M["stone"], 8, 0.05, (0, 0, math.pi / 8))
    box((2.34, 2.34, 0.18), (0, 0, 0.30), M["dark"], 0.06)
    box((2.02, 2.02, 0.07), (0, 0, 0.41), M["plate"], 0.02)
    for turn in range(4):
        a = turn * math.pi / 2
        ca, sa = math.cos(a), math.sin(a)

        def at(x, y, z):
            return (x * ca - y * sa, x * sa + y * ca, z)

        box((1.30, 0.20, 0.26), at(0, -1.20, 0.30), M["hull"], 0.05, (0, 0, a), top=0.86)
        box((0.62, 0.04, 0.07), at(0, -1.31, 0.31), light, 0.01, (0, 0, a))
        box((0.46, 0.46, 0.34), at(1.05, -1.05, 0.38), M["hull"], 0.10, (0, 0, a + math.pi / 4), top=0.8)
        cyl(0.11, 0.11, 0.10, at(1.05, -1.05, 0.60), M["dark"], parent=None)
        ball(0.075, at(1.05, -1.05, 0.68), light)


def catcher(radius):
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=48, radius=radius)
    obj(bm, mat("catch")).is_shadow_catcher = True


def ring(radius, thick, loc, m, rot=(0, 0, 0), parent=None):
    pts = [(radius * math.cos(i * math.tau / 24), radius * math.sin(i * math.tau / 24), 0) for i in range(24)]
    curve = bpy.data.curves.new("r", "CURVE")
    curve.dimensions, curve.bevel_depth = "3D", thick
    spline = curve.splines.new("POLY")
    spline.points.add(len(pts) - 1)
    for p, co in zip(spline.points, pts):
        p.co = (*co, 1)
    spline.use_cyclic_u = True
    curve.materials.append(m)
    o = bpy.data.objects.new("r", curve)
    o.location, o.rotation_euler, o.parent = loc, rot, parent
    bpy.context.scene.collection.objects.link(o)


def rod(a, b, r0, r1, m, sides=10, parent=None):
    a, b = Vector(a), Vector(b)
    d = b - a
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=r0, radius2=max(r1, 0.001), depth=d.length)
    o = obj(bm, m, (a + b) / 2, parent=parent)
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = d.to_track_quat("Z", "Y")
    return o


def panels(o_bm, inset, depth):
    """Recorta painéis rebaixados em cada face grande (sulcos que pegam luz e sombra)."""
    faces = [f for f in o_bm.faces if f.calc_area() > 0.12]
    bmesh.ops.inset_individual(o_bm, faces=faces, thickness=inset, depth=0.0)
    bmesh.ops.inset_individual(o_bm, faces=faces, thickness=0.018, depth=-depth)
    bmesh.ops.inset_individual(o_bm, faces=faces, thickness=0.03, depth=depth * 0.6)


def block(size, loc, m, top=1.0, rot=(0, 0, 0), bevel=0.04, inset=0.07, parent=None):
    """Volume blindado com painéis recortados."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        k = top if v.co.z > 0 else 1.0
        v.co = Vector((v.co.x * size[0] * k, v.co.y * size[1] * k, v.co.z * size[2]))
    bm.normal_update()
    panels(bm, inset, 0.025)
    return obj(bm, m, loc, rot, bevel * 0.4, parent=parent)


def around(n, radius, z, phase=0.0):
    for i in range(n):
        a = i * math.tau / n + phase
        yield a, (math.cos(a) * radius, math.sin(a) * radius, z)


def windows(M, light, half, z, count=3, step=0.36):
    for turn in range(4):
        a = turn * math.pi / 2
        for i in range(count):
            x = (i - (count - 1) / 2) * step
            p = (x * math.cos(a) + half * math.sin(a), x * math.sin(a) - half * math.cos(a), z)
            box((step * 0.66, 0.05, 0.2), p, M["black"], 0.012, (0, 0, a))
            q = (x * math.cos(a) + (half + 0.02) * math.sin(a), x * math.sin(a) - (half + 0.02) * math.cos(a), z)
            box((step * 0.5, 0.03, 0.13), q, light, 0.008, (0, 0, a))


def greebles(M, light):
    """Miudezas do piso: tubos, caixas, dutos e antena."""
    pipe([(-0.95, 0.7, 0.5), (-0.95, -0.2, 0.5), (-0.7, -0.75, 0.5), (0.1, -0.95, 0.5)], 0.045, M["copper"])
    pipe([(-0.84, 0.7, 0.49), (-0.84, -0.18, 0.49), (-0.62, -0.66, 0.49), (0.1, -0.84, 0.49)], 0.03, M["dark"])
    for loc, size in (((0.78, 0.82, 0.56), (0.3, 0.26, 0.24)), ((0.45, 0.93, 0.53), (0.22, 0.18, 0.18)), ((-0.85, 0.82, 0.54), (0.26, 0.26, 0.2))):
        block(size, loc, M["hull"], inset=0.035)
        box((size[0] * 0.5, 0.02, 0.035), (loc[0], loc[1] - size[1] / 2, loc[2]), light, 0.004)
    for i in range(6):
        box((0.05, 0.34, 0.035), (0.62 + i * 0.075, -0.86, 0.46), M["black"], 0.008)
    rod((-0.98, 0.98, 0.45), (-0.98, 0.98, 1.45), 0.022, 0.008, M["dark"])
    for z, w in ((1.1, 0.12), (1.26, 0.09)):
        rod((-0.98 - w, 0.98, z), (-0.98 + w, 0.98, z), 0.009, 0.009, M["dark"])
    ball(0.04, (-0.98, 0.98, 1.47), M["red"])


# --- Construções: estilo da imagem de referência (referencias/REF.V1.png) ----------
# Câmera vê as faces -Y e +X. Alturas seguem os efeitos desenhados pelo código.
def plinth(M, side=2.5):
    """Base quadrada alinhada à grade, com contorno neon."""
    box((side, side, 0.14), (0, 0, 0.07), M["dark"], 0.04)
    box((side - 0.26, side - 0.26, 0.10), (0, 0, 0.19), M["plate"], 0.025)
    h = side / 2 - 0.05
    for turn in range(4):
        a = turn * math.pi / 2
        c, sn = math.cos(a), math.sin(a)
        box((side - 0.5, 0.045, 0.03), (h * sn, -h * c, 0.15), M["cyan"], 0.008, (0, 0, a))
        box((0.3, 0.3, 0.22), (h * (sn + c), h * (sn - c), 0.17), M["hull"], 0.05, (0, 0, a), top=0.75)
        box((0.09, 0.09, 0.03), (h * (sn + c), h * (sn - c), 0.29), M["warm"], 0.01)


def house(M, size, loc, body="hull", trim="yellow", wins=True, roof=True):
    """Módulo blindado: paredes com painéis, pilares escuros, janelas acesas e telhado com borda."""
    sx, sy, sz = size
    x, y, z = loc  # z = piso
    block(size, (x, y, z + sz / 2), M[body], 1.0, inset=0.05)
    for dx in (-1, 1):
        for dy in (-1, 1):
            box((0.11, 0.11, sz + 0.03), (x + dx * sx / 2, y + dy * sy / 2, z + sz / 2), M["dark"], 0.025)
    if roof:
        box((sx + 0.09, sy + 0.09, 0.07), (x, y, z + sz + 0.02), M["dark"], 0.02)
        box((sx - 0.1, sy - 0.1, 0.07), (x, y, z + sz + 0.07), M[body], 0.02)
        for d in (-1, 1):
            box((sx * 0.8, 0.035, 0.035), (x, y + d * (sy / 2 + 0.03), z + sz + 0.04), M[trim], 0.006)
            box((0.035, sy * 0.8, 0.035), (x + d * (sx / 2 + 0.03), y, z + sz + 0.04), M[trim], 0.006)
    if wins:
        for face, width in (("y", sx), ("x", sy)):
            n = max(1, int(width / 0.3))
            step = (width - 0.14) / n
            for i in range(n):
                t = -width / 2 + 0.07 + step * (i + 0.5)
                at = (x + t, y - sy / 2 - 0.015, z + sz * 0.45) if face == "y" else (x + sx / 2 + 0.015, y + t, z + sz * 0.45)
                frame = (step * 0.78, 0.035, 0.24) if face == "y" else (0.035, step * 0.78, 0.24)
                pane = (step * 0.55, 0.055, 0.15) if face == "y" else (0.055, step * 0.55, 0.15)
                box(frame, at, M["black"], 0.008)
                box(pane, at, M["warm"], 0.006)


def vent(M, loc, r=0.13):
    cyl(r, r, 0.14, loc, M["hull"], 14)
    cyl(r * 0.7, r * 0.7, 0.03, (loc[0], loc[1], loc[2] + 0.08), M["black"], 14)
    ring(r, 0.018, (loc[0], loc[1], loc[2] + 0.07), M["dark"])


def tank(M, loc, r, height, band="warm"):
    x, y, z = loc
    cyl(r, r, height, (x, y, z + height / 2), M["hull"], 24)
    ball(r, (x, y, z + height), M["hull"], scale=(1, 1, 0.3))
    for k in (0.08, 0.92):
        ring(r * 1.02, 0.04, (x, y, z + height * k), M["dark"])
    ring(r * 1.01, 0.045, (x, y, z + height * 0.55), M[band])
    ring(r * 1.02, 0.02, (x, y, z + height * 0.73), M["yellow"])


def tower_base(M, kind):
    plinth(M, 1.9)
    box((1.25, 1.25, 0.2), (0, 0, 0.34), M["dark"], 0.05, top=0.86)
    block((0.86, 0.86, 0.34), (0, 0, 0.6), M["hull"], 0.72, inset=0.05)
    cyl(0.33, 0.27, 0.22, (0, 0, 0.87), M["dark"], 16)
    ring(0.34, 0.035, (0, 0, 0.93), M["yellow"])
    for a, q in around(4, 0.62, 0.42, math.pi / 4):
        rod(q, (q[0] * 0.45, q[1] * 0.45, 0.82), 0.07, 0.05, M["yellow"])
        box((0.2, 0.2, 0.1), (q[0], q[1], 0.45), M["dark"], 0.03)
    box((0.4, 0.04, 0.12), (0, -0.43, 0.6), M["black"], 0.008)
    box((0.3, 0.06, 0.06), (0, -0.43, 0.6), M["red"], 0.006)


def generator(M):
    plinth(M)
    cyl(0.93, 0.86, 0.5, (0, 0, 0.49), M["hull"], 8, 0.04, (0, 0, math.pi / 8))
    for a, q in around(8, 0.9, 0.52):
        box((0.04, 0.34, 0.2), q, M["black"], 0.01, (0, 0, a))
        box((0.04, 0.24, 0.11), (q[0] * 1.02, q[1] * 1.02, q[2]), M["warm"], 0.008, (0, 0, a))
    cyl(0.92, 0.80, 0.14, (0, 0, 0.8), M["dark"], 8, 0.03, (0, 0, math.pi / 8))
    cyl(0.68, 0.66, 0.28, (0, 0, 1.0), M["hull"], 24)
    ring(0.70, 0.05, (0, 0, 1.14), M["yellow"])
    ball(0.62, (0, 0, 1.16), M["amber"], scale=(1, 1, 1.0))
    ball(0.28, (0, 0, 1.55), M["core"])
    for i in range(3):
        ring(0.625, 0.03, (0, 0, 1.16), M["dark"], (math.pi / 2, 0, i * math.pi / 3 + 0.2))
    cyl(0.17, 0.11, 0.16, (0, 0, 1.82), M["dark"])
    ball(0.06, (0, 0, 1.93), M["warm"])
    for a, q in around(4, 1.04, 0.24, math.pi / 4):
        tank(M, q, 0.2, 0.62)
        pipe([(q[0], q[1], 0.92), (q[0] * 0.82, q[1] * 0.82, 1.2), (q[0] * 0.55, q[1] * 0.55, 1.08)], 0.06, M["dark"])


def crystal(base, height, radius, lean, m):
    d = (Vector((0, 0, 1)) + Vector(lean)).normalized()
    base = Vector(base)
    mid = base + d * height * 0.72
    rod(base, mid, radius * 0.72, radius, m, 6)
    rod(mid, base + d * height, radius, 0.0, m, 6)


def ore_extractor(M):
    plinth(M)
    house(M, (1.05, 1.25, 0.66), (0.52, 0.28, 0.24))
    house(M, (0.6, 0.62, 0.42), (0.55, -0.68, 0.24), "white")
    vent(M, (0.72, 0.52, 1.06))
    vent(M, (0.36, 0.52, 1.06))
    box((0.5, 0.4, 0.1), (0.5, 0.02, 1.02), M["cyan"], 0.02)
    # jazida de cristais azuis
    random.seed(21)
    for x, y, h, r in ((-0.55, -0.1, 1.55, 0.23), (-0.82, -0.55, 1.0, 0.17), (-0.3, -0.62, 0.85, 0.15), (-0.85, 0.35, 1.15, 0.18),
                       (-0.35, 0.45, 0.95, 0.16), (-0.55, -0.85, 0.55, 0.11), (-0.15, -0.3, 0.6, 0.12), (-0.95, -0.15, 0.6, 0.11)):
        crystal((x, y, 0.22), h, r, (random.uniform(-0.2, 0.2), random.uniform(-0.2, 0.2), 0), M["ice"])
    rod((0.25, 0.75, 0.9), (-0.45, 0.6, 1.75), 0.07, 0.05, M["yellow"])
    rod((-0.45, 0.6, 1.75), (-0.5, 0.05, 1.8), 0.055, 0.04, M["yellow"])
    cyl(0.11, 0.02, 0.26, (-0.5, 0.0, 1.68), M["steel"], 8)


def biomass_producer(M):
    plinth(M)
    cyl(0.98, 0.9, 0.42, (0, 0, 0.45), M["dark"], 8, 0.04, (0, 0, math.pi / 8))
    for a, q in around(8, 0.93, 0.47):
        box((0.04, 0.34, 0.16), q, M["green"], 0.008, (0, 0, a))
    cyl(0.84, 0.82, 0.14, (0, 0, 0.72), M["hull"], 24)
    random.seed(8)
    for i in range(40):
        a, r = random.uniform(0, math.tau), random.uniform(0, 0.6)
        base = Vector((math.cos(a) * r, math.sin(a) * r, 0.78))
        tip = base + Vector((random.uniform(-0.12, 0.12), random.uniform(-0.12, 0.12), random.uniform(0.18, 0.6) * (1 - r * 0.5)))
        pipe([base, tip], 0.02, M["leaf"])
        ball(0.085, tip, M["sprout"], scale=(1, 0.7, 0.45))
    ball(0.8, (0, 0, 0.8), M["glass"])
    ball(0.17, (0, 0, 1.5), M["green"])
    for i in range(4):
        ring(0.81, 0.045, (0, 0, 0.8), M["dark"], (math.pi / 2, 0, i * math.pi / 4))
    ring(0.83, 0.07, (0, 0, 0.8), M["yellow"])
    cyl(0.2, 0.13, 0.16, (0, 0, 1.63), M["hull"])
    for a, q in around(8, 0.98, 0.24, math.pi / 8):
        rod(q, (q[0] * 0.78, q[1] * 0.78, 1.0), 0.09, 0.05, M["moss"])
    for x, y in ((0.95, -0.95), (-0.95, -0.95), (0.95, 0.95)):
        tank(M, (x, y, 0.24), 0.2, 0.55, "green")
        pipe([(x, y, 0.85), (x * 0.8, y * 0.8, 1.05), (x * 0.55, y * 0.55, 0.9)], 0.065, M["moss"])


def research_center(M):
    plinth(M)
    house(M, (1.6, 1.45, 0.66), (0.08, 0.12, 0.24), "white", "cyan")
    house(M, (0.66, 0.6, 0.42), (-0.62, -0.72, 0.24), "hull", "cyan")
    house(M, (0.7, 0.7, 0.34), (-0.18, -0.05, 1.0), "hull", "cyan", wins=False)
    box((0.52, 0.04, 0.16), (-0.18, -0.42, 1.18), M["blue"], 0.008)
    ball(0.3, (-0.3, -0.35, 1.35), M["dome"], scale=(1, 1, 0.7))
    # antena parabólica grande
    rod((0.38, 0.3, 1.0), (0.38, 0.3, 1.8), 0.1, 0.06, M["dark"])
    tilt = (math.radians(40), math.radians(28), 0)
    cyl(0.1, 0.8, 0.26, (0.42, 0.24, 1.96), M["white"], 40, 0.012, tilt)
    ring(0.8, 0.035, (0.49, 0.16, 2.06), M["hull"], tilt)
    for dx, dy in ((0.5, 0.2), (-0.3, -0.5), (0.1, 0.5)):
        rod((0.49 + dx, 0.16 + dy * 0.6, 2.1), (0.72, -0.06, 2.42), 0.014, 0.014, M["dark"])
    ball(0.07, (0.72, -0.06, 2.42), M["cyan"])
    vent(M, (0.66, -0.32, 1.06), 0.1)
    rod((-0.62, 0.6, 1.0), (-0.62, 0.6, 1.9), 0.022, 0.01, M["dark"])
    ball(0.045, (-0.62, 0.6, 1.92), M["red"])


def matter_converter(M):
    plinth(M)
    house(M, (1.75, 1.0, 0.44), (0.0, -0.4, 0.24))
    for x in (-0.56, 0.56):
        tank(M, (x, 0.38, 0.24), 0.48, 1.22)
        for a, q in around(10, 0.49, 0.95):
            rod((x + q[0], 0.38 + q[1], 0.5), (x + q[0], 0.38 + q[1], 1.3), 0.02, 0.02, M["dark"])
        ring(0.33, 0.07, (x, 0.38, 1.55), M["dark"])
        cyl(0.3, 0.3, 0.05, (x, 0.38, 1.6), M["warm"], 24)
        pipe([(x, 0.38, 1.62), (x * 0.6, 0.3, 1.95), (0, 0.1, 1.75)], 0.07, M["copper"])
    ball(0.2, (0, 0.05, 1.75), M["violet"])
    ring(0.28, 0.022, (0, 0.05, 1.75), M["steel"], (math.pi / 2, 0, math.pi / 4))
    rod((0, 0.05, 0.7), (0, 0.05, 1.55), 0.09, 0.07, M["dark"])
    house(M, (0.46, 0.4, 0.26), (0.66, -0.86, 0.24), "white", wins=False)


def space_elevator(M):
    plinth(M, 2.6)
    house(M, (1.6, 1.6, 0.4), (0, 0, 0.24))
    ring(0.5, 0.05, (0, 0, 0.78), M["cyan"])
    for a, q in around(4, 0.98, 0.3, math.pi / 4):
        base = Vector((q[0], q[1], 0.24))
        top = Vector((q[0] * 0.24, q[1] * 0.24, 3.0))
        block((0.34, 0.34, 0.7), (q[0], q[1], 0.55), M["hull"], 0.7, (0, 0, a), inset=0.04)
        rod(base + Vector((0, 0, 0.6)), top, 0.11, 0.06, M["white"])
        rod(base * 0.82 + Vector((0, 0, 0.7)), top * 0.9 + Vector((0, 0, 0.3)), 0.025, 0.02, M["yellow"])
    for z, k in ((1.5, 0.56), (2.3, 0.4)):
        for turn in range(4):
            a = turn * math.pi / 2
            box((k * 1.35, 0.07, 0.09), (k * 0.68 * math.sin(a), -k * 0.68 * math.cos(a), z), M["dark"], 0.015, (0, 0, a))
    rod((0, 0, 0.7), (0, 0, 3.1), 0.11, 0.09, M["cyan"])
    for z in (1.1, 1.9, 2.65):
        ring(0.17, 0.035, (0, 0, z), M["dark"])
    box((0.46, 0.46, 0.16), (0, 0, 3.08), M["hull"], 0.04, top=0.7)
    box((0.3, 0.3, 0.14), (0, 0, 3.22), M["yellow"], 0.04)
    rod((0, 0, 3.28), (0, 0, 3.55), 0.03, 0.006, M["dark"])
    ball(0.05, (0, 0, 3.55), M["cyan"])


def recovery_station(M):
    plinth(M)
    house(M, (1.5, 1.5, 0.52), (0, 0, 0.24), "hull", "mint")
    cyl(0.55, 0.42, 0.18, (0, 0, 0.93), M["dark"], 8)
    rot = (math.pi / 2, 0, math.pi / 4)
    ring(0.70, 0.1, (0, 0, 1.52), M["white"], rot)
    ring(0.55, 0.03, (0, 0, 1.52), M["mint"], rot)
    u = Vector((math.cos(math.pi / 4), math.sin(math.pi / 4), 0))
    for i in range(10):
        a = i * math.tau / 10
        q = u * math.cos(a) * 0.70 + Vector((0, 0, 1.52 + math.sin(a) * 0.70))
        block((0.18, 0.18, 0.18), q, M["dark"], inset=0.025)
        ball(0.035, q + Vector((0.08, -0.08, 0.04)), M["warm"])
    ball(0.19, (0, 0, 1.52), M["mint"])
    for side in (-1, 1):
        rod(u * side * 0.85 + Vector((0, 0, 0.8)), u * side * 0.62 + Vector((0, 0, 1.3)), 0.12, 0.08, M["yellow"])
    for x, y in ((0.95, -0.95), (-0.95, -0.95)):
        tank(M, (x, y, 0.24), 0.18, 0.5, "mint")


# --- Torres (parte que gira, apontada para +X; ponta a 1.55 do centro) ----------
def turret(M, kind, direction):
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    pivot.rotation_euler = (0, 0, -direction * math.tau / 32)
    p = pivot
    lay = (0, math.pi / 2, 0)
    cyl(0.40, 0.40, 0.12, (0, 0, 1.02), M["dark"], parent=p)
    ring(0.41, 0.03, (0, 0, 1.06), M["yellow"], parent=p)
    if kind == "machine_gun":
        block((0.95, 0.60, 0.46), (-0.05, 0, 1.30), M["yellow"], 0.78, parent=p)
        block((0.55, 0.36, 0.16), (-0.2, 0, 1.6), M["dark"], parent=p)
        for side in (-1, 1):
            block((0.66, 0.22, 0.38), (-0.05, side * 0.45, 1.22), M["hull"], 0.85, parent=p)
            cyl(0.17, 0.17, 0.4, (-0.36, side * 0.45, 1.2), M["copper"], rot=lay, parent=p)
            for dy, dz in ((0.0, 0.065), (0.055, -0.035), (-0.055, -0.035)):
                cyl(0.038, 0.038, 1.05, (0.93, side * 0.22 + dy, 1.18 + dz), M["steel"], 10, 0.006, lay, p)
            for x in (0.55, 0.98, 1.40):
                cyl(0.14, 0.14, 0.08, (x, side * 0.22, 1.18), M["dark"], rot=lay, parent=p)
            cyl(0.11, 0.11, 0.06, (1.52, side * 0.22, 1.18), M["black"], rot=lay, parent=p)
        ball(0.09, (0.34, 0, 1.56), M["red"], parent=p)
        pipe([(-0.55, 0.18, 1.2), (-0.8, 0.28, 1.34), (-0.45, 0.22, 1.62)], 0.04, M["copper"], p)
    elif kind == "laser":
        cyl(0.34, 0.24, 0.46, (0, 0, 1.3), M["hull"], 8, parent=p)
        block((0.7, 0.5, 0.42), (-0.12, 0, 1.75), M["white"], 0.75, parent=p)
        for side in (-1, 1):
            block((0.36, 0.1, 0.58), (-0.02, side * 0.32, 1.68), M["dark"], 0.8, parent=p)
            cyl(0.13, 0.13, 0.05, (0, side * 0.39, 1.75), M["cyan"], rot=(math.pi / 2, 0, 0), parent=p)
            rod((0.2, side * 0.2, 1.92), (1.35, side * 0.07, 1.8), 0.035, 0.02, M["steel"], parent=p)
        cyl(0.13, 0.10, 1.15, (0.75, 0, 1.75), M["black"], rot=lay, parent=p)
        for i, x in enumerate((0.55, 0.85, 1.15)):
            ring(0.19 - i * 0.02, 0.03, (x, 0, 1.75), M["cyan"], lay, p)
        ball(0.11, (1.45, 0, 1.75), M["cyan"], parent=p)
        for i in range(5):
            box((0.035, 0.42, 0.3), (-0.5 - i * 0.065, 0, 1.75), M["black"], 0.006, parent=p)
        ball(0.075, (-0.2, 0, 2.02), M["red"], parent=p)
    elif kind == "flamethrower":
        block((0.66, 0.52, 0.40), (-0.02, 0, 1.22), M["hull"], 0.82, parent=p)
        for side in (-1, 1):
            cyl(0.2, 0.2, 0.66, (-0.18, side * 0.44, 1.32), M["copper"], rot=lay, parent=p)
            for x in (-0.51, 0.15):
                ball(0.2, (x, side * 0.44, 1.32), M["copper"], scale=(0.5, 1, 1), parent=p)
            for x in (-0.33, 0.0):
                ring(0.205, 0.022, (x, side * 0.44, 1.32), M["black"], lay, p)
            pipe([(0.18, side * 0.44, 1.32), (0.5, side * 0.3, 1.34), (0.66, side * 0.08, 1.2)], 0.045, M["dark"], p)
        cyl(0.13, 0.13, 0.9, (0.74, 0, 1.18), M["dark"], rot=lay, parent=p)
        for i in range(5):
            cyl(0.18, 0.18, 0.045, (0.58 + i * 0.11, 0, 1.18), M["steel"], rot=lay, parent=p)
        cyl(0.13, 0.26, 0.3, (1.38, 0, 1.18), M["yellow"], rot=lay, parent=p)
        cyl(0.19, 0.19, 0.02, (1.54, 0, 1.18), M["warm"], rot=lay, parent=p, bevel=0)
    else:  # lançador de mísseis
        block((0.42, 0.42, 0.5), (-0.1, 0, 1.22), M["dark"], parent=p)
        rack = bpy.data.objects.new("rack", None)
        bpy.context.scene.collection.objects.link(rack)
        rack.parent, rack.location, rack.rotation_euler = p, (-0.05, 0, 1.55), (0, math.radians(-24), 0)
        for side in (-1, 1):
            block((1.05, 0.46, 0.52), (0, side * 0.42, 0), M["yellow"], parent=rack)
            box((0.16, 0.5, 0.56), (-0.3, side * 0.42, 0), M["dark"], 0.02, parent=rack)
            for dy in (-0.11, 0.11):
                for dz in (-0.12, 0.12):
                    cyl(0.095, 0.095, 0.04, (0.53, side * 0.42 + dy, dz), M["black"], rot=lay, parent=rack)
                    cyl(0.07, 0.07, 0.14, (0.58, side * 0.42 + dy, dz), M["white"], rot=lay, parent=rack)
                    cyl(0.07, 0.0, 0.13, (0.71, side * 0.42 + dy, dz), M["red"], rot=lay, parent=rack)
        ball(0.09, (-0.3, 0, 1.86), M["red"], parent=p)


# --- Torres por nível (catálogo de referência) ------------------------------------
def catalog_tower(M, kind, level):
    """Base fixa + arma apontada para -Y. Cresce e ganha peças a cada nível."""
    red = mat("redpaint", (2.3, 0.07, 0.04), 0.15, 0.32, "Metal032", 1.0)
    brass = mat("brass", (0.90, 0.55, 0.08), 1.0, 0.3)
    orange = mat("orange", (1.0, 0.22, 0.008), 0.3, 0.3, "Metal032", 1.0)
    lay = (math.pi / 2, 0, 0)
    side = (1.55, 1.85, 2.05, 2.3)[level - 1]
    h = side / 2
    box((side, side, 0.16), (0, 0, 0.08), M["dark"], 0.04)
    box((side - 0.14, side - 0.14, 0.08), (0, 0, 0.19), M["stone"], 0.025)
    for turn in range(4):
        a = turn * math.pi / 2
        c, sn = math.cos(a), math.sin(a)
        box((0.3, 0.3, 0.05), (h * 0.86 * (sn + c), h * 0.86 * (sn - c), 0.245), M["hull"], 0.01, (0, 0, a))
        for i in range(-2, 3):
            box((0.09, 0.03, 0.1), (i * 0.17 * c + (h + 0.005) * sn, i * 0.17 * sn - (h + 0.005) * c, 0.09), M["yellow"], 0.004, (0, 0, a))
    w = (0.72, 0.9, 1.0, 1.18)[level - 1]
    tall = (0.42, 0.56, 0.62, 0.7)[level - 1]
    box((w + 0.2, w + 0.2, 0.14), (0, 0, 0.3), M["dark"], 0.04, top=0.9)
    block((w, w, tall), (0, 0, 0.36 + tall / 2), M["hull"], 0.62, inset=0.06)
    for a, q in around(4, w * 0.62, 0.3, math.pi / 4):
        rod(q, (q[0] * 0.5, q[1] * 0.5, 0.36 + tall), 0.11, 0.07, red)
        box((0.2, 0.2, 0.1), (q[0], q[1], 0.28), M["hull"], 0.03)
    z = 0.36 + tall
    cyl(w * 0.34, w * 0.34, 0.14, (0, 0, z + 0.05), M["steel"])
    z += 0.34
    k = (0.82, 0.95, 1.05, 1.18)[level - 1]
    if kind == "machine_gun":
        block((0.62 * k, 0.72 * k, 0.46 * k), (0, 0.05, z), red, 0.8)
        block((0.4 * k, 0.45 * k, 0.14), (0, 0.15, z + 0.28 * k), M["dark"])
        guns = {1: [0.0], 2: [-0.16, 0.16], 3: [0.0], 4: [-0.5, 0.5]}[level]
        for x in guns:
            if level >= 3:
                if level == 4:
                    block((0.34, 0.6, 0.42), (x * k, 0.02, z), red, 0.85)
                n, r = 6, 0.13
            else:
                n, r = 1, 0.0
            cyl(0.15, 0.15, 0.3, (x * k, -0.42 * k, z), M["dark"], rot=lay)
            for i in range(n):
                a = i * math.tau / max(n, 1)
                cyl(0.045 if n > 1 else 0.075, 0.045 if n > 1 else 0.075, 0.82 * k, (x * k + r * math.cos(a), -0.88 * k, z + r * math.sin(a)), M["steel"], 10, 0.006, lay)
            for y in (-0.72, -1.22) if n > 1 else (-1.2,):
                cyl(r + 0.07 if n > 1 else 0.1, r + 0.07 if n > 1 else 0.1, 0.07, (x * k, y * k, z), M["black"], rot=lay)
        if level >= 2:  # cinta de munição
            for i in range(10):
                t = i / 9
                box((0.16, 0.055, 0.07), (0.4 * k + 0.12 * math.sin(t * math.pi), -0.15 + 0.1 * t, z + 0.05 - 0.55 * t * k), brass, 0.012)
        ball(0.07, (0, -0.2 * k, z + 0.34 * k), M["red"])
    elif kind == "laser":
        block((0.6 * k, 0.6 * k, 0.56 * k), (0, 0.08, z + 0.04), red, 0.78)
        cyl(0.3 * k, 0.3 * k, 0.34, (0, -0.34 * k, z + 0.04), M["dark"], rot=lay)
        cyl(0.2 * k, 0.17 * k, 0.3, (0, -0.6 * k, z + 0.04), M["steel"], rot=lay)
        ball(0.13 * k, (0, -0.78 * k, z + 0.04), M["red"])
        rod((0, -0.78 * k, z + 0.04), (0, -1.3 * k, z + 0.04), 0.045 + 0.008 * level, 0.02, M["red"])
        cyl(0.16, 0.16, 0.05, (0.31 * k, 0.08, z + 0.04), M["black"], rot=(0, math.pi / 2, 0))
        if level >= 2:
            for sx in (-1, 1):
                block((0.12, 0.5 * k, 0.4 * k), (sx * 0.37 * k, 0.08, z), M["dark"], 0.8)
        if level >= 3:
            block((0.3 * k, 0.34, 0.14), (0, 0.12, z + 0.38 * k), M["steel"])
            ball(0.08, (0, -0.05, z + 0.5 * k), M["red"])
        if level == 4:
            for i, y in enumerate((-0.82, -0.98, -1.14)):
                ring((0.34 - i * 0.07) * k, 0.035, (0, y * k, z + 0.04), M["red"], lay)
            for sx in (-1, 1):
                pipe([(sx * 0.3, 0.42, z - 0.2), (sx * 0.62, 0.25, z + 0.15), (sx * 0.42, -0.25, z + 0.4), (sx * 0.16, -0.45, z + 0.28)], 0.06, M["steel"])
    elif kind == "flamethrower":
        block((0.52 * k, 0.6 * k, 0.4 * k), (0, 0.05, z), red, 0.82)
        guns = {1: [0.0], 2: [-0.16, 0.16], 3: [-0.18, 0.18], 4: [-0.24, 0.24]}[level]
        for x in guns:
            r = 0.09 if level < 4 else 0.13
            cyl(r, r, 0.75 * k, (x * k, -0.6 * k, z), M["dark"], rot=lay)
            for i in range(3):
                cyl(r + 0.04, r + 0.04, 0.05, (x * k, (-0.45 - 0.17 * i) * k, z), brass, rot=lay)
            cyl(r + 0.07, r - 0.01, 0.18, (x * k, -1.02 * k, z), M["steel"], rot=lay)
            cyl(r, r, 0.02, (x * k, -1.12 * k, z), M["warm"], rot=lay, bevel=0)
            if level == 4:
                ball(0.13, (x * k, -1.22 * k, z), M["core"])
        tanks = {1: [1], 2: [1], 3: [-1, 1], 4: [-1, 1]}[level]
        for sx in tanks:
            tx = sx * 0.46 * k
            tz, th = (z - 0.25, 0.4) if level < 4 else (0.3, 1.0)
            tx = tx if level < 4 else sx * 0.72
            cyl(0.14, 0.14, th, (tx, 0.22, tz + th / 2), orange)
            ball(0.14, (tx, 0.22, tz + th), orange, scale=(1, 1, 0.6))
            ring(0.145, 0.022, (tx, 0.22, tz + th * 0.6), M["black"])
            pipe([(tx, 0.22, tz + th), (tx * 0.6, 0.1, z + 0.4), (tx * 0.3, -0.25, z + 0.1)], 0.04, M["dark"])
        if level >= 3:
            for sx in (-1, 1):
                cyl(0.09, 0.09, 0.3, (sx * 0.12, 0.2, z + 0.32 * k), brass)
                ball(0.09, (sx * 0.12, 0.2, z + 0.32 * k + 0.15), M["dark"])
    else:  # lançador de mísseis
        block((0.3 * k, 0.4 * k, 0.4), (0, 0.05, z - 0.06), red)
        pods = {1: [(0.0, 3, 2, 0.0)], 2: [(0.0, 3, 2, 0.1)], 3: [(-0.36, 2, 3, 0.14), (0.36, 2, 3, 0.14)],
                4: [(-0.44, 3, 4, 0.22), (0.44, 3, 4, 0.22)]}[level]
        tilt = math.radians(-14)
        for x, cols, rows, up in pods:
            r = 0.1 if level < 4 else 0.085
            sx_, sz_ = cols * r * 2.3 + 0.08, rows * r * 2.3 + 0.08
            cz = z + 0.12 + up
            block((sx_, 0.66, sz_), (x * k, -0.05, cz), red, rot=(tilt, 0, 0), inset=0.035)
            for i in range(cols):
                for j in range(rows):
                    px = x * k + (i - (cols - 1) / 2) * r * 2.3
                    pz = (j - (rows - 1) / 2) * r * 2.3
                    y = -0.39
                    wy = y * math.cos(tilt) - pz * math.sin(tilt)
                    wz = y * math.sin(tilt) + pz * math.cos(tilt)
                    cyl(r, r, 0.05, (px, -0.05 + wy, cz + wz), M["steel"], rot=(math.pi / 2 + tilt, 0, 0))
                    ball(r * 0.7, (px, -0.08 + wy, cz + wz), M["red"])
        if level in (2, 4):
            top = z + (0.62 if level == 2 else 0.95)
            rod((0, 0.3, z), (0, 0.3, top), 0.03, 0.02, M["dark"])
            ball(0.2, (0, 0.3, top + 0.08), M["white"], scale=(1, 0.3, 1))
            ball(0.05, (0, 0.2, top + 0.08), M["red"])


# --- Extratores por nível (catálogo de referência) ---------------------------------
# --- Metralhadora N1-N4 (referencias/torres) ----------------------------------------
def mg_materials():
    return dict(
        red=mat("mg_red", (0.60, 0.055, 0.04), 0.1, 0.42),
        plate=mat("mg_plate", (0.33, 0.33, 0.34), 0.3, 0.45),
        steel=mat("mg_steel", (0.22, 0.24, 0.27), 0.7, 0.36),
        light=mat("mg_light", (0.42, 0.44, 0.47), 0.6, 0.35),
        dark=mat("mg_dark", (0.035, 0.038, 0.045), 0.3, 0.45),
        gold=mat("mg_gold", (0.62, 0.34, 0.035), 0.7, 0.33),
        yellow=mat("mg_yellow", (0.85, 0.45, 0.01), 0.0, 0.45),
        lamp=mat("mg_lamp", (1.0, 0.55, 0.02), glow=2.0),
        copper=mat("mg_copper", (0.35, 0.10, 0.05), 0.6, 0.4),
    )


def outlines(thickness=1.8):
    """Contorno escuro, como nos desenhos de referência."""
    scene = bpy.context.scene
    scene.render.use_freestyle = True
    scene.render.line_thickness = thickness
    fs = bpy.context.view_layer.freestyle_settings
    fs.crease_angle = math.radians(135)
    lineset = fs.linesets[0] if len(fs.linesets) else fs.linesets.new("l")
    lineset.select_silhouette = lineset.select_border = lineset.select_crease = True
    if lineset.linestyle is None:
        lineset.linestyle = bpy.data.linestyles.new("l")
    lineset.linestyle.color = (0.012, 0.012, 0.018)
    lineset.linestyle.thickness = thickness


def quad(points, m, parent=None):
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(q) for q in points])
    obj(bm, m, parent=parent)


def hazard(C, side, z0, z1):
    """Faixas inclinadas amarelas e pretas nas laterais da placa."""
    h = side / 2 + 0.004
    for turn in range(4):
        a = turn * math.pi / 2
        c, sn = math.cos(a), math.sin(a)
        at = lambda u, z, d=0.0: (u * c + (h + d) * sn, u * sn - (h + d) * c, z)
        w = side * 0.74
        quad([at(-w / 2, z0), at(w / 2, z0), at(w / 2, z1), at(-w / 2, z1)], C["yellow"])
        step, skew = w / 6, z1 - z0
        for i in range(5):
            u = -w / 2 + step * (i + 0.25)
            quad([at(u, z0, 0.003), at(u + step * 0.45, z0, 0.003), at(u + step * 0.45 + skew, z1, 0.003), at(u + skew, z1, 0.003)], C["dark"])


def mg_base(C, level):
    """Placa, pedestal trapezoidal vermelho e coroa giratória. Devolve a altura do topo."""
    side = (1.55, 1.7, 1.8, 1.9)[level - 1]
    box((side, side, 0.2), (0, 0, 0.1), C["plate"], 0.045)
    hazard(C, side, 0.025, 0.165)
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl(0.055, 0.055, 0.03, (sx * side * 0.4, sy * side * 0.4, 0.21), C["dark"], 12)
    if level == 4:
        for turn in range(4):
            a = turn * math.pi / 2
            h = side / 2
            box((0.34, 0.14, 0.34), (h * math.sin(a), -h * math.cos(a), 0.19), C["steel"], 0.035, (0, 0, a))
    w = (1.0, 1.05, 1.1, 1.18)[level - 1]
    tall = (0.3, 0.58, 0.66, 0.68)[level - 1]
    taper = 0.7
    z0 = 0.2
    z1 = z0 + tall
    box((w * 0.82, w * 0.82, tall), (0, 0, z0 + tall / 2), C["dark"], 0.03, top=taper)
    for sx in (-1, 1):
        for sy in (-1, 1):
            rod((sx * w * 0.47, sy * w * 0.47, z0 + 0.02), (sx * w * 0.47 * taper, sy * w * 0.47 * taper, z1 - 0.02), 0.11, 0.1, C["red"], 6)
            box((0.26, 0.26, 0.15), (sx * w * 0.47, sy * w * 0.47, z0 + 0.075), C["steel"], 0.05, top=0.8)
    box((w * taper + 0.14, w * taper + 0.14, 0.11), (0, 0, z1), C["red"], 0.035, top=0.93)
    for turn in range(4):
        a = turn * math.pi / 2
        d = w * 0.41
        box((0.36, 0.08, min(0.3, tall * 0.55)), (d * math.sin(a), -d * math.cos(a), z0 + tall * 0.4), C["light" if level < 4 else "plate"], 0.03, (0, 0, a))
    cyl(w * 0.27, w * 0.24, 0.12, (0, 0, z1 + 0.11), C["dark"], 24)
    return z1 + 0.16


def mg_belt(C, start, end, bulge, count, p):
    """Cinta de munição: cartuchos deitados no sentido do cano, pendendo pelo lado."""
    a, b = Vector(start), Vector(end)
    mid = (a + b) / 2 + Vector(bulge)
    for i in range(count):
        t = i / (count - 1)
        q = a * (1 - t) ** 2 + mid * 2 * t * (1 - t) + b * t ** 2
        lay = (0, math.pi / 2, 0)
        cyl(0.042, 0.042, 0.27, q, C["gold"], 10, 0.008, lay, p)
        cyl(0.046, 0.046, 0.1, q, C["dark"], 10, 0.006, lay, p)


def mg_head(C, level, z, p):
    """Arma apontada para +X, com o pescoço apoiado em z."""
    lay = (0, math.pi / 2, 0)
    side = (math.pi / 2, 0, 0)

    def tube(x0, x1, y, zz, r, m, sides=20):
        cyl(r, r, x1 - x0, ((x0 + x1) / 2, y, zz), C[m], sides, 0.012, lay, p)

    neck = 0.26 if level == 1 else 0.12
    cyl(0.2, 0.17, neck, (0, 0, z + neck / 2), C["steel"], 20, parent=p)
    hz = z + neck + 0.3
    if level < 4:
        w = (0.66, 0.82, 0.98)[level - 1]
        ln = (1.0, 0.9, 1.05)[level - 1]
        if level == 3:  # miolo cinza entre as laterais vermelhas
            box((ln * 0.95, w * 0.55, 0.62), (0, 0, hz + 0.02), C["light"], 0.05, parent=p)
            for sy in (-1, 1):
                box((ln, w * 0.24, 0.66), (-0.04, sy * w * 0.4, hz), C["red"], 0.11, parent=p, top=0.84)
        else:
            box((ln, w, 0.62), (-0.04, 0, hz), C["red"], 0.12, parent=p, top=0.82)
        box((0.4, w * 0.45, 0.13), (-0.12, 0, hz + 0.37), C["red"], 0.04, parent=p)
        for dx in (-0.18, -0.02):
            box((0.04, w * 0.3, 0.02), (dx - 0.04, 0, hz + 0.44), C["dark"], 0.004, parent=p)
        box((0.22, w * 0.72, 0.46), (-ln / 2 - 0.08, 0, hz - 0.01), C["steel"], 0.05, parent=p)
        for i in range(3):
            box((0.03, w * 0.34, 0.035), (-ln / 2 - 0.2, 0, hz - 0.11 + i * 0.09), C["dark"], 0.004, parent=p)
        if level == 1:
            for sy in (-1, 1):
                cyl(0.19, 0.19, 0.07, (-0.05, sy * (w / 2 + 0.01), hz), C["gold"], 24, rot=side, parent=p)
                cyl(0.11, 0.11, 0.05, (-0.05, sy * (w / 2 + 0.04), hz), C["red"], 24, rot=side, parent=p)
            tube(0.42, 0.56, 0, hz, 0.24, "dark")
            tube(0.5, 1.45, 0, hz, 0.15, "light")
            tube(1.44, 1.47, 0, hz, 0.09, "dark")
        elif level == 2:
            box((0.12, w * 0.7, 0.44), (0.42, 0, hz - 0.02), C["dark"], 0.04, parent=p)
            for sy in (-1, 1):
                tube(0.44, 0.66, sy * 0.17, hz - 0.04, 0.15, "steel")
                tube(0.6, 1.38, sy * 0.17, hz - 0.04, 0.09, "light")
                tube(1.14, 1.4, sy * 0.17, hz - 0.04, 0.125, "light")
                tube(1.395, 1.415, sy * 0.17, hz - 0.04, 0.07, "dark")
                for k in range(3):
                    ball(0.022, (1.2 + k * 0.07, sy * 0.17, hz + 0.085), C["dark"], parent=p)
        else:
            for sy in (-1, 1):
                for dz in (-0.17, 0.17):
                    tube(0.46, 1.6, sy * 0.175, hz + dz - 0.03, 0.12, "light")
                    for x in (0.66, 1.5):
                        tube(x, x + 0.11, sy * 0.175, hz + dz - 0.03, 0.142, "steel")
                    tube(1.605, 1.62, sy * 0.175, hz + dz - 0.03, 0.075, "dark")
        half = w / 2 if level < 3 else w * 0.52
        if level >= 2:
            box((0.4, 0.07, 0.26), (-0.04, half + 0.02, hz + 0.06), C["gold"], 0.025, parent=p)
            box((0.3, 0.04, 0.17), (-0.04, half + 0.06, hz + 0.06), C["dark"], 0.008, parent=p)
            mg_belt(C, (-0.04, half + 0.11, hz + 0.08), (-0.1, 0.46, z - 0.42), (0, 0.34, -0.08), 13 if level == 2 else 14, p)
    else:  # N4: dois canos rotativos e coluna central
        box((0.8, 0.36, 0.5), (-0.1, 0, hz - 0.02), C["steel"], 0.06, parent=p)
        box((0.28, 0.24, 0.26), (0.1, 0, hz + 0.38), C["light"], 0.05, parent=p)
        ball(0.085, (0.25, 0, hz + 0.39), C["lamp"], parent=p)
        for sy in (-1, 1):
            y = sy * 0.44
            box((0.98, 0.42, 0.64), (-0.1, y, hz + 0.04), C["red"], 0.11, parent=p, top=0.84)
            box((0.36, 0.3, 0.1), (-0.2, y, hz + 0.4), C["red"], 0.03, parent=p)
            box((0.26, 0.36, 0.42), (-0.68, y, hz - 0.02), C["steel"], 0.05, parent=p)
            for i in range(3):
                box((0.02, 0.24, 0.03), (-0.82, y, hz - 0.1 + i * 0.09), C["dark"], 0.003, parent=p)
            tube(0.36, 0.56, y, hz, 0.23, "steel")
            tube(0.5, 1.5, y, hz, 0.07, "dark")
            for i in range(6):
                a = i * math.tau / 6
                by, bz = y + 0.135 * math.cos(a), hz + 0.135 * math.sin(a)
                tube(0.54, 1.56, by, bz, 0.052, "light", 12)
                tube(1.561, 1.575, by, bz, 0.03, "dark", 12)
            for x in (0.76, 1.42):
                tube(x, x + 0.09, y, hz, 0.2, "steel")
            pipe([(-0.7, y * 0.8, hz - 0.2), (-0.82, y * 0.45, hz - 0.45), (-0.3, y * 0.2, z + 0.02)], 0.05, C["copper" if sy < 0 else "dark"], p)
        box((0.42, 0.06, 0.28), (-0.1, 0.67, hz + 0.05), C["gold"], 0.025, parent=p)
        box((0.32, 0.04, 0.18), (-0.1, 0.71, hz + 0.05), C["dark"], 0.008, parent=p)
        mg_belt(C, (-0.1, 0.76, hz + 0.07), (-0.14, 0.52, z - 0.45), (0, 0.3, -0.06), 15, p)


def mg_tower(level, view):
    C = mg_materials()
    top = mg_base(C, level)
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    if view == "side":  # perfil, como na referência: cano para a esquerda
        root = bpy.data.objects.new("root", None)
        bpy.context.scene.collection.objects.link(root)
        mg_head(C, level, top, pivot)
        for o in list(bpy.context.scene.collection.objects):
            if o.parent is None and o != root and o.type in ("MESH", "CURVE", "EMPTY"):
                o.parent = root
        root.rotation_euler = (0, 0, math.pi)
        cam = bpy.context.scene.camera
        cam.location = (0, -20, 0)
        cam.rotation_euler = Vector((0, -1, 0)).to_track_quat("Z", "Y").to_euler()
    else:
        pivot.rotation_euler = (0, 0, -math.pi / 2)
        mg_head(C, level, top, pivot)
    outlines()


def mg_part(level, part):
    """part = "base" ou a direção (0..31) da arma; na arma, a base só esconde o que fica atrás dela."""
    C = mg_materials()
    top = mg_base(C, level)
    if part != "base":
        hidden = list(bpy.context.scene.collection.objects)
        for o in hidden:
            if o.type in ("MESH", "CURVE"):
                o.is_holdout = True
        pivot = bpy.data.objects.new("pivot", None)
        bpy.context.scene.collection.objects.link(pivot)
        pivot.rotation_euler = (0, 0, -part * math.tau / 32)
        mg_head(C, level, top, pivot)
    outlines()


# --- Lança-chamas, mísseis e laser (imagens de referência do usuário) -------------
def tw_materials():
    C = mg_materials()
    C.update(
        brass=mat("tw_brass", (0.50, 0.24, 0.05), 0.75, 0.32),
        orange=mat("tw_orange", (0.72, 0.18, 0.015), 0.35, 0.36),
        heat=mat("tw_heat", (0.12, 0.08, 0.22), 0.8, 0.35),
        white=mat("tw_white", (0.55, 0.56, 0.58), 0.5, 0.3),
        flame=mat("tw_flame", (1.0, 0.32, 0.01), glow=3.0),
        laser=mat("tw_laser", (1.0, 0.03, 0.015), glow=2.6),
        core=mat("tw_core", (1.0, 0.55, 0.4), glow=3.5),
    )
    return C


LAY = (0, math.pi / 2, 0)
SIDE = (math.pi / 2, 0, 0)


def xcyl(C, m, x0, x1, y, z, r, p, sides=20, r1=None):
    """Cilindro deitado ao longo do cano (+X)."""
    cyl(r, r if r1 is None else r1, x1 - x0, ((x0 + x1) / 2, y, z), C[m], sides, 0.012, LAY, p)


def holes(C, x0, x1, y, z, r, p, rings=2, around_=8):
    for i in range(rings):
        x = x0 + (x1 - x0) * (i + 0.5) / rings
        for k in range(around_):
            a = (k + 0.5 * (i % 2)) * math.tau / around_
            ball(r * 0.24, (x, y + r * 0.95 * math.cos(a), z + r * 0.95 * math.sin(a)), C["dark"], p, (1, 0.6, 0.6))


def flame_tip(C, x, y, z, p):
    ball(0.07, (x, y, z + 0.03), C["flame"], p, (0.8, 0.8, 1.2))
    cyl(0.045, 0.0, 0.14, (x, y, z + 0.14), C["flame"], 10, 0.003, parent=p)


def tank_up(C, loc, r, h, m, p=None, valve=False):
    x, y, z = loc
    cyl(r, r, h, (x, y, z + h / 2), C[m], 20, r * 0.35, parent=p)
    for dz in (0.14, h - 0.14):
        cyl(r * 1.07, r * 1.07, 0.06, (x, y, z + dz), C["brass" if m == "red" else "steel"], 20, 0.012, parent=p)
    cyl(r * 0.4, r * 0.4, 0.09, (x, y, z + h + 0.03), C["brass"], 12, parent=p)
    if valve:
        ring(r * 0.42, 0.022, (x, y, z + h + 0.11), C["red"])


def tank_lay(C, x, y, z, r, length, m, p, axis):
    rot = LAY if axis == "x" else SIDE
    cyl(r, r, length, (x, y, z), C[m], 20, r * 0.5, rot, p)
    for d in (-0.32, 0.32):
        at = (x + d * length, y, z) if axis == "x" else (x, y + d * length, z)
        cyl(r * 1.08, r * 1.08, 0.06, at, C["steel"], 20, 0.012, rot, p)


def plate_base(C, side, z0=0.0, clamps=False):
    box((side, side, 0.2), (0, 0, 0.1), C["plate"], 0.045)
    hazard(C, side, 0.025, 0.165)
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl(0.055, 0.055, 0.03, (sx * side * 0.4, sy * side * 0.4, 0.21), C["dark"], 12)
    if clamps:
        for turn in range(4):
            a = turn * math.pi / 2
            h = side / 2
            for d in (-0.13, 0.13):
                box((0.09, 0.14, 0.34), (h * math.sin(a) + d * math.cos(a), -h * math.cos(a) + d * math.sin(a), 0.19), C["steel"], 0.03, (0, 0, a))


def low_base(C, level):
    """Coroa baixa e larga, em oito lados, com blocos cinza (mísseis e laser N4)."""
    side = (1.6, 1.7, 1.8, 1.9)[level - 1]
    plate_base(C, side, clamps=level == 4)
    r = side * 0.4
    turn = (0, 0, math.pi / 8)
    cyl(r, r * 0.86, 0.34, (0, 0, 0.37), C["red"], 8, 0.04, turn)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        box((0.3, 0.22, 0.3), (r * 0.92 * math.cos(a), r * 0.92 * math.sin(a), 0.36), C["steel"], 0.06, (0, 0, a + math.pi / 2), top=0.75)
    for i in range(4):
        a = i * math.pi / 2
        box((0.34, 0.06, 0.2), (r * 0.88 * math.sin(a), -r * 0.88 * math.cos(a), 0.34), C["plate"], 0.025, (0, 0, a))
    cyl(r * 0.72, r * 0.66, 0.12, (0, 0, 0.6), C["dark"], 24)
    return 0.66


def flame_base(C, level):
    if level == 1:
        return mg_base(C, 1)
    top = mg_base(C, min(level, 3))
    if level >= 3:
        box((0.3, 0.04, 0.09), (0, -0.53, 0.48), C["flame"], 0.008)
    if level == 2:
        tank_up(C, (0.63, -0.63, 0.2), 0.17, 0.56, "red", valve=True)
    elif level == 3:
        tank_up(C, (0.68, -0.68, 0.2), 0.19, 0.6, "red", valve=True)
    else:
        for x, y, m in ((0.72, -0.72, "orange"), (-0.72, -0.72, "orange"), (-0.72, 0.72, "red"), (0.72, 0.72, "orange")):
            tank_up(C, (x, y, 0.2), 0.2, 0.62, m, valve=x * y < 0)
    return top


def pedestal_head(C, z, p, neck):
    cyl(0.2, 0.17, neck, (0, 0, z + neck / 2), C["steel"], 20, parent=p)
    for sy in (-1, 1):
        box((0.26, 0.08, 0.3), (0, sy * 0.2, z + neck * 0.75), C["steel"], 0.03, parent=p)
        cyl(0.07, 0.07, 0.05, (0, sy * 0.25, z + neck * 0.75), C["light"], 14, rot=SIDE, parent=p)


def flame_head(C, level, z, p):
    """Devolve as pontas dos bicos (alcance, lado, altura)."""
    neck = 0.26
    pedestal_head(C, z, p, neck)
    hz = z + neck + 0.34
    if level == 1:
        box((0.86, 0.66, 0.62), (-0.04, 0, hz), C["red"], 0.12, parent=p, top=0.86)
        box((0.34, 0.3, 0.1), (-0.1, 0, hz + 0.35), C["red"], 0.03, parent=p)
        box((0.22, 0.5, 0.48), (-0.55, 0, hz), C["steel"], 0.05, parent=p)
        for sy in (-1, 1):
            cyl(0.2, 0.2, 0.06, (-0.05, sy * 0.34, hz), C["gold"], 24, rot=SIDE, parent=p)
            box((0.24, 0.03, 0.045), (-0.05, sy * 0.375, hz), C["dark"], 0.004, (0, 0.7, 0), p)
        xcyl(C, "steel", 0.38, 0.62, 0, hz + 0.02, 0.21, p)
        xcyl(C, "brass", 0.6, 1.14, 0, hz + 0.02, 0.26, p)
        holes(C, 0.66, 1.08, 0, hz + 0.02, 0.26, p)
        xcyl(C, "dark", 1.141, 1.16, 0, hz + 0.02, 0.15, p)
        pipe([(0.3, 0, hz - 0.3), (0.85, 0, hz - 0.36), (1.2, 0, hz - 0.3)], 0.04, C["light"], p)
        flame_tip(C, 1.25, 0, hz - 0.3, p)
        pipe([(-0.6, 0, hz - 0.15), (-0.85, 0.05, hz - 0.4), (-0.45, 0.12, z + 0.02)], 0.055, C["copper"], p)
        return [(1.2, 0.0, hz + 0.02)]
    w = (0.84, 0.9, 0.96)[level - 2]
    ys = 0.2 if level < 4 else 0.22
    box((0.8, w * 0.55, 0.6), (-0.08, 0, hz), C["steel"], 0.05, parent=p)
    for sy in (-1, 1):
        box((0.9, w * 0.26, 0.68), (-0.08, sy * w * 0.4, hz), C["red"], 0.09, parent=p, top=0.84)
        tank_lay(C, -0.12, sy * (w * 0.56), hz - 0.03, 0.15, 0.56, "brass" if level == 2 else "orange", p, "x")
    box((0.34, 0.3, 0.1), (0.02, 0, hz + 0.34), C["light"], 0.03, parent=p)
    tip = 1.36 if level < 4 else 1.46
    barrels = [(sy * ys, hz - 0.03) for sy in (-1, 1)]
    for y, bz in barrels:
        xcyl(C, "steel", 0.3, 0.55, y, bz, 0.19, p)
        if level == 4:
            xcyl(C, "light", 0.52, 1.02, y, bz, 0.135, p)
            holes(C, 0.55, 1.0, y, bz, 0.135, p, 3, 8)
        else:
            xcyl(C, "light" if level == 2 else "brass", 0.52, 1.02, y, bz, 0.11, p)
        xcyl(C, "heat" if level == 3 else "brass", 1.0, tip, y, bz, 0.17, p)
        holes(C, 1.04, tip - 0.04, y, bz, 0.17, p)
        xcyl(C, "dark", tip + 0.001, tip + 0.02, y, bz, 0.095, p)
        pipe([(0.45, y, bz - 0.24), (tip - 0.2, y, bz - 0.26), (tip + 0.07, y, bz - 0.19)], 0.032, C["light"], p)
        flame_tip(C, tip + 0.1, y, bz - 0.2, p)
    if level == 2:
        tank_lay(C, -0.62, 0, hz - 0.02, 0.22, w * 0.9, "red", p, "y")
        for sy in (-1, 1):
            tank_up(C, (-0.3, sy * 0.19, hz + 0.3), 0.13, 0.2, "brass", p)
    elif level == 3:
        tank_lay(C, -0.66, 0, hz + 0.02, 0.29, w * 1.15, "orange", p, "y")
        for sy in (-1, 1):
            tank_up(C, (-0.28, sy * 0.22, hz + 0.32), 0.14, 0.2, "orange", p)
    else:
        for sy in (-1, 1):
            tank_up(C, (-0.68, sy * 0.23, hz - 0.3), 0.21, 0.66, "orange", p)
            tank_up(C, (-0.24, sy * 0.26, hz + 0.3), 0.14, 0.22, "orange", p)
            pipe([(-0.68, sy * 0.23, hz - 0.3), (-0.8, sy * 0.34, hz - 0.52), (-0.35, sy * 0.15, z + 0.03)], 0.05, C["copper"], p)
        cyl(0.11, 0.11, 0.07, (-0.92, 0, hz + 0.04), C["white"], 20, rot=LAY, parent=p)
        box((0.02, 0.13, 0.025), (-0.962, 0, hz + 0.04), C["dark"], 0.002, (0.6, 0, 0), p)
    if level < 4:
        for sy in (-1, 1):
            pipe([(-0.66, sy * 0.3, hz - 0.2), (-0.72, sy * 0.2, hz - 0.45), (-0.3, sy * 0.12, z + 0.03)], 0.045, C["copper"], p)
    return [(tip + 0.06, sy * ys, hz - 0.03) for sy in (-1, 1)]


def dish(C, loc, p):
    x, y, z = loc
    cyl(0.04, 0.04, 0.22, (x, y, z + 0.1), C["steel"], 10, parent=p)
    tilt = (0, 0.9, 0)
    cyl(0.07, 0.27, 0.1, (x + 0.04, y, z + 0.3), C["white"], 24, 0.012, tilt, p)
    cyl(0.22, 0.22, 0.012, (x + 0.08, y, z + 0.33), C["light"], 24, 0.002, tilt, p)
    rod((x + 0.08, y, z + 0.33), (x + 0.3, y, z + 0.5), 0.016, 0.016, C["steel"], 8, p)
    ball(0.035, (x + 0.3, y, z + 0.5), C["light"], p)


def missile_pod(C, level, y, w, rows, cols, length, pivot_z, pitch, p):
    """Caixa de mísseis inclinada; devolve a posição do bico."""
    tilt = bpy.data.objects.new("tilt", None)
    bpy.context.scene.collection.objects.link(tilt)
    tilt.parent = p
    tilt.location = (0, y, pivot_z)
    tilt.rotation_euler = (0, -pitch, 0)
    h = 0.66 if level < 4 else 0.82
    box((length, w, h), (0, 0, 0), C["red" if level < 4 else "plate"], 0.13, parent=tilt)
    for x in (-length / 2 + 0.1, length / 2 - 0.12):
        box((0.16, w + 0.05, h + 0.05), (x, 0, 0), C["red"], 0.12, parent=tilt)
    box((0.04, w * 0.9, h * 0.86), (length / 2 - 0.02, 0, 0), C["dark"], 0.06, parent=tilt)
    r = min(w / cols, h / rows) * 0.36
    for i in range(cols):
        for k in range(rows):
            yy = (i - (cols - 1) / 2) * w * 0.9 / cols
            zz = (k - (rows - 1) / 2) * h * 0.86 / rows
            x = length / 2
            xcyl(C, "light", x, x + 0.06, yy, zz, r * 1.15, tilt, 14)
            xcyl(C, "white" if level == 4 else "red", x + 0.04, x + 0.24, yy, zz, r * 0.85, tilt, 14, 0.015)
    box((0.04, w * 0.7, h * 0.6), (-length / 2 - 0.02, 0, 0), C["steel"], 0.03, parent=tilt)
    for i in range(4):
        box((0.03, w * 0.55, 0.035), (-length / 2 - 0.05, 0, -0.14 + i * 0.09), C["dark"], 0.003, parent=tilt)
    reach = length / 2 + 0.2
    return (reach * math.cos(pitch), y, pivot_z + reach * math.sin(pitch))


def missile_head(C, level, z, p):
    pivot_z = z + 0.78
    pitch = (0.0, 0.22, 0.22, 0.24)[level - 1]
    for sy in (-1, 1):
        box((0.34, 0.1, 0.62), (0, sy * 0.2, z + 0.3), C["steel"], 0.04, parent=p, top=0.6)
        cyl(0.09, 0.09, 0.07, (0, sy * 0.26, z + 0.34), C["light"], 16, rot=SIDE, parent=p)
    cyl(0.12, 0.12, 0.34, (0, 0, z + 0.34), C["dark"], 16, rot=SIDE, parent=p)
    if level <= 2:
        tip = missile_pod(C, level, 0, 1.08, 2, 3, 1.0, pivot_z, pitch, p)
        for sy in (-1, 1):
            box((0.24, 0.08, 0.4), (0, sy * 0.57, pivot_z - 0.08), C["steel"], 0.04, parent=p)
            cyl(0.11, 0.11, 0.05, (0, sy * 0.62, pivot_z), C["light"], 18, rot=SIDE, parent=p)
            pipe([(-0.5, sy * 0.25, pivot_z - 0.2), (-0.68, sy * 0.28, z + 0.3), (-0.3, sy * 0.15, z + 0.04)], 0.05, C["dark"], p)
        muzzles = [tip]
        top = pivot_z + 0.35
    else:
        cols, rows, w = (2, 2, 0.66) if level == 3 else (3, 3, 0.8)
        ys = w / 2 + 0.14
        muzzles = [missile_pod(C, level, sy * ys, w, rows, cols, 1.05, pivot_z, pitch, p) for sy in (-1, 1)]
        box((0.3, 0.24, 0.6), (0, 0, pivot_z - 0.1), C["steel"], 0.05, parent=p)
        box((0.34, ys * 2, 0.14), (0, 0, pivot_z - 0.4), C["steel"], 0.04, parent=p)
        for sy in (-1, 1):
            pipe([(-0.56, sy * ys, pivot_z - 0.2), (-0.66, sy * 0.2, z + 0.28), (-0.28, sy * 0.08, z + 0.04)], 0.045, C["dark"], p)
        top = pivot_z + (0.36 if level == 3 else 0.44)
    if level in (2, 4):
        dish(C, (-0.2, 0 if level == 2 else 0.54, top), p)
    return muzzles


def laser_base(C, level):
    if level < 3:
        return mg_base(C, level)
    if level == 3:
        top = mg_base(C, 3)
        plate_base(C, 1.8, clamps=True)
        return top
    low = low_base(C, 4)
    cyl(0.56, 0.44, 0.34, (0, 0, low + 0.14), C["red"], 8, 0.04, (0, 0, math.pi / 8))
    cyl(0.34, 0.3, 0.1, (0, 0, low + 0.36), C["dark"], 24)
    return low + 0.4


def lens(C, x, z, r, p):
    xcyl(C, "light", x - 0.06, x + 0.02, 0, z, r * 1.3, p, 28)
    xcyl(C, "dark", x + 0.021, x + 0.035, 0, z, r * 1.05, p, 28)
    ball(r * 0.8, (x + 0.03, 0, z), C["laser"], p, (0.35, 1, 1))
    ball(r * 0.3, (x + 0.07, 0, z), C["core"], p)


def laser_head(C, level, z, p):
    neck = 0.3
    pedestal_head(C, z, p, neck)
    hz = z + neck + 0.34
    if level == 4:
        xcyl(C, "red", -0.6, 0.34, 0, hz, 0.42, p, 28)
        for x in (-0.6, -0.38, 0.26):
            xcyl(C, "steel", x, x + 0.12, 0, hz, 0.46, p, 28)
        xcyl(C, "light", -0.72, -0.6, 0, hz, 0.29, p, 28)  # tampa traseira com grade
        for i in range(4):
            box((0.03, 0.3 - abs(i - 1.5) * 0.04, 0.04), (-0.735, 0, hz - 0.135 + i * 0.09), C["dark"], 0.004, parent=p)
        for k in range(7):
            a = (k - 3) * 0.42
            box((0.46, 0.06, 0.045), (-0.02, 0.425 * math.sin(a), hz + 0.425 * math.cos(a)), C["laser"], 0.01, (-a, 0, 0), p)
        for sy in (-1, 1):
            cyl(0.24, 0.24, 0.12, (-0.04, sy * 0.45, hz), C["steel"], 24, rot=SIDE, parent=p)
            cyl(0.13, 0.13, 0.07, (-0.04, sy * 0.53, hz), C["light"], 18, rot=SIDE, parent=p)
            pipe([(-0.04, sy * 0.53, hz), (-0.3, sy * 0.62, hz - 0.42), (-0.52, sy * 0.3, hz - 0.2)], 0.05, C["red" if sy < 0 else "dark"], p)
        pipe([(-0.45, 0, hz + 0.4), (-0.38, 0, hz + 0.6), (0.06, 0, hz + 0.6), (0.14, 0, hz + 0.4)], 0.045, C["red"], p)
        xcyl(C, "red", 0.34, 1.32, 0, hz, 0.19, p, 24, 0.12)
        for x, r in ((0.62, 0.31), (0.86, 0.28), (1.1, 0.25)):
            ring(r, 0.035, (x, 0, hz), C["laser"], LAY, p)
        xcyl(C, "red", 1.28, 1.46, 0, hz, 0.15, p)
        ball(0.11, (1.47, 0, hz), C["core"], p, (0.4, 1, 1))
        return [(1.52, 0.0, hz)]
    w = (0.66, 0.68, 0.72)[level - 1]
    ln = (0.76, 0.82, 0.96)[level - 1]
    box((ln, w, 0.66), (-0.1, 0, hz), C["red"], 0.11, parent=p, top=0.86)
    box((0.32, 0.3, 0.1), (-0.14, 0, hz + 0.36), C["red"], 0.03, parent=p)
    box((0.22, w * 0.76, 0.5), (-0.1 - ln / 2 - 0.08, 0, hz), C["steel"], 0.05, parent=p)
    for sy in (-1, 1):
        cap = "laser" if level == 1 else ("orange" if level == 2 else "gold")
        cyl(0.19, 0.19, 0.06, (-0.1, sy * (w / 2 + 0.01), hz), C["light" if level < 3 else "red"], 24, rot=SIDE, parent=p)
        cyl(0.11, 0.11, 0.05, (-0.1, sy * (w / 2 + 0.04), hz), C[cap], 20, rot=SIDE, parent=p)
    face = -0.1 + ln / 2
    if level == 1:
        xcyl(C, "steel", face - 0.02, face + 0.18, 0, hz, 0.24, p, 28)
        xcyl(C, "light", face + 0.14, face + 0.4, 0, hz, 0.3, p, 28)
        tip = face + 0.42
        lens(C, tip, hz, 0.22, p)
    else:
        xcyl(C, "steel", face - 0.02, face + 0.34, 0, hz, 0.2, p, 24)
        for i in range(3):
            xcyl(C, "light", face + 0.04 + i * 0.1, face + 0.09 + i * 0.1, 0, hz, 0.25, p, 24)
        tip = face + 0.68
        r = 0.27 if level == 2 else 0.23
        xcyl(C, "light", face + 0.34, tip - 0.02, 0, hz, r, p, 28)
        for k in range(8):
            a = (k + 0.5) * math.tau / 8
            box((0.2, 0.05, 0.035), (face + 0.49, r * math.cos(a), hz + r * math.sin(a)), C["dark" if level == 2 else "laser"], 0.006, (a - math.pi / 2, 0, 0), p)
        lens(C, tip, hz, r * 0.66, p)
    for sy in ([0] if level < 3 else [-1, 1]):
        pipe([(-0.1 - ln / 2 - 0.15, sy * 0.1, hz - 0.1), (-0.1 - ln / 2 - 0.36, sy * 0.14, hz - 0.45), (-0.28, sy * 0.1, z + 0.03)], 0.05, C["dark" if level < 3 or sy > 0 else "copper"], p)
    return [(tip + 0.08, 0.0, hz)]


REF_TOWERS = {"flame": (flame_base, flame_head), "missile": (low_base, missile_head), "laser": (laser_base, laser_head)}


def tw_tower(kind, level, view):
    """view: "front" (ângulo do jogo), "side" (perfil) ou direção 0..31 (base só esconde)."""
    C = tw_materials()
    base, head = REF_TOWERS[kind]
    top = base(C, level)
    if isinstance(view, int):
        for o in bpy.context.scene.collection.objects:
            if o.type in ("MESH", "CURVE"):
                o.is_holdout = True
    if view == "base":
        outlines()
        return
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    muzzles = head(C, level, top, pivot)
    print("MUZZLES", kind, level, [tuple(round(v, 3) for v in m) for m in muzzles])
    if view == "side":
        rootn = bpy.data.objects.new("root", None)
        bpy.context.scene.collection.objects.link(rootn)
        for o in list(bpy.context.scene.collection.objects):
            if o.parent is None and o != rootn and o.type in ("MESH", "CURVE", "EMPTY"):
                o.parent = rootn
        rootn.rotation_euler = (0, 0, math.pi)
        cam = bpy.context.scene.camera
        cam.location = (0, -20, 0)
        cam.rotation_euler = Vector((0, -1, 0)).to_track_quat("Z", "Y").to_euler()
    else:
        pivot.rotation_euler = (0, 0, -math.pi / 2 if view == "front" else -view * math.tau / 32)
    outlines()

# --- Produção: gerador, biomassa e minério (referencias/extracao) -------------------
def ex_materials():
    M, C = materials(), tw_materials()
    C["ochre"] = mat("ex_ochre", (0.72, 0.36, 0.01), 0.15, 0.4)
    C["concrete"] = mat("ex_concrete", (0.40, 0.39, 0.36), 0.0, 0.8)
    C["pane"] = mat("ex_pane", (0.04, 0.08, 0.10), 0.3, 0.1)
    for k in ("leaf", "cyan"):
        C[k] = M[k]
    C["core"] = mat("ex_glow", (1.0, 0.30, 0.004), glow=1.25)
    C["sprout"] = mat("ex_sprout", (0.17, 0.52, 0.02), 0.0, 0.5)
    C["glass"] = mat_glass("ex_glass", (0.62, 0.86, 0.95), 0.0)
    return M, C


def hose(C, points, r, m="steel"):
    pipe(points, r, C[m])


def stripes(C, x, y, z, w, h):
    """Faixa de alerta numa face voltada para -Y."""
    box((w, 0.02, h), (x, y, z), C["yellow"], 0.003)
    for i in range(int(w / 0.09)):
        box((0.035, 0.024, h * 1.15), (x - w / 2 + 0.06 + i * 0.09, y - 0.003, z), C["dark"], 0.002, (0, math.radians(35), 0))


def louver(C, x, y, z, w, h):
    """Grade de ventilação numa face voltada para -Y."""
    box((w, 0.04, h), (x, y, z), C["dark"], 0.008)
    for i in range(int(h / 0.055)):
        box((w * 0.85, 0.05, 0.022), (x, y - 0.006, z - h / 2 + 0.04 + i * 0.055), C["light"], 0.003)


def tracks(C, x, y, z, length, half):
    for dy in (-half, half):
        box((length, 0.2, 0.27), (x, y + dy, z + 0.135), C["dark"], 0.12)
        for i in range(int(length / 0.085)):
            px = x - length / 2 + 0.07 + i * 0.085
            box((0.045, 0.23, 0.02), (px, y + dy, z + 0.275), C["steel"], 0.004)
        out = y + dy + math.copysign(0.105, dy)
        for i in range(2):
            cyl(0.1, 0.1, 0.04, (x + (i - 0.5) * (length - 0.27), out, z + 0.135), C["ochre"], 20, 0.008, SIDE)
            cyl(0.035, 0.035, 0.06, (x + (i - 0.5) * (length - 0.27), out, z + 0.135), C["steel"], 10, 0.004, SIDE)
        box((length * 0.55, 0.05, 0.1), (x, out, z + 0.12), C["ochre"], 0.015)
    box((length * 0.5, half * 1.6, 0.14), (x, y, z + 0.16), C["dark"], 0.02)


def upper(C, x, y, z):
    """Casa de máquinas + cabine de vidro. O braço sai do lado -X."""
    cyl(0.28, 0.28, 0.08, (x, y, z), C["dark"], 24)
    box((0.98, 0.66, 0.1), (x + 0.04, y, z + 0.08), C["steel"], 0.02)
    box((0.56, 0.62, 0.36), (x + 0.28, y, z + 0.31), C["ochre"], 0.07)
    louver(C, x + 0.3, y - 0.31, z + 0.33, 0.26, 0.22)
    stripes(C, x + 0.34, y - 0.335, z + 0.1, 0.36, 0.08)
    box((0.34, 0.26, 0.46), (x - 0.2, y - 0.2, z + 0.36), C["ochre"], 0.05, top=0.88)
    box((0.22, 0.02, 0.3), (x - 0.21, y - 0.33, z + 0.4), C["pane"], 0.02)
    box((0.02, 0.17, 0.3), (x - 0.362, y - 0.2, z + 0.4), C["pane"], 0.008)
    ball(0.035, (x - 0.1, y - 0.2, z + 0.63), C["lamp"])
    box((0.24, 0.3, 0.08), (x + 0.3, y + 0.02, z + 0.53), C["dark"], 0.02)
    for dx in (0.24, 0.42):
        cyl(0.045, 0.045, 0.34, (x + dx, y + 0.18, z + 0.64), C["light"], 14)
        rod((x + dx, y + 0.18, z + 0.8), (x + dx + 0.08, y + 0.18, z + 0.9), 0.045, 0.045, C["light"], 14)


def boom(C, a, b, c, y, r=0.085):
    """Braço de dois trechos com pistões; devolve o punho c."""
    a, b, c = Vector((a[0], y, a[1])), Vector((b[0], y, b[1])), Vector((c[0], y, c[1]))
    rod(a, b, r * 1.25, r, C["ochre"], 4)
    rod(b, c, r, r * 0.65, C["ochre"], 4)
    up = Vector((0, 0, 0.14))
    for p, q in ((a.lerp(b, 0.12) + up, a.lerp(b, 0.7) + up), (a.lerp(b, 0.75) + up, b.lerp(c, 0.5))):
        m = p.lerp(q, 0.55)
        rod(p, m, 0.035, 0.035, C["dark"], 10)
        rod(m, q, 0.02, 0.02, C["light"], 10)
    for q, s in ((a, 1.2), (b, 1.0), (c, 0.7)):
        cyl(r * s, r * s, r * 2.6, q, C["dark"], 18, 0.01, SIDE)
        cyl(r * s * 0.45, r * s * 0.45, r * 2.9, q, C["light"], 12, 0.006, SIDE)
    return c


def hammer(C, c, floor=0.22):
    box((0.15, 0.17, 0.28), (c.x, c.y, c.z - 0.17), C["steel"], 0.035)
    cyl(0.055, 0.055, 0.14, (c.x, c.y, c.z - 0.38), C["light"], 14)
    rod((c.x, c.y, c.z - 0.45), (c.x, c.y, floor), 0.045, 0.004, C["steel"], 10)


def auger(C, c):
    cyl(0.16, 0.16, 0.13, (c.x, c.y, c.z - 0.11), C["steel"], 20, 0.015)
    ring(0.165, 0.014, (c.x, c.y, c.z - 0.08), C["dark"])
    top, tip = c.z - 0.17, 0.25
    rod((c.x, c.y, top), (c.x, c.y, tip), 0.045, 0.02, C["steel"], 12)
    turns, n = 4, 48
    pts = []
    for i in range(n + 1):
        t = i / n
        a, rr = t * turns * math.tau, 0.135 * (1 - t) + 0.02
        pts.append((c.x + rr * math.cos(a), c.y + rr * math.sin(a), top - 0.04 - (top - tip - 0.08) * t))
    pipe(pts, 0.022, C["light"])


def ex_ore(M, C, level):
    side = (1.6, 2.1, 2.35, 2.6)[level - 1]
    plate_base(C, side)
    if level == 1:
        x = 0.36
        box((0.6, 0.74, 0.08), (x, 0, 0.25), C["steel"], 0.02)
        cyl(0.22, 0.2, 0.16, (x, 0, 0.36), C["dark"], 16)
        box((0.28, 0.24, 0.42), (x + 0.04, 0.33, 0.5), C["ochre"], 0.04)
        box((0.28, 0.22, 0.44), (x + 0.04, -0.32, 0.5), C["ochre"], 0.04)
        box((0.17, 0.02, 0.12), (x, -0.44, 0.6), M["green"], 0.004)
        for i in range(3):
            cyl(0.022, 0.022, 0.03, (x - 0.06 + i * 0.06, -0.445, 0.47), C["dark"], 10, 0.003, SIDE)
        ball(0.028, (x + 0.1, -0.445, 0.38), C["core"])
        rod((x + 0.16, -0.32, 0.72), (x + 0.16, -0.32, 1.08), 0.012, 0.006, C["dark"])
        c = boom(C, (x, 0.62), (x - 0.34, 1.62), (x - 0.82, 1.14), 0.0, 0.1)
        hammer(C, c)
    elif level == 2:
        tracks(C, 0.3, 0, 0.22, 1.2, 0.34)
        upper(C, 0.34, 0, 0.53)
        c = boom(C, (0.08, 0.82), (-0.38, 1.76), (-0.86, 1.24), 0.06, 0.09)
        hammer(C, c)
    elif level == 3:
        tracks(C, 0.42, 0, 0.22, 1.25, 0.42)
        upper(C, 0.46, 0, 0.53)
        for y in (-0.42, 0.36):
            c = boom(C, (0.2, 0.86), (-0.25, 1.95), (-0.8, 1.42), y, 0.08)
            auger(C, c)
        tilt = (0, math.radians(-17), 0)
        box((1.15, 0.3, 0.07), (-0.5, -0.03, 0.46), C["dark"], 0.015, tilt)
        for d in (-0.17, 0.17):
            box((1.15, 0.05, 0.17), (-0.5, -0.03 + d, 0.49), C["ochre"], 0.02, tilt)
    else:
        tracks(C, 0.45, 0.05, 0.22, 1.4, 0.46)
        upper(C, 0.52, 0.05, 0.53)
        hub = Vector((-0.72, -0.05, 1.0))
        cyl(0.5, 0.5, 0.17, hub, C["steel"], 32, 0.02, SIDE)
        ring(0.36, 0.03, hub + Vector((0, -0.095, 0)), C["dark"], SIDE)
        cyl(0.17, 0.17, 0.27, hub, C["ochre"], 20, 0.02, SIDE)
        for i in range(8):
            a = i * math.tau / 8
            ball(0.028, hub + Vector((math.cos(a) * 0.26, -0.1, math.sin(a) * 0.26)), C["light"])
        for i in range(14):
            a = i * math.tau / 14
            p = hub + Vector((math.cos(a) * 0.48, 0, math.sin(a) * 0.48))
            q = hub + Vector((math.cos(a + 0.24) * 0.68, 0, math.sin(a + 0.24) * 0.68))
            rod(p, q, 0.09, 0.012, C["light"], 4)
        for y in (-0.19, 0.09):
            rod((0.2, y, 0.95), (hub.x, y, hub.z), 0.09, 0.07, C["ochre"], 4)
        top = Vector((-0.5, 0.2, 2.68))
        for dy in (-0.13, 0.13):
            foot = Vector((0.3, 0.2 + dy, 1.05))
            head = top + Vector((0, dy * 0.4, 0))
            rod(foot, head, 0.038, 0.03, C["ochre"], 6)
            rod(foot + Vector((0.2, 0, 0)), head + Vector((0.12, 0, 0)), 0.03, 0.025, C["ochre"], 6)
            for i in range(6):
                rod(foot.lerp(head, i / 6), (foot + Vector((0.2, 0, 0))).lerp(head + Vector((0.12, 0, 0)), (i + 0.7) / 6), 0.014, 0.014, C["ochre"], 4)
        cyl(0.11, 0.11, 0.1, top + Vector((0.04, 0, 0)), C["steel"], 18, 0.01, SIDE)
        rod(top + Vector((-0.07, 0, 0)), (top.x - 0.07, top.y, 1.92), 0.008, 0.008, C["dark"])
        box((0.11, 0.1, 0.15), (top.x - 0.07, top.y, 1.84), C["yellow"], 0.03)
        ring(0.06, 0.016, (top.x - 0.07, top.y, 1.71), C["steel"], SIDE)
        rod(top, (0.95, 0.2, 1.1), 0.008, 0.008, C["dark"])
        box((0.34, 0.5, 0.3), (0.92, 0.12, 1.22), C["ochre"], 0.05)
    random.seed(level)
    for i in range(12 + level * 3):
        ball(random.uniform(0.035, 0.08), (random.uniform(-side / 2 + 0.15, -0.35), random.uniform(-side / 2 + 0.15, -0.15), 0.23), C["dark"], scale=(1, 1, 0.7))


def biodome(M, C, x, y, z, r):
    """Cúpula de vidro com plantas, anel amarelo e base escura."""
    cyl(r * 1.1, r * 1.1, r * 0.3, (x, y, z + r * 0.15), C["dark"], 28)
    cyl(r * 1.04, r * 1.04, r * 0.36, (x, y, z + r * 0.46), C["ochre"], 28)
    for a, q in around(6, r * 1.09, z + r * 0.3, 0.5):
        box((r * 0.16, r * 0.24, r * 0.6), (x + q[0], y + q[1], q[2]), C["ochre" if r > 0.5 else "steel"], r * 0.04, (0, 0, a))
    c = z + r * 0.66
    ring(r * 1.02, r * 0.035, (x, y, c), C["steel"])
    random.seed(int((x + 3) * 100 + (y + 3) * 10))
    for i in range(int(20 + 60 * r)):
        a, d = random.uniform(0, math.tau), math.sqrt(random.random()) * 0.74 * r
        p = (x + math.cos(a) * d, y + math.sin(a) * d, c + random.uniform(0.06, 0.46) * r)
        ball(random.uniform(0.1, 0.17) * r, p, C["sprout"] if i % 3 else C["leaf"], scale=(1, 0.8, 0.55))
    ball(r, (x, y, c), C["glass"])
    for i in range(4):
        ring(r * 1.005, r * 0.022, (x, y, c), C["white"], (math.pi / 2, 0, i * math.pi / 4 + 0.2))
    ring(r * 0.72, r * 0.022, (x, y, c + r * 0.7), C["white"])
    cyl(r * 0.24, r * 0.2, r * 0.1, (x, y, c + r * 1.0), C["ochre"], 18)
    cyl(r * 0.07, r * 0.07, r * 0.12, (x, y, c + r * 1.09), C["steel"], 10)


def silo(C, x, y, z, r, h, window=False):
    cyl(r, r, h, (x, y, z + h / 2), C["light"], 20)
    cyl(r * 1.07, r * 1.07, h * 0.22, (x, y, z + h * 0.62), C["ochre"], 20)
    for k in (0.05, 0.4, 0.97):
        cyl(r * 1.1, r * 1.1, 0.05, (x, y, z + h * k), C["dark"], 20, 0.01)
    ball(r, (x, y, z + h), C["steel"], scale=(1, 1, 0.55))
    if window:
        box((r * 0.55, 0.03, h * 0.45), (x, y - r - 0.005, z + h * 0.45), C["cyan"], 0.02)


def elbow(C, pts, r=0.05):
    hose(C, pts, r)
    for p in (pts[0], pts[-1]):
        ball(r * 1.5, p, C["ochre"])


def ex_biomass(M, C, level):
    side = (1.6, 2.0, 2.35, 2.6)[level - 1]
    plate_base(C, side)
    if level == 1:
        biodome(M, C, 0, 0.02, 0.2, 0.62)
        box((0.42, 0.2, 0.38), (0, -0.67, 0.42), C["ochre"], 0.05)
        box((0.24, 0.03, 0.25), (0, -0.78, 0.38), C["steel"], 0.02)
        box((0.22, 0.02, 0.035), (0, -0.78, 0.55), M["green"], 0.004)
        elbow(C, [(0.3, -0.66, 0.24), (0.3, -0.68, 0.45), (0.3, -0.55, 0.5)], 0.035)
    elif level == 2:
        biodome(M, C, 0, 0.08, 0.22, 0.66)
        for sx in (-1, 1):
            elbow(C, [(sx * 0.82, -0.3, 0.24), (sx * 0.84, -0.28, 0.6), (sx * 0.64, -0.14, 0.66)], 0.08)
            cyl(0.09, 0.07, 0.2, (sx * 0.42, -0.76, 0.3), C["ochre"], 16)
        box((0.34, 0.28, 0.1), (0, -0.76, 0.28), C["steel"], 0.02)
        box((0.34, 0.3, 0.22), (0, -0.76, 0.5), C["ochre"], 0.02, top=1.35)
        for i in range(14):
            ball(0.05, (random.uniform(-0.13, 0.13), -0.76 + random.uniform(-0.1, 0.1), 0.63), C["sprout"])
        a, b, c = (0.84, 0.05, 0.3), (0.95, -0.1, 1.05), (0.6, -0.42, 1.3)
        rod(a, b, 0.08, 0.065, C["ochre"], 4)
        rod(b, c, 0.06, 0.045, C["ochre"], 4)
        for q in (a, b, c):
            ball(0.075, q, C["dark"])
        for d in (-0.06, 0.06):
            rod(c, (c[0] - 0.1 + d, c[1], c[2] - 0.16), 0.025, 0.008, C["steel"], 6)
        rod((0.12, 0.1, 1.55), (0.12, 0.1, 1.9), 0.012, 0.006, C["dark"])
    elif level == 3:
        biodome(M, C, 0, 0.2, 0.22, 0.68)
        for x, y in ((-0.72, -0.55), (0.72, -0.55), (-0.82, 0.5)):
            biodome(M, C, x, y, 0.22, 0.34)
            elbow(C, [(x, y, 0.86), (x * 0.82, y * 0.8, 1.04), (x * 0.55, y * 0.5 + 0.1, 0.98)], 0.045)
        box((0.4, 0.26, 0.42), (0, -0.82, 0.44), C["ochre"], 0.05)
        louver(C, 0, -0.96, 0.4, 0.22, 0.22)
        box((0.18, 0.02, 0.04), (0, -0.955, 0.59), C["cyan"], 0.004)
        silo(C, 0.9, 0.35, 0.22, 0.17, 0.72, True)
        elbow(C, [(0.9, 0.35, 1.04), (0.72, 0.3, 1.14), (0.5, 0.25, 0.98)], 0.045)
    else:
        cyl(0.58, 0.58, 0.74, (0, 0.2, 0.62), C["dark"], 8, 0.04, (0, 0, math.pi / 8))
        for a, q in around(8, 0.6, 0.64, math.pi / 8):
            box((0.09, 0.09, 0.8), (q[0], q[1] + 0.2, q[2]), C["steel"], 0.02, (0, 0, a))
        cyl(0.72, 0.72, 0.07, (0, 0.2, 1.02), C["steel"], 8, 0.015, (0, 0, math.pi / 8))
        ring(0.72, 0.014, (0, 0.2, 1.2), C["ochre"])
        for a, q in around(16, 0.72, 1.11):
            rod((q[0], q[1] + 0.2, 1.04), (q[0], q[1] + 0.2, 1.2), 0.012, 0.012, C["ochre"], 6)
        cyl(0.56, 0.56, 0.5, (0, 0.2, 1.3), C["ochre"], 24)
        louver(C, 0, -0.37, 1.3, 0.22, 0.4)
        biodome(M, C, 0, 0.2, 1.35, 0.52)
        for x in (-0.76, 0.76):
            biodome(M, C, x, -0.68, 0.22, 0.32)
        box((0.44, 0.3, 0.44), (0, -0.92, 0.45), C["ochre"], 0.05)
        louver(C, 0, -1.08, 0.38, 0.26, 0.24)
        stripes(C, 0, -1.085, 0.6, 0.34, 0.06)
        silo(C, -0.9, 0.16, 0.22, 0.19, 1.12)
        silo(C, 0.92, 0.12, 0.22, 0.19, 1.05, True)
        for x in (-0.9, 0.92):
            elbow(C, [(x, 0.14, 1.55), (x * 0.82, 0.16, 1.82), (x * 0.55, 0.2, 1.7)], 0.05)
        for z in (0.35, 1.3):
            elbow(C, [(0.5, -0.2, z), (0.72, -0.28, z - 0.05), (0.75, -0.3, 0.26)], 0.045)
        for z in (0.3, 0.42, 0.54, 0.66, 0.78, 0.9, 1.02):
            box((0.16, 0.02, 0.018), (-0.9, -0.05, z), C["ochre"], 0.003)


def smokestack(C, x, y, z, h, r=0.12, bands=False):
    cyl(r * 1.35, r * 1.1, 0.1, (x, y, z + 0.05), C["steel"], 20)
    cyl(r, r * 0.88, h, (x, y, z + h / 2), C["light"], 20)
    if bands:
        for k in (0.14, 0.5):
            cyl(r * 1.03, r * 1.01, h * 0.15, (x, y, z + h * k), C["ochre"], 20, 0.006)
    cyl(r * 1.12, r * 1.12, 0.1, (x, y, z + h), C["steel"], 20)
    cyl(r * 0.75, r * 0.75, 0.02, (x, y, z + h + 0.052), C["dark"], 16, 0.002)


def bushing(C, x, y, z):
    rod((x, y, z), (x, y, z + 0.26), 0.02, 0.012, C["light"], 8)
    for i in range(4):
        cyl(0.052 - i * 0.005, 0.038 - i * 0.004, 0.035, (x, y, z + 0.04 + i * 0.055), C["copper"], 12, 0.006)


def transformer(C, x, y, z=0.2):
    box((0.42, 0.26, 0.32), (x, y, z + 0.16), C["steel"], 0.025)
    for i in range(6):
        box((0.028, 0.05, 0.24), (x - 0.15 + i * 0.06, y - 0.15, z + 0.15), C["light"], 0.006)
    for d in (-0.13, 0, 0.13):
        bushing(C, x + d, y, z + 0.32)


def coil(C, x, y, z, r, length):
    """Turbina deitada em X com bobinas acesas."""
    cyl(r * 0.82, r * 0.82, length, (x, y, z), C["core"], 24, 0.01, LAY)
    for i in range(int(length / 0.055)):
        ring(r * 0.83, 0.012, (x - length / 2 + 0.04 + i * 0.055, y, z), C["ochre"], LAY)
    for d in (-0.5, -0.18, 0.18, 0.5):
        cyl(r, r, 0.07 if abs(d) > 0.3 else 0.035, (x + d * length, y, z), C["steel"], 28, 0.012, LAY)
    cyl(r * 0.45, r * 0.45, 0.14, (x - length / 2 - 0.09, y, z), C["light"], 18, 0.012, LAY)
    box((length * 0.9, r * 1.3, 0.14), (x, y, z - r), C["dark"], 0.02)


def cooling_tower(C, x, y, z):
    cyl(0.4, 0.4, 0.14, (x, y, z + 0.07), C["dark"], 28)
    for a, q in around(14, 0.37, z):
        rod((x + q[0], y + q[1], z), (x + math.cos(a + 0.28) * 0.36, y + math.sin(a + 0.28) * 0.36, z + 0.22), 0.016, 0.016, C["steel"], 6)
    cyl(0.39, 0.25, 0.62, (x, y, z + 0.5), C["concrete"], 28)
    cyl(0.25, 0.3, 0.32, (x, y, z + 0.95), C["concrete"], 28)
    cyl(0.266, 0.29, 0.13, (x, y, z + 0.93), C["ochre"], 28, 0.004)
    ring(0.3, 0.022, (x, y, z + 1.11), C["concrete"])
    cyl(0.25, 0.25, 0.01, (x, y, z + 1.115), C["dark"], 24, 0.001)


def ex_generator(M, C, level):
    side = (1.6, 2.05, 2.4, 2.65)[level - 1]
    plate_base(C, side)
    if level == 1:
        turn = (0, 0, math.pi / 8)
        cyl(0.6, 0.6, 0.6, (0, 0.05, 0.5), C["ochre"], 8, 0.035, turn)
        cyl(0.63, 0.57, 0.14, (0, 0.05, 0.86), C["steel"], 8, 0.02, turn)
        box((0.46, 0.46, 0.1), (0, 0.08, 0.97), C["light"], 0.04)
        smokestack(C, 0.0, 0.08, 1.0, 0.82, 0.14)
        box((0.24, 0.22, 0.2), (0.26, 0.2, 1.1), C["light"], 0.025)
        box((0.32, 0.06, 0.34), (-0.02, -0.57, 0.46), C["steel"], 0.03)
        box((0.22, 0.03, 0.22), (-0.02, -0.61, 0.48), C["pane"], 0.015)
        louver(C, 0.62 * 0.0 - 0.34, -0.5, 0.62, 0.13, 0.2)
        box((0.03, 0.2, 0.07), (0.56, -0.08, 0.62), C["core"], 0.006)
        box((0.04, 0.24, 0.3), (0.56, 0.1, 0.4), C["steel"], 0.02)
        transformer(C, 0.45, -0.55)
        elbow(C, [(-0.5, -0.12, 0.62), (-0.72, -0.14, 0.55), (-0.68, -0.14, 0.24)], 0.05)
    elif level == 2:
        box((0.86, 0.78, 0.68), (-0.34, 0.2, 0.54), C["ochre"], 0.05)
        box((0.94, 0.86, 0.1), (-0.34, 0.2, 0.92), C["steel"], 0.02)
        for x in (-0.56, -0.12):
            box((0.3, 0.3, 0.1), (x, 0.22, 1.01), C["light"], 0.02)
            smokestack(C, x, 0.22, 1.05, 0.74, 0.11, True)
        box((0.4, 0.05, 0.46), (-0.48, -0.2, 0.43), C["steel"], 0.02)
        for i in range(7):
            box((0.32, 0.03, 0.022), (-0.48, -0.235, 0.27 + i * 0.05), C["light"], 0.003)
        ty, tz = -0.3, 0.6
        cyl(0.34, 0.34, 0.6, (0.46, ty, tz), C["ochre"], 28, 0.02, LAY)
        for i in range(3):
            cyl(0.39, 0.39, 0.07, (0.22 + i * 0.22, ty, tz), C["steel"], 28, 0.015, LAY)
        cyl(0.26, 0.26, 0.04, (0.78, ty, tz), C["dark"], 24, 0.005, LAY)
        cyl(0.09, 0.09, 0.09, (0.8, ty, tz), C["light"], 16, 0.01, LAY)
        box((0.6, 0.44, 0.12), (0.46, ty, 0.27), C["dark"], 0.02)
        transformer(C, -0.45, -0.72)
        elbow(C, [(-0.2, -0.22, 0.75), (0.05, -0.34, 0.86), (0.2, -0.34, 0.8)], 0.035)
    elif level == 3:
        box((1.4, 0.46, 0.8), (-0.12, 0.62, 0.6), C["ochre"], 0.04)
        box((1.48, 0.52, 0.09), (-0.12, 0.62, 1.04), C["steel"], 0.02)
        for x in (-0.6, -0.12, 0.36):
            box((0.3, 0.3, 0.12), (x, 0.62, 1.14), C["light"], 0.025)
            cyl(0.11, 0.1, 0.56, (x, 0.62, 1.46), C["core"], 20)
            for z in (1.2, 1.72):
                cyl(0.13, 0.13, 0.07, (x, 0.62, z), C["ochre"], 20)
            cyl(0.11, 0.11, 0.14, (x, 0.62, 1.82), C["steel"], 20)
            cyl(0.075, 0.075, 0.02, (x, 0.62, 1.9), C["dark"], 14, 0.002)
        coil(C, -0.2, -0.42, 0.66, 0.34, 0.95)
        for i in range(5):
            x = -0.52 + i * 0.17
            hose(C, [(x, -0.72, 0.56), (x, -0.86, 0.48), (x, -0.88, 0.22)], 0.04, "ochre" if i % 2 == 0 else "steel")
        box((0.4, 0.56, 0.62), (0.75, -0.35, 0.5), C["steel"], 0.04)
        box((0.22, 0.03, 0.06), (0.75, -0.64, 0.55), C["core"], 0.006)
        for y in (-0.45, -0.18):
            bushing(C, 0.75, y, 0.81)
        hose(C, [(0.6, 0.62, 0.85), (0.86, 0.45, 0.95), (0.84, 0.0, 0.7)], 0.055, "ochre")
    else:
        h = side / 2
        cooling_tower(C, -0.86, 0.1, 0.2)
        cooling_tower(C, 0.12, 0.88, 0.2)
        cy = -0.05
        cyl(0.66, 0.6, 0.18, (0, cy, 0.29), C["dark"], 8, 0.03, (0, 0, math.pi / 8))
        cyl(0.42, 0.42, 0.1, (0, cy, 0.43), C["steel"], 24)
        cyl(0.33, 0.33, 0.9, (0, cy, 0.92), C["core"], 28)
        for i in range(6):
            a = i * math.tau / 6 + 0.35
            box((0.09, 0.09, 0.98), (math.cos(a) * 0.37, cy + math.sin(a) * 0.37, 0.93), C["ochre"], 0.02, (0, 0, a))
        cyl(0.5, 0.5, 0.17, (0, cy, 1.46), C["steel"], 8, 0.03, (0, 0, math.pi / 8))
        cyl(0.26, 0.26, 0.08, (0, cy, 1.57), C["ochre"], 24)
        cyl(0.16, 0.16, 0.4, (0, cy, 1.8), C["core"], 20)
        for i in range(4):
            a = i * math.pi / 2 + math.pi / 4
            box((0.05, 0.05, 0.42), (math.cos(a) * 0.17, cy + math.sin(a) * 0.17, 1.8), C["steel"], 0.01)
        cyl(0.21, 0.21, 0.1, (0, cy, 2.03), C["steel"], 20)
        cyl(0.11, 0.11, 0.02, (0, cy, 2.09), C["core"], 16, 0.002)
        for x in (-0.55, 0.55):
            hose(C, [(x, -0.02, 0.3), (x, -0.02, 1.35), (x * 0.82, -0.04, 1.6), (x * 0.5, -0.05, 1.52)], 0.065, "light")
        transformer(C, -0.72, -0.78)
        transformer(C, 0.72, -0.78)
        hose(C, [(0, -0.5, 0.75), (0, -0.82, 0.68), (0, -0.88, 0.22)], 0.09, "light")
        for i in range(-7, 8):
            x = i * 0.16
            rod((x, -h + 0.05, 0.2), (x, -h + 0.05, 0.36), 0.012, 0.012, C["yellow"], 6)
        rod((-1.12, -h + 0.05, 0.36), (1.12, -h + 0.05, 0.36), 0.014, 0.014, C["yellow"], 6)


EX = {"ore_extractor": ex_ore, "biomass_producer": ex_biomass, "generator": ex_generator}


def ex_build(kind, level):
    M, C = ex_materials()
    EX[kind](M, C, level)
    outlines(1.5)


# --- Auxiliares: elevador, coletor, pesquisa e conversor (referencias/auxiliares) ---
def ax_materials():
    M, C = ex_materials()
    C.update(
        body=mat("ax_body", (0.62, 0.52, 0.85), 0.4, 0.42, "Metal032", 1.0),
        trim=mat("ax_trim", (0.22, 0.08, 0.40), 0.3, 0.4),
        wall=mat("ax_wall", (0.52, 0.51, 0.58), 0.35, 0.4, "Metal032", 0.9),
        neon=mat("ax_neon", (0.48, 0.09, 1.0), glow=1.5),
        orb=mat("ax_orb", (0.36, 0.08, 0.85), glow=0.85),
        hot=mat("ax_hot", (0.85, 0.55, 1.0), glow=1.8),
        lens=mat("ax_lens", (0.02, 0.22, 0.45), 0.6, 0.08),
    )
    C.update(warm=M["warm"], green=M["green"])
    return M, C


def ax_thin(fn):
    """Tira do contorno escuro as peças finas criadas por fn."""
    def wrapper(*args, **kw):
        scene = bpy.context.scene
        before = set(scene.collection.objects)
        fn(*args, **kw)
        thin = bpy.data.collections.get("fino")
        if thin is None:
            thin = bpy.data.collections.new("fino")
            scene.collection.children.link(thin)
        for o in set(scene.collection.objects) - before:
            thin.objects.link(o)
    return wrapper


@ax_thin
def ax_lattice(C, x, y, z, w, h, r=0.022, m="light"):
    """Torre treliçada: quatro montantes com travessas em X."""
    h2 = w / 2
    corners = [(-h2, -h2), (h2, -h2), (h2, h2), (-h2, h2)]
    n = max(1, round(h / (w * 1.4)))
    step = h / n
    for cx, cy in corners:
        rod((x + cx, y + cy, z), (x + cx, y + cy, z + h), r, r, C[m], 6)
    for i in range(n + 1):
        for k in range(4):
            a, b = corners[k], corners[(k + 1) % 4]
            zz = z + i * step
            rod((x + a[0], y + a[1], zz), (x + b[0], y + b[1], zz), r * 0.7, r * 0.7, C[m], 6)
            if i < n:
                rod((x + a[0], y + a[1], zz), (x + b[0], y + b[1], zz + step), r * 0.5, r * 0.5, C[m], 4)
                rod((x + b[0], y + b[1], zz), (x + a[0], y + a[1], zz + step), r * 0.5, r * 0.5, C[m], 4)


@ax_thin
def ax_bolt(C, a, b, seed, r=0.014, jitter=0.09, m="hot"):
    """Raio em ziguezague."""
    rnd = random.Random(seed)
    a, b = Vector(a), Vector(b)
    last = a
    for i in range(1, 7):
        p = a.lerp(b, i / 6)
        if i < 6:
            p += Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.6, 0.6))) * jitter
        rod(last, p, r, r, C[m], 4)
        last = p


def ax_orb(C, loc, r, seed=1):
    ball(r, loc, C["orb"])
    rnd = random.Random(seed)
    c = Vector(loc)
    for i in range(7):
        d = Vector((rnd.uniform(-1, 1), -abs(rnd.uniform(-1, 1)) - 0.2, rnd.uniform(-1, 1))).normalized()
        e = (d + Vector((rnd.uniform(-1, 1), rnd.uniform(-0.3, 0.3), rnd.uniform(-1, 1))) * 0.8).normalized()
        ax_bolt(C, c + d * r * 1.02, c + e * r * 1.02, seed * 20 + i, r * 0.025, r * 0.16)
    ball(r * 0.3, c + Vector((0.5, -0.6, 0.45)).normalized() * r * 0.82, C["hot"])


def ax_geo(C, loc, r):
    """Cúpula/esfera facetada com a treliça acesa."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
    c = Vector(loc)
    edges = [(c + e.verts[0].co, c + e.verts[1].co) for e in bm.edges]
    obj(bm, C["orb"], loc)
    ax_edges(C, edges, r)


@ax_thin
def ax_edges(C, edges, r):
    for a, b in edges:
        rod(a, b, r * 0.016, r * 0.016, C["hot"], 4)


def ax_ring(C, z, r, thick=0.075, x=0.0, y=0.0, clamps=6):
    """Anel blindado com faixa de neon e presilhas."""
    ring(r, thick, (x, y, z), C["body"])
    ring(r + thick * 0.75, thick * 0.34, (x, y, z), C["neon"])
    for a, q in around(clamps, r, z, 0.35):
        box((thick * 2.6, thick * 2.2, thick * 2.7), (x + q[0], y + q[1], z), C["steel"], thick * 0.4, (0, 0, a))
        box((thick * 0.3, thick * 0.8, thick * 1.4), (x + math.cos(a) * (r + thick * 1.35), y + math.sin(a) * (r + thick * 1.35), z), C["neon"], 0.004, (0, 0, a))


@ax_thin
def ax_rail(C, side, z=0.2):
    h = side / 2 - 0.05
    n = 9
    for turn in range(4):
        a = turn * math.pi / 2
        c, sn = math.cos(a), math.sin(a)
        at = lambda u, zz: (u * c + h * sn, u * sn - h * c, zz)
        for i in range(n):
            u = -h + 2 * h * i / (n - 1)
            rod(at(u, z), at(u, z + 0.14), 0.01, 0.01, C["ochre"], 4)
        rod(at(-h, z + 0.14), at(h, z + 0.14), 0.012, 0.012, C["ochre"], 4)


def ax_box(C, x, y, z, w, d, h, m="steel", grille=True):
    """Caixa de equipamento pousada em z."""
    block((w, d, h), (x, y, z + h / 2), C[m], inset=0.03)
    if grille:
        louver(C, x, y - d / 2 - 0.01, z + h / 2, w * 0.6, h * 0.62)


def ax_rocket(C, x, y, z, r, h, fins=3, stripe=True):
    cyl(r * 0.5, r * 0.7, r * 0.7, (x, y, z + r * 0.35), C["dark"], 16)
    z0 = z + r * 0.7
    cyl(r, r, h, (x, y, z0 + h / 2), C["white"], 28, 0.012)
    cyl(r * 1.03, r * 1.03, h * 0.12, (x, y, z0 + h * 0.08), C["trim"], 28, 0.008)
    if stripe:
        cyl(r * 1.03, r * 1.03, h * 0.08, (x, y, z0 + h * 0.82), C["trim"], 28, 0.008)
        cyl(r * 1.05, r * 1.05, h * 0.04, (x, y, z0 + h * 0.9), C["ochre"], 28, 0.006)
    top = z0 + h
    cyl(r, r * 0.74, r * 1.0, (x, y, top + r * 0.5), C["white"], 28, 0.006)
    cyl(r * 0.74, r * 0.3, r * 0.8, (x, y, top + r * 1.4), C["white"], 28, 0.006)
    ball(r * 0.32, (x, y, top + r * 1.78), C["trim"])
    for a, q in around(fins, r, z0 + h * 0.14, -math.pi / 2):
        cx, cy = math.cos(a), math.sin(a)
        quad([(x + cx * r * d, y + cy * r * d, z0 + h * k) for d, k in ((0.9, 0.34), (2.1, 0.02), (2.1, -0.08), (0.9, 0.04))], C["trim"])


def ax_pad(C, x, y, z, r):
    cyl(r * 1.12, r * 1.05, 0.12, (x, y, z + 0.06), C["steel"], 32)
    ring(r * 0.82, r * 0.1, (x, y, z + 0.12), C["trim"])
    cyl(r * 0.66, r * 0.66, 0.02, (x, y, z + 0.13), C["dark"], 32, 0.004)


def ax_elevator(M, C, level):
    side = (1.6, 2.1, 2.4, 2.65)[level - 1]
    plate_base(C, side)
    if level == 1:
        ax_pad(C, 0, 0, 0.2, 0.56)
        ax_rocket(C, 0, 0, 0.34, 0.2, 1.3, 4)
        for x in (-0.3, 0.3):
            cyl(0.02, 0.02, 1.2, (x * 0.66, -0.01, 1.2), C["trim"], 8, 0.002)
        for sx, sy in ((-1, 0), (1, 0), (0, 1)):
            foot, knee, grip = (sx * 0.66, sy * 0.66, 0.24), (sx * 0.62, sy * 0.62, 0.62), (sx * 0.22, sy * 0.22, 0.96)
            rod(foot, knee, 0.085, 0.065, C["steel"], 4)
            rod(knee, grip, 0.055, 0.045, C["light"], 4)
            ball(0.07, knee, C["dark"])
            box((0.12, 0.12, 0.1), grip, C["steel"], 0.02)
        hose(C, [(-0.7, -0.3, 0.24), (-0.62, -0.66, 0.24), (-0.2, -0.66, 0.24)], 0.03, "ochre")
        ax_box(C, 0.64, 0.56, 0.2, 0.2, 0.2, 0.2, grille=False)
    elif level == 2:
        ax_pad(C, 0.18, -0.12, 0.2, 0.62)
        ax_rocket(C, 0.18, -0.12, 0.34, 0.25, 1.85, 3)
        ax_lattice(C, -0.66, 0.36, 0.2, 0.34, 2.05)
        box((0.42, 0.42, 0.06), (-0.66, 0.36, 2.28), C["steel"], 0.015)
        rod((-0.66, 0.36, 2.3), (-0.66, 0.36, 2.75), 0.014, 0.008, C["dark"])
        for z in (1.45, 1.9):
            for d in (0.0, 0.14):
                rod((-0.55, 0.3, z + d), (0.02, -0.02, z + d), 0.022, 0.022, C["steel"], 6)
            rod((-0.55, 0.3, z), (0.02, -0.02, z + 0.14), 0.014, 0.014, C["steel"], 4)
        ax_rocket(C, 0.74, -0.6, 0.2, 0.17, 0.62, 3)
        hose(C, [(0.62, -0.42, 0.75), (0.42, -0.25, 0.75)], 0.03)
        ax_box(C, -0.55, -0.66, 0.2, 0.34, 0.24, 0.18, grille=False)
        box((0.22, 0.16, 0.03), (-0.55, -0.68, 0.4), C["cyan"], 0.004)
        hose(C, [(-0.62, 0.12, 0.3), (-0.45, -0.3, 0.3), (-0.3, -0.45, 0.28)], 0.04, "ochre")
    elif level == 3:
        ax_lattice(C, -0.2, 0.52, 0.2, 0.62, 2.35, 0.035, "steel")
        for z in (0.95, 1.55, 2.55):
            box((0.72, 0.72, 0.04), (-0.2, 0.52, z), C["steel"], 0.008)
            for x in (-0.54, -0.37, -0.2, -0.03, 0.14):
                rod((x, 0.17, z), (x, 0.17, z + 0.12), 0.009, 0.009, C["ochre"], 4)
            rod((-0.54, 0.17, z + 0.12), (0.14, 0.17, z + 0.12), 0.011, 0.011, C["ochre"], 4)
        # guindaste
        rod((-0.2, 0.52, 2.57), (-0.2, 0.52, 3.05), 0.035, 0.035, C["ochre"], 4)
        rod((-0.85, 0.52, 3.0), (0.55, 0.52, 3.0), 0.028, 0.028, C["ochre"], 4)
        rod((-0.2, 0.52, 3.22), (0.5, 0.52, 3.0), 0.008, 0.008, C["dark"], 4)
        rod((-0.2, 0.52, 3.22), (-0.8, 0.52, 3.0), 0.008, 0.008, C["dark"], 4)
        rod((0.48, 0.52, 3.0), (0.48, 0.52, 2.72), 0.006, 0.006, C["dark"], 4)
        box((0.07, 0.07, 0.08), (0.48, 0.52, 2.68), C["ochre"], 0.015)
        box((0.22, 0.16, 0.12), (-0.78, 0.52, 2.96), C["dark"], 0.02)
        ax_pad(C, 0.18, -0.34, 0.2, 0.6)
        ax_rocket(C, 0.18, -0.34, 0.34, 0.22, 1.7, 0)
        for dx, dy in ((-0.24, -0.16), (0.02, -0.3), (0.28, -0.16)):
            ax_rocket(C, 0.18 + dx, -0.34 + dy, 0.34, 0.09, 0.52, 3, False)
        for z in (1.35, 1.9):
            rod((-0.2, 0.18, z), (0.1, -0.16, z), 0.035, 0.035, C["ochre"], 4)
        ax_rocket(C, 0.82, 0.42, 0.2, 0.17, 1.45, 3)
        ax_rocket(C, 0.86, -0.62, 0.2, 0.19, 0.6, 3)
        ax_lattice(C, -0.86, -0.34, 0.2, 0.26, 1.9)
        rod((-0.86, -0.34, 2.1), (-0.86, -0.34, 2.5), 0.012, 0.006, C["dark"])
        for x, y in ((-0.6, -0.85), (-0.95, 0.55)):
            hose(C, [(x, y, 0.22), (x, y, 0.42), (x + 0.3, y + 0.05, 0.42)], 0.07, "light")
    else:
        ax_rail(C, side)
        cyl(1.0, 0.94, 0.14, (0, 0, 0.27), C["body"], 8, 0.03, (0, 0, math.pi / 8))
        ring(0.82, 0.04, (0, 0, 0.36), C["neon"])
        ring(0.55, 0.06, (0, 0, 0.36), C["neon"])
        cyl(0.46, 0.46, 0.03, (0, 0, 0.36), C["hot"], 40, 0.004)
        cyl(0.19, 0.19, 1.9, (0, 0, 1.3), C["orb"], 24, 0.004)
        for i in range(3):
            ax_bolt(C, (0.0, -0.2, 0.4 + i * 0.2), (0.05, -0.2, 1.9 + i * 0.1), 40 + i, 0.012, 0.11)
        for a, q in around(4, 0.3, 1.45, math.pi / 4):
            box((0.13, 0.13, 1.7), q, C["body"], 0.025, (0, 0, a))
            box((0.02, 0.05, 1.4), (math.cos(a) * 0.37, math.sin(a) * 0.37, 1.45), C["neon"], 0.004, (0, 0, a))
        cyl(0.34, 0.34, 0.32, (0, 0, 2.4), C["body"], 24, 0.03)
        ring(0.26, 0.05, (0, 0, 2.58), C["steel"])
        ring(0.26, 0.018, (0, 0, 2.63), C["neon"])
        ax_ring(C, 2.18, 0.72, 0.075, clamps=4)
        for a, q in around(4, 0.95, 0.3, math.pi / 4):
            cx, cy = math.cos(a), math.sin(a)
            rod((cx * 1.1, cy * 1.1, 0.24), (cx * 0.34, cy * 0.34, 1.6), 0.13, 0.08, C["body"], 4)
            rod((cx * 0.98, cy * 0.98, 0.42), (cx * 0.42, cy * 0.42, 1.4), 0.018, 0.018, C["neon"], 6)
            box((0.28, 0.24, 0.16), (cx * 1.08, cy * 1.08, 0.28), C["steel"], 0.035, (0, 0, a))
        for x, y in ((-0.82, 0.02), (0.02, 0.82), (0.82, -0.02)):
            box((0.2, 0.2, 2.1), (x, y, 1.25), C["body"], 0.035, top=0.8)
            box((0.03, 0.02, 1.4), (x, y - 0.1, 1.2), C["neon"], 0.003)
            rod((x, y, 2.3), (x, y, 2.75), 0.012, 0.006, C["dark"])
            ball(0.03, (x, y, 2.76), C["neon"])
        stripes(C, 0, -side / 2 - 0.006, 0.1, 0.9, 0.13)
        for x in (-0.6, 0.6):
            hose(C, [(x, -0.95, 0.24), (x, -0.98, 0.45), (x * 0.6, -0.72, 0.42)], 0.06, "ochre" if x < 0 else "light")


@ax_thin
def ax_halo(C, z):
    ring(0.66, 0.012, (0, 0, z), C["neon"])
    ring(0.62, 0.01, (0, 0, z), C["hot"], (0.5, 0.35, 0))


def ax_collector(M, C, level):
    side = (1.6, 2.0, 2.3, 2.6)[level - 1]
    plate_base(C, side)
    rb = (0.55, 0.66, 0.68, 0.6)[level - 1]
    cyl(rb * 1.14, rb, 0.2, (0, 0, 0.3), C["body"], 8 if level > 2 else 32, 0.03, (0, 0, math.pi / 8))
    ring(rb * 0.86, 0.05, (0, 0, 0.42), C["steel"])
    ring(rb * 0.66, 0.035, (0, 0, 0.43), C["neon"])
    cyl(rb * 0.56, rb * 0.56, 0.03, (0, 0, 0.42), C["orb"], 40, 0.004)
    cyl(rb * 0.16, rb * 0.16, 0.035, (0, 0, 0.43), C["hot"], 24, 0.004)
    for a, q in around(8, rb * 1.08, 0.36, 0.2):
        box((0.05, 0.11, 0.14), q, C["neon"], 0.01, (0, 0, a))
    if level == 1:
        for sx in (-1, 1):
            for sy in (-1, 1):
                cyl(0.11, 0.07, 0.42, (sx * 0.58, sy * 0.58, 0.41), C["body"], 16)
                ball(0.07, (sx * 0.58, sy * 0.58, 0.65), C["neon"])
                box((0.03, 0.02, 0.2), (sx * 0.58, sy * 0.58 - 0.095, 0.4), C["neon"], 0.004)
        ax_orb(C, (0, 0, 1.35), 0.32, 3)
    elif level == 2:
        for a, q in around(4, 0.82, 0.2, math.pi / 4):
            cyl(0.1, 0.09, 0.5, (q[0], q[1], 0.45), C["body"], 8)
            cyl(0.05, 0.05, 0.75, (q[0], q[1], 1.05), C["light"], 12)
        ax_ring(C, 1.45, 0.82, 0.075)
        ax_orb(C, (0, 0, 1.75), 0.32, 5)
        for x in (-0.6, 0.6):
            hose(C, [(x, -0.72, 0.22), (x, -0.72, 0.45), (x * 0.65, -0.5, 0.42)], 0.055, "light")
        box((0.26, 0.2, 0.36), (0, -0.82, 0.4), C["body"], 0.04, top=0.75)
        for i in range(4):
            box((0.16, 0.02, 0.025), (0, -0.93 + i * 0.008, 0.3 + i * 0.06), C["neon"], 0.003)
    elif level == 3:
        for x, y in ((-0.78, -0.3), (0.78, -0.3), (0, 0.84)):
            box((0.16, 0.16, 2.2), (x, y, 1.3), C["body"], 0.03)
            box((0.035, 0.02, 1.7), (x, y - 0.085, 1.3), C["neon"], 0.003)
        ax_ring(C, 1.45, 0.8)
        ax_ring(C, 2.35, 0.8)
        ax_orb(C, (0, 0, 2.05), 0.34, 7)
        ax_bolt(C, (0, 0, 0.45), (0, 0, 1.75), 11, 0.016)
        ax_bolt(C, (0.1, 0, 0.45), (-0.15, 0, 1.72), 12, 0.009, 0.14)
        for x, y in ((-0.82, -0.82), (0.82, -0.82), (0.86, 0.6)):
            ax_box(C, x, y, 0.2, 0.3, 0.28, 0.3)
            for d in (-0.07, 0.07):
                bushing(C, x + d, y, 0.5)
            hose(C, [(x, y, 0.62), (x * 0.75, y * 0.75, 0.72), (x * 0.55, y * 0.55, 0.45)], 0.03, "ochre")
    else:
        ax_rail(C, side)
        for x, y in ((-1.05, 0.0), (0.0, -1.05), (1.05, 0.0), (0.0, 1.05)):
            box((0.26, 0.26, 0.2), (x, y, 0.3), C["steel"], 0.05, top=0.8)
            box((0.19, 0.19, 1.45), (x, y, 1.1), C["body"], 0.025, top=0.55)
            box((0.03, 0.02, 1.0), (x, y - 0.085, 0.95), C["neon"], 0.003)
            cyl(0.09, 0.0, 0.16, (x, y, 2.03), C["neon"], 4, 0.002)
            cyl(0.0, 0.09, 0.16, (x, y, 1.87), C["neon"], 4, 0.002)
            hose(C, [(x * 0.85, y * 0.85, 0.24), (x * 0.45, y * 0.45, 0.26)], 0.025, "ochre")
        ax_ring(C, 1.25, 0.6, 0.065)
        ax_ring(C, 1.95, 0.6, 0.065)
        ax_orb(C, (0, 0, 2.72), 0.46, 9)
        ax_halo(C, 2.72)
        cyl(0.05, 0.05, 1.9, (0, 0, 1.4), C["hot"], 10, 0.002)
        for i, (x, y) in enumerate(((-0.4, -0.2), (0.4, -0.2), (0, 0.42))):
            ax_bolt(C, (x * 0.6, y * 0.6, 0.45), (x, y, 1.9), 50 + i, 0.011, 0.11)
        ax_box(C, -0.62, -0.78, 0.2, 0.34, 0.24, 0.3)
        ax_box(C, 0.6, -0.8, 0.2, 0.3, 0.3, 0.34)


def ax_dish(C, x, y, z, r):
    cyl(r * 0.32, r * 0.2, r * 0.3, (x, y, z + r * 0.15), C["dark"], 16)
    rod((x, y, z + r * 0.25), (x, y, z + r * 0.8), r * 0.14, r * 0.1, C["steel"], 8)
    n = Vector((0.62, -0.42, 0.66)).normalized()
    c = Vector((x, y, z + r))
    rot = n.to_track_quat("Z", "Y").to_euler()
    cyl(r * 0.3, r, r * 0.3, c, C["steel"], 32, 0.008, rot)
    cyl(r * 0.88, r * 0.88, 0.012, c + n * r * 0.16, C["plate"], 32, 0.002, rot)
    tip = c + n * r * 0.72
    rod(c + n * r * 0.15, tip, r * 0.035, r * 0.025, C["steel"], 6)
    u = n.orthogonal().normalized()
    for k in range(3):
        d = u.copy()
        d.rotate(mathutils.Quaternion(n, k * math.tau / 3))
        rod(c + n * r * 0.17 + d * r * 0.85, tip, r * 0.014, r * 0.014, C["steel"], 4)
    ball(r * 0.08, tip, C["neon"])


def ax_antenna(C, x, y, z, h, w=0.2):
    ax_lattice(C, x, y, z, w, h * 0.72, 0.016)
    top = z + h * 0.72
    rod((x, y, top), (x, y, z + h), 0.012, 0.006, C["dark"])
    ball(0.028, (x, y, z + h), C["warm"])
    for d in (-0.1, 0.1):
        box((0.04, 0.04, 0.22), (x + d, y, top - 0.02), C["white"], 0.008)
        rod((x, y, top - 0.02), (x + d, y, top - 0.02), 0.008, 0.008, C["steel"], 4)


def ax_house(C, x, y, z, w, d, h, m="wall", windows_=0, door=False):
    """Módulo do centro de pesquisa, com borda de telhado, janelas e porta na frente."""
    block((w, d, h), (x, y, z + h / 2), C[m], inset=0.04)
    box((w * 1.04, d * 1.04, 0.07), (x, y, z + h), C["steel"], 0.02)
    for sx in (-1, 1):
        box((0.07, 0.07, h), (x + sx * w / 2, y - d / 2, z + h / 2), C["trim"], 0.015)
    for i in range(windows_):
        zz = z + h * (0.72 - i * 0.32)
        box((w * 0.7, 0.02, 0.09), (x, y - d / 2 - 0.012, zz), C["pane"], 0.004)
        box((w * 0.66, 0.02, 0.04), (x, y - d / 2 - 0.018, zz), C["neon"], 0.003)
    if door:
        box((0.26, 0.03, 0.34), (x, y - d / 2 - 0.012, z + 0.17), C["trim"], 0.015)
        box((0.18, 0.02, 0.28), (x, y - d / 2 - 0.03, z + 0.15), C["dark"], 0.008)
        box((0.24, 0.02, 0.025), (x, y - d / 2 - 0.035, z + 0.36), C["neon"], 0.003)


def ax_research(M, C, level):
    side = (1.6, 2.1, 2.4, 2.65)[level - 1]
    plate_base(C, side)
    if level == 1:
        ax_house(C, 0, 0, 0.2, 1.0, 0.92, 0.74, "body", door=True)
        for sx in (-1, 1):
            box((0.05, 0.03, 0.14), (sx * 0.4, -0.49, 0.42), C["neon"], 0.004)
        box((0.6, 0.02, 0.05), (0, -0.48, 0.84), C["neon"], 0.004)
        box((0.09, 0.03, 0.14), (-0.26, -0.48, 0.5), C["green"], 0.008)
        box((0.11, 0.03, 0.12), (0.27, -0.48, 0.52), C["cyan"], 0.008)
        box((0.48, 0.48, 0.1), (0, 0.02, 1.02), C["trim"], 0.04, top=0.82)
        ax_dish(C, 0, 0.02, 1.06, 0.46)
        rod((0.36, 0.3, 0.96), (0.36, 0.3, 1.4), 0.012, 0.008, C["dark"])
        ball(0.028, (0.36, 0.3, 1.4), C["light"])
    elif level == 2:
        ax_house(C, -0.38, 0.2, 0.2, 0.92, 0.86, 0.7, door=True)
        ax_dish(C, -0.5, 0.2, 0.96, 0.42)
        ax_antenna(C, -0.1, 0.45, 0.94, 1.0, 0.16)
        cyl(0.44, 0.44, 0.48, (0.56, -0.12, 0.44), C["wall"], 28)
        ring(0.45, 0.03, (0.56, -0.12, 0.69), C["steel"])
        ball(0.4, (0.56, -0.12, 0.69), C["orb"], scale=(1, 1, 0.82))
        for i in range(3):
            ring(0.405, 0.009, (0.56, -0.12, 0.69), C["hot"], (math.pi / 2, 0, i * math.pi / 3 + 0.3))
        box((0.2, 0.03, 0.3), (0.56, -0.57, 0.37), C["trim"], 0.012)
        ax_house(C, -0.08, -0.62, 0.2, 0.5, 0.4, 0.36)
        cyl(0.05, 0.19, 0.14, (-0.08, -0.62, 0.66), C["cyan"], 4, 0.004, (0, 0, math.pi / 4))
    elif level == 3:
        ax_house(C, -0.45, 0.32, 0.2, 1.05, 0.95, 0.82, door=True)
        ax_dish(C, -0.68, 0.22, 1.08, 0.5)
        ax_antenna(C, -0.1, 0.55, 1.06, 1.65, 0.24)
        x, y = 0.62, -0.18
        cyl(0.5, 0.5, 0.82, (x, y, 0.61), C["wall"], 32)
        for z in (0.34, 0.98):
            ring(0.51, 0.03, (x, y, z), C["steel"])
        ball(0.48, (x, y, 1.02), C["white"], scale=(1, 1, 0.92))
        for dx in (-0.13, 0.13):
            ring(0.482, 0.028, (x + dx * 0.1, y, 1.02), C["trim"], (math.pi / 2, 0, math.pi / 2 + dx * 2.4))
        rod((x, y - 0.3, 1.25), (x + 0.02, y - 0.62, 1.42), 0.11, 0.1, C["dark"], 16)
        ball(0.075, (x + 0.02, y - 0.62, 1.42), C["lens"])
        box((0.22, 0.03, 0.36), (x, y - 0.5, 0.4), C["trim"], 0.012)
        ax_house(C, -0.2, -0.66, 0.2, 0.62, 0.48, 0.42, windows_=1)
        cyl(0.2, 0.13, 0.12, (-0.2, -0.66, 0.68), C["neon"], 4, 0.02, (0, 0, math.pi / 4))
    else:
        ax_house(C, 0.0, 0.3, 0.2, 1.9, 1.2, 0.5, "body")
        cyl(0.66, 0.56, 0.34, (0, 0.3, 0.9), C["body"], 8, 0.03, (0, 0, math.pi / 8))
        ax_ring(C, 1.12, 0.62, 0.055, 0.0, 0.3, 8)
        ax_geo(C, (0, 0.3, 1.55), 0.66)
        for i in range(3):
            ring(0.68, 0.028, (0, 0.3, 1.55), C["body"], (math.pi / 2, 0, i * math.pi / 3 + 0.25))
        cyl(0.14, 0.14, 0.07, (0, 0.3, 2.22), C["neon"], 16)
        ax_house(C, -0.86, -0.56, 0.2, 0.62, 0.6, 0.72, windows_=2)
        ax_dish(C, -1.0, -0.02, 0.74, 0.42)
        for dx in (-0.14, 0.14):
            ax_dish(C, -0.86 + dx, -0.56, 0.95, 0.14)
        ax_house(C, 0.0, -0.78, 0.2, 0.62, 0.5, 0.56, door=True)
        for dx in (-0.14, 0.14):
            box((0.2, 0.2, 0.05), (dx, -0.78, 0.8), C["dark"], 0.01)
        ax_house(C, 0.84, -0.5, 0.2, 0.7, 0.72, 0.56, windows_=2)
        ax_antenna(C, 0.95, 0.42, 0.72, 2.3, 0.3)
        ball(0.2, (0.84, -0.5, 0.82), C["orb"], scale=(1, 1, 0.8))
        ring(0.2, 0.012, (0.84, -0.5, 0.82), C["hot"])
        stripes(C, 0, -side / 2 - 0.006, 0.1, 0.5, 0.13)


@ax_thin
def ax_recycle(C, y, z, r):
    """Três setas em triângulo, numa face voltada para -Y."""
    for k in range(3):
        a = k * math.tau / 3
        c, s = math.cos(a), math.sin(a)
        pt = lambda u, v: ((u * c - v * s) * r, y, z + (u * s + v * c) * r)
        quad([pt(-0.62, -0.62), pt(0.18, -0.62), pt(0.18, -0.34), pt(-0.46, -0.34)], C["neon"])
        quad([pt(0.18, -0.86), pt(0.64, -0.48), pt(0.18, -0.1)], C["neon"])


def ax_converter(M, C, level):
    side = (1.6, 1.85, 2.1, 2.4)[level - 1]
    plate_base(C, side)
    if level == 1:
        w = 0.98
        block((w, w, 0.82), (0, 0, 0.61), C["body"], inset=0.06)
        box((w * 0.98, w * 0.98, 0.1), (0, 0, 1.06), C["trim"], 0.04, top=0.9)
        cyl(0.3, 0.3, 0.18, (0, 0, 1.2), C["neon"], 24, 0.004)
        cyl(0.36, 0.34, 0.2, (0, 0, 1.39), C["body"], 24, 0.04)
        box((0.64, 0.03, 0.6), (0, -w / 2 - 0.012, 0.6), C["dark"], 0.02)
        ax_recycle(C, -w / 2 - 0.035, 0.6, 0.29)
        for sx in (-1, 1):
            for sy in (-1, 1):
                box((0.14, 0.14, 0.86), (sx * w / 2, sy * w / 2, 0.63), C["steel"], 0.035)
            box((0.03, 0.05, 0.14), (sx * (w / 2 + 0.075), -w / 2, 0.75), C["warm"], 0.004)
        box((0.03, 0.2, 0.3), (w / 2 + 0.012, 0, 0.55), C["steel"], 0.01)
        box((0.02, 0.08, 0.1), (w / 2 + 0.03, 0, 0.6), C["neon"], 0.004)
        hose(C, [(-0.68, -0.3, 0.22), (-0.68, -0.3, 0.55), (-0.5, -0.3, 0.6)], 0.045)
    elif level in (2, 3):
        w, h = (1.0, 1.05) if level == 2 else (1.08, 1.08)
        block((w * 0.86, w * 0.86, h), (0, 0, 0.2 + h / 2), C["body"], inset=0.05)
        for sx in (-1, 1):
            for sy in (-1, 1):
                x, y = sx * w * 0.44, sy * w * 0.44
                box((0.24, 0.24, h * 0.82), (x, y, 0.2 + h * 0.41), C["steel"], 0.06)
                box((0.3, 0.3, 0.22), (x, y, 0.2 + h * 0.89), C["body"], 0.07, top=0.7)
                box((0.07, 0.02, h * 0.55), (x, y - 0.125, 0.2 + h * 0.43), C["neon"], 0.004)
        front = -w * 0.43 - 0.012
        top = 0.2 + h
        box((w * 0.5, 0.03, 0.46), (0, front, 0.2 + h * 0.55), C["dark"], 0.02)
        ax_recycle(C, front - 0.025, 0.2 + h * 0.55, 0.2 if level == 2 else 0.25)
        louver(C, 0, front - 0.02, 0.36, 0.34, 0.2)
        rg, hg = (0.36, 0.42) if level == 2 else (0.34, 0.72)
        cyl(rg * 1.2, rg * 1.1, 0.14, (0, 0, top + 0.07), C["body"], 24, 0.02)
        cyl(rg * 0.86, rg * 0.86, hg, (0, 0, top + 0.14 + hg / 2), C["orb"], 24, 0.004)
        cyl(rg * 0.3, rg * 0.3, hg * 0.8, (0, -rg * 0.62, top + 0.14 + hg / 2), C["hot"], 12, 0.004)
        for a, q in around(4 if level == 2 else 8, rg * 0.94, top + 0.14 + hg / 2, math.pi / 4):
            box((0.07, 0.09, hg), q, C["steel"], 0.015, (0, 0, a))
        cap = top + 0.14 + hg
        cyl(rg * 1.14, rg * 1.14, 0.12, (0, 0, cap + 0.06), C["body"], 24, 0.02)
        ring(rg * 1.15, 0.014, (0, 0, cap + 0.06), C["neon"])
        cyl(rg * 0.95, rg * 0.66, 0.14, (0, 0, cap + 0.19), C["trim"], 24, 0.02)
        ring(rg * 0.42, 0.03, (0, 0, cap + 0.27), C["steel"])
        cyl(rg * 0.4, rg * 0.4, 0.02, (0, 0, cap + 0.265), C["neon"], 20, 0.002)
        if level == 3:
            for x, y in ((0.82, -0.2), (-0.82, 0.25)):
                cyl(0.13, 0.13, 0.4, (x, y, 0.72), C["orb"], 16, 0.004)
                for z in (0.5, 0.95):
                    cyl(0.15, 0.15, 0.08, (x, y, z), C["steel"], 16)
                hose(C, [(x, y, 0.98), (x, y, top + 0.3), (x * 0.45, y * 0.45, top + 0.36)], 0.06, "ochre")
                pipe([(x, y, 0.98), (x, y, top + 0.3), (x * 0.45, y * 0.45, top + 0.36)], 0.068, C["neon"])
                hose(C, [(x, y, 0.5), (x * 0.95, y * 0.95, 0.24), (x * 0.6, y * 0.6, 0.26)], 0.05, "light")
    else:
        w = 1.14
        cyl(0.82, 0.76, 0.72, (0, 0, 0.56), C["body"], 8, 0.04, (0, 0, math.pi / 8))
        cyl(0.86, 0.86, 0.14, (0, 0, 0.99), C["steel"], 8, 0.02, (0, 0, math.pi / 8))
        ring(0.8, 0.022, (0, 0, 1.09), C["neon"])
        cyl(0.72, 0.6, 0.3, (0, 0, 1.2), C["body"], 24, 0.03)
        for a, q in around(14, 0.69, 1.19):
            box((0.09, 0.1, 0.32), q, C["steel"], 0.02, (0, 0, a))
        box((0.7, 0.16, 0.62), (0, -0.77, 0.54), C["trim"], 0.04)
        box((0.54, 0.03, 0.5), (0, -0.855, 0.52), C["dark"], 0.012)
        ax_recycle(C, -0.88, 0.52, 0.27)
        box((0.66, 0.02, 0.04), (0, -0.855, 0.83), C["neon"], 0.004)
        for sx in (-1, 1):
            box((0.07, 0.03, 0.46), (sx * 0.45, -0.77, 0.52), C["neon"], 0.004)
        ax_geo(C, (0, 0, 1.92), 0.55)
        ax_ring(C, 1.88, 0.62, 0.05, clamps=4)
        for a, q in around(4, 0.62, 1.88, 0.35):
            rod((math.cos(a) * 0.42, math.sin(a) * 0.42, 1.34), (q[0], q[1], 1.88), 0.04, 0.035, C["body"], 6)
        for x, y in ((0.92, -0.38), (-0.92, 0.38)):
            cyl(0.14, 0.14, 0.36, (x, y, 0.6), C["orb"], 16, 0.004)
            for z in (0.4, 0.82):
                cyl(0.17, 0.17, 0.09, (x, y, z), C["trim"], 16)
            hose(C, [(x, y, 0.86), (x, y, 1.12), (x * 0.66, y * 0.66, 1.2)], 0.06, "light")
            hose(C, [(x, y, 0.4), (x, y, 0.24), (x * 0.7, y * 0.7, 0.26)], 0.04, "ochre")
        for x in (-0.72, 0.72):
            ax_box(C, x, -0.84, 0.2, 0.3, 0.24, 0.24)


AUX = {"matter_converter": ax_converter, "research_center": ax_research, "recovery_station": ax_collector, "space_elevator": ax_elevator}


def ax_build(kind, level):
    M, C = ax_materials()
    AUX[kind](M, C, level)
    outlines(1.5)
    thin = bpy.data.collections.get("fino")
    if thin:
        lineset = bpy.context.view_layer.freestyle_settings.linesets[0]
        lineset.select_by_collection = True
        lineset.collection = thin
        lineset.collection_negation = "EXCLUSIVE"


# --- Fontes de orbes -------------------------------------------------------------
def rock(loc, size, m, seed):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=size)
    for v in bm.verts:
        d = v.co.normalized()
        v.co *= 1.0 + 0.5 * noise.noise(d * 1.6 + Vector((seed * 5.0, 0, 0))) + 0.2 * noise.noise(d * 5.0)
        v.co.z *= 0.65
    return obj(bm, m, loc)


def ore_node(M):
    for i, (a, p) in enumerate(around(7, 0.62, 0.08)):
        rock(p, 0.30 if i % 2 else 0.22, M["stone"], i)
    rock((0, 0, 0.05), 0.5, M["stone"], 9)
    crystal((0, 0, 0.1), 1.45, 0.25, (0.05, 0, 0), M["ice"])
    for a, p in around(6, 0.34, 0.1, 0.5):
        crystal(p, 0.55 + 0.35 * abs(math.sin(a * 2.3)), 0.13, (math.cos(a) * 0.6, math.sin(a) * 0.6, 0), M["ice"])
    for a, p in around(9, 0.85, 0.08, 0.2):
        crystal(p, 0.22, 0.05, (math.cos(a), math.sin(a), 0), M["ice"])


def vent(M):
    """Ponto de biomassa/energia: fenda geotérmica entre rochas com vegetação (referencias/fases)."""
    random.seed(61)
    stone = mat("vrock", (0.62, 0.58, 0.52), 0.0, 0.85, "Rock058", 0.9)
    moss = mat("vmoss", (0.75, 1.25, 0.22), 0.0, 0.95, "Moss002", 1.8)
    soil = mat("vsoil", (0.20, 0.13, 0.08), 0.0, 0.95, "Rock058", 0.8)
    root = mat("vroot", (0.16, 0.09, 0.04), 0.0, 0.9, "Bark012", 2.0)
    greens = [mat("vg%d" % i, c, 0.0, 0.55) for i, c in enumerate(((0.10, 0.34, 0.03), (0.25, 0.50, 0.07)))]
    along = Vector((1, -1, 0)).normalized()  # eixo da fenda: desce na tela, em direção à câmera
    across = Vector((1, 1, 0)).normalized()
    at = lambda a, c, z=0.0: along * a + across * c + Vector((0, 0, z))
    def block(p, r, m, seed):  # pedra facetada, um pouco alta como um bloco partido
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
        for q in bm.verts:
            q.co *= 1.0 + 0.45 * noise.noise(q.co.normalized() * 1.7 + Vector((seed * 5.0, 0, 0)))
            q.co.z *= 0.9
        obj(bm, m, p, (0, 0, seed * 1.3), 0.02)

    box((1.85, 1.85, 0.2), (0, 0, 0.1), soil, 0.05)
    for side in (-1, 1):  # tapete de musgo nas duas margens
        for i in range(34):
            a, c = random.uniform(-0.85, 0.85), side * random.uniform(0.2, 0.9)
            p = at(a, c, 0.19)
            if max(abs(p.x), abs(p.y)) < 0.84:
                rock(p, random.uniform(0.09, 0.17), moss, i + 60)
    for i in range(34):  # veio de lava, estreito e irregular
        a = -0.6 + i * 0.046
        ball(0.07 - i * 0.001, at(a, 0.018 * math.sin(i * 0.8), 0.19), M["warm" if i % 3 else "core"], scale=(1, 1, 0.6))
    for side in (-1, 1):
        # (posição na fenda, afastamento, altura, raio): paredes altas atrás, baixas na frente
        for i, (a, c, z, r) in enumerate(((-0.72, 0.30, 0.55, 0.36), (-0.34, 0.36, 0.62, 0.40), (0.04, 0.42, 0.42, 0.36),
                                          (0.40, 0.46, 0.32, 0.28), (-0.56, 0.66, 0.34, 0.34), (-0.12, 0.72, 0.28, 0.30),
                                          (0.66, 0.50, 0.24, 0.18), (-0.50, 0.30, 0.98, 0.24))):
            p = at(a, c * side, z)
            block(p, r, stone, i * 3 + side)
            if i not in (3, 6):
                rock(p + Vector((0, 0, r * 0.72)), r * 0.58, moss, i + 20 + side)
        for i, (a, c, z) in enumerate(((0.30, 0.20, 0.30), (-0.16, 0.17, 0.42))):  # faces aquecidas
            ball(0.055, at(a, c * side, z), M["core"], scale=(1, 1, 2.6))
        pipe([at(-0.3, 0.42 * side, 1.02), at(0.05, 0.62 * side, 0.72), at(0.16, 0.74 * side, 0.22)], 0.035, root)
    for i, p in enumerate((at(0.55, -0.66, 0.22), at(0.7, 0.34, 0.22), at(0.84, -0.2, 0.22), at(0.3, 0.8, 0.22))):
        block(p, 0.09 + 0.02 * (i % 2), stone, i + 40)

    def fern(origin, size, tone, fronds):
        bm = bmesh.new()
        for f in range(fronds):
            a = f * math.tau / fronds + random.uniform(-0.3, 0.3)
            d = Vector((math.cos(a), math.sin(a), 0))
            for k in range(1, 12):
                t = k / 11
                c = d * size * t + Vector((0, 0, size * (1.3 * t - 1.0 * t * t)))
                for turn in (-1, 1):
                    side = Vector((-d.y, d.x, 0)) * turn
                    leaf(bm, c, side + d * 0.6, size * 0.36 * (1.0 - 0.65 * t), size * 0.11, 0)
        obj(bm, greens[tone], origin)

    fern(at(-0.66, -0.48, 1.0), 0.62, 0, 7)
    fern(at(-0.70, 0.52, 0.92), 0.50, 1, 6)
    fern(at(-0.15, -0.74, 0.62), 0.44, 1, 6)
    fern(at(0.08, 0.76, 0.55), 0.46, 0, 7)
    fern(at(0.50, -0.52, 0.48), 0.34, 0, 6)
    fern(at(0.62, 0.62, 0.26), 0.30, 1, 6)
    for i in range(70):  # capim rasteiro nas bordas da base
        x, y = random.uniform(-0.88, 0.88), random.uniform(-0.88, 0.88)
        if max(abs(x), abs(y)) > 0.6:
            ball(random.uniform(0.04, 0.09), (x, y, 0.2), greens[i % 2], scale=(1, 1, 0.5))


# --- Criaturas ------------------------------------------------------------------
# Coordenadas como no gerador antigo: (frente, altura, lado).
def V(x, y, z=0.0):
    return Vector((x, -z, y))


def creature_data(kind):
    text = open(os.path.join("data", "creatures", kind + ".tres"), encoding="utf8").read()
    color = [float(v) for v in re.search(r"body_color = Color\(([^)]*)\)", text).group(1).split(",")[:3]]
    return color, float(re.search(r"draw_radius = ([\d.]+)", text).group(1))


def shade(color, factor):
    return tuple(max(0.0, min(1.0, c * factor)) ** 2.2 for c in color)


def chitin(name, color, rough=0.28, spots=0.55):
    """Carapaça envernizada, com manchas e poros."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.3
    bsdf.inputs["Coat Weight"].default_value = 0.7
    bsdf.inputs["Coat Roughness"].default_value = 0.08
    coord = nt.nodes.new("ShaderNodeTexCoord")
    tex = nt.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = 9
    tex.inputs["Detail"].default_value = 5
    nt.links.new(coord.outputs["Object"], tex.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.42
    ramp.color_ramp.elements[0].color = (*[c * (1 - spots) for c in color], 1)
    ramp.color_ramp.elements[1].position = 0.62
    ramp.color_ramp.elements[1].color = (*color, 1)
    nt.links.new(tex.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    pores = nt.nodes.new("ShaderNodeTexVoronoi")
    pores.inputs["Scale"].default_value = 38
    nt.links.new(coord.outputs["Object"], pores.inputs["Vector"])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.03
    nt.links.new(pores.outputs["Distance"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def organic(parts, m, parent, voxel=0.014):
    """Une elipsoides numa pele única e lisa. parts: (centro, raios) em (frente, altura, lado)."""
    bm = bmesh.new()
    for center, radius in parts:
        made = bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)["verts"]
        c = V(*center)
        for v in made:
            v.co = c + Vector((v.co.x * radius[0], v.co.y * radius[2], v.co.z * radius[1]))
    o = obj(bm, m, smooth=True, parent=parent)
    mod = o.modifiers.new("r", "REMESH")
    mod.mode, mod.voxel_size, mod.use_smooth_shade = "VOXEL", voxel, True
    mod = o.modifiers.new("s", "SMOOTH")
    mod.factor, mod.iterations = 0.6, 3
    return o


def limb(points, radii, m, parent):
    """Membro liso que afina; cada ponto tem a própria espessura."""
    curve = bpy.data.curves.new("l", "CURVE")
    curve.dimensions, curve.bevel_depth, curve.use_fill_caps = "3D", 1.0, True
    curve.bevel_resolution = 3
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for p, co, r in zip(spline.points, points, radii):
        p.co, p.radius = (*co, 1), r
    curve.materials.append(m)
    o = bpy.data.objects.new("l", curve)
    o.parent = parent
    bpy.context.scene.collection.objects.link(o)
    return o


def legs(pairs, length, spread, height, thick, phase, m, parent):
    """Andar em trípode: metade apoia enquanto a outra avança."""
    for i in range(pairs):
        x = length + (-2 * length) * i / max(pairs - 1, 1)
        for side in (-1.0, 1.0):
            t = (phase + (i % 2) * 0.5 + (0.0 if side < 0 else 0.5)) % 1.0
            stride, lift = length * 0.42, 0.0
            if t < 0.6:
                swing = stride - 2 * stride * t / 0.6
            else:
                u = (t - 0.6) / 0.4
                swing = -stride + 2 * stride * u * u * (3 - 2 * u)
                lift = math.sin(u * math.pi) * height * 0.6
            splay = (i - (pairs - 1) * 0.5) * -length * 0.35
            hip = V(x * 0.55, height, side * spread * 0.38)
            foot = V(x + splay + swing, lift + thick * 0.4, side * spread * 1.08)
            knee = hip.lerp(foot, 0.42) + V(0, height * 0.75 + lift * 0.3, side * spread * 0.12)
            ankle = knee.lerp(foot, 0.72) + V(0, -height * 0.05, side * spread * 0.1)
            limb([hip, hip.lerp(knee, 0.5), knee], [thick * 0.8, thick * 1.25, thick * 0.7], m, parent)
            limb([knee, knee.lerp(ankle, 0.4), ankle], [thick * 0.75, thick * 0.9, thick * 0.4], m, parent)
            limb([ankle, foot, foot + V(thick * 1.8, -thick * 0.3, side * thick * 0.8)], [thick * 0.45, thick * 0.35, 0.003], m, parent)
            for joint, r in ((knee, 0.85), (ankle, 0.55)):
                ball(thick * r, joint, m, parent=parent)
            for k in (0.3, 0.55, 0.8):  # espinhos
                base = knee.lerp(ankle, k)
                limb([base, base + V(-thick * 0.7, thick * 1.3, side * thick * 0.5)], [thick * 0.22, 0.002], m, parent)


def face(at, r, shell, black, eye, parent):
    """Cabeça: crânio, olhos compostos e peças da boca (parte que não se mexe)."""
    organic([(at, (r, r * 0.8, r * 0.9)), ((at[0] + r * 0.6, at[1] - r * 0.25, 0), (r * 0.55, r * 0.42, r * 0.55))], shell, parent, 0.01)
    for side in (-1, 1):
        e = V(at[0] + r * 0.55, at[1] + r * 0.28, side * r * 0.68)
        ball(r * 0.36, e, eye, parent=parent)
        ball(r * 0.08, e + V(r * 0.26, r * 0.22, side * r * 0.1), black, parent=parent)
        limb([V(at[0] + r, at[1] - r * 0.45, side * r * 0.2), V(at[0] + r * 1.45, at[1] - r * 0.7, side * r * 0.1)], [r * 0.14, 0.004], black, parent)


def jaws(at, r, size, phase, m, parent):
    opening = 0.55 + 0.45 * math.sin(phase * math.tau + 1.0)
    for side in (-1, 1):
        a = V(at[0] + r * 0.8, at[1] - r * 0.35, side * r * 0.38)
        b = a + V(size * 0.6, -size * 0.04, side * size * 0.45 * opening)
        c = b + V(size * 0.45, 0, -side * size * 0.15)
        d = c + V(size * 0.12, 0, -side * size * 0.42)
        limb([a, b, c, d], [size * 0.17, size * 0.15, size * 0.09, 0.003], m, parent)
        for k in (0.3, 0.7):
            base = b.lerp(c, k)
            limb([base, base + V(size * 0.03, 0, -side * size * 0.2)], [size * 0.06, 0.002], m, parent)


def antennae(at, r, size, phase, m, parent):
    for side in (-1, 1):
        sway = math.sin(phase * math.tau + side) * size * 0.12
        root = V(at[0] + r * 0.5, at[1] + r * 0.6, side * r * 0.3)
        mid = root + V(size * 0.35, size * 0.55, side * size * 0.25)
        tip = mid + V(size * 0.55, size * 0.05 + sway, side * size * 0.3)
        limb([root, mid, tip], [0.015, 0.011, 0.003], m, parent)


def wing(root, length, width, side, flap, m, vein, parent):
    base = V(*root)
    along = V(-math.cos(flap) * 0.8, math.sin(flap), side * math.cos(flap) * 0.6).normalized()
    across = along.cross(Vector((0, 0, 1))).normalized() * width
    bm = bmesh.new()
    outline = [bm.verts.new(base + along * (length * 2.0 * i / 12) + across * math.sin(math.pi * i / 12) ** 0.6 * k)
               for k, rng_ in ((1, range(13)), (-0.55, range(11, 0, -1))) for i in rng_]
    bm.faces.new(outline)
    obj(bm, m, parent=parent)
    for k in (-0.3, 0.15, 0.6):
        limb([base, base + along * length * 1.1 + across * k, base + along * length * 1.85 + across * k * 0.3], [0.008, 0.005, 0.002], vein, parent)


def make_creature(kind):
    """Devolve a função que monta uma pose (fase 0..1). O corpo fixo é montado uma vez só."""
    color, radius = creature_data(kind)
    skin = chitin("skin", shade(color, 0.95))
    deep = chitin("deep", shade(color, 0.38), 0.32, 0.4)
    light = chitin("light", shade(color, 1.3), 0.2, 0.35)
    black = chitin("black", (0.006, 0.004, 0.006), 0.15, 0.0)
    horn = chitin("horn", (0.72, 0.58, 0.32), 0.3, 0.45)
    membrane = mat_glass("wing", (0.55, 0.80, 1.0), 0.06)

    def glow(name, c, strength=1.4):
        return mat(name, c, glow=strength)

    scene = bpy.context.scene
    body = bpy.data.objects.new("body", None)
    scene.collection.objects.link(body)
    b = body

    if kind == "infiltrator":
        eye = glow("eye", (1.0, 0.55, 0.01))
        organic([((-0.06 - i * 0.07, 0.2 + i * 0.004, 0), (0.07 - i * 0.008, 0.06 - i * 0.006, 0.075 - i * 0.009)) for i in range(6)], skin, b, 0.01)
        organic([((0.09, 0.23, 0), (0.12, 0.07, 0.07)), ((0.17, 0.25, 0), (0.06, 0.05, 0.04)), ((0.23, 0.29, 0), (0.05, 0.04, 0.035))], light, b, 0.01)
        head = (0.28, 0.31, 0)
        face(head, 0.072, skin, black, eye, b)
        spec = (3, 0.24, 0.30, 0.14, 0.022)
        head_r, jaw, ant = 0.072, 0.07, 0.24
    elif kind == "raider":
        eye = glow("eye", (1.0, 0.40, 0.004))
        for side in (-1, 1):
            organic([((-0.13, 0.26, side * 0.095), (0.24, 0.14, 0.125)), ((-0.24, 0.24, side * 0.08), (0.15, 0.12, 0.10))], skin, b)
            for k in range(4):
                ball(0.022, V(-0.28 + k * 0.1, 0.385 - abs(k - 1.5) * 0.02, side * 0.14), horn, parent=b)
        organic([((-0.1, 0.2, 0), (0.26, 0.11, 0.2)), ((0.13, 0.25, 0), (0.12, 0.11, 0.17))], deep, b)
        head = (0.29, 0.22, 0)
        face(head, 0.095, light, black, eye, b)
        spec = (3, 0.26, 0.35, 0.13, 0.03)
        head_r, jaw, ant = 0.095, 0.21, 0.14
    elif kind == "brute":
        eye = glow("eye", (1.0, 0.14, 0.004))
        for side in (-1, 1):
            organic([((-0.16, 0.45, side * 0.11), (0.3, 0.2, 0.16)), ((-0.3, 0.4, side * 0.09), (0.2, 0.18, 0.13))], skin, b, 0.018)
        organic([((-0.12, 0.34, 0), (0.33, 0.14, 0.22)), ((0.19, 0.43, 0), (0.18, 0.2, 0.23))], deep, b, 0.018)
        head = (0.39, 0.35, 0)
        face(head, 0.125, deep, black, eye, b)
        limb([V(0.46, 0.4), V(0.62, 0.5), V(0.7, 0.66), V(0.66, 0.84)], [0.08, 0.06, 0.035, 0.004], horn, b)
        limb([V(0.62, 0.5), V(0.76, 0.56)], [0.035, 0.003], horn, b)
        limb([V(0.24, 0.58), V(0.34, 0.72), V(0.46, 0.75)], [0.07, 0.04, 0.003], horn, b)
        for side in (-1, 1):
            for k in range(3):
                limb([V(-k * 0.13, 0.62 - k * 0.035, side * 0.16), V(-0.07 - k * 0.14, 0.74 - k * 0.05, side * 0.23)], [0.035, 0.003], horn, b)
        spec = (3, 0.3, 0.42, 0.21, 0.058)
        head_r, jaw, ant = 0.125, 0.18, 0.0
    elif kind == "armored":
        eye = glow("eye", (1.0, 0.03, 0.006))
        spot = glow("spot", (0.01, 0.45, 1.0))
        organic([((-0.04, 0.18, 0), (0.34, 0.1, 0.22))], deep, b)
        for i in range(6):
            k = 1.0 - abs(i - 2.3) * 0.085
            x = 0.24 - i * 0.11
            organic([((x, 0.22, 0), (0.09, 0.21 * k, 0.3 * k))], skin, b, 0.012)
            limb([V(x - 0.04, 0.22 + 0.21 * k * math.cos(a / 10), 0.3 * k * math.sin(a / 10)) for a in range(-16, 17, 2)], [0.013] * 17, horn, b)
            ball(0.024, V(x, 0.22 + 0.215 * k, 0), spot, parent=b)
            for side in (-1, 1):
                limb([V(x, 0.14, side * 0.27 * k), V(x - 0.05, 0.1, side * 0.37 * k)], [0.03, 0.002], deep, b)
        head = (0.39, 0.19, 0)
        face(head, 0.1, light, black, eye, b)
        spec = (4, 0.29, 0.34, 0.1, 0.032)
        head_r, jaw, ant = 0.1, 0.08, 0.2
    elif kind == "predator":
        eye = glow("eye", (1.0, 0.004, 0.22))
        for i in range(6):
            a = i / 6.0
            w = 1.0 - abs(a - 0.3) * 0.7
            organic([((-0.2 - 0.34 * a, 0.34 + math.sin(a * math.pi * 0.8) * 0.16, 0), (0.06 * w + 0.012, 0.09 * w, 0.1 * w))], skin if i % 2 == 0 else black, b, 0.009)
        limb([V(-0.53, 0.40), V(-0.62, 0.36), V(-0.70, 0.26)], [0.035, 0.018, 0.001], horn, b)
        limb([V(-0.2, 0.34), V(-0.08, 0.31), V(0.02, 0.32)], [0.03, 0.022, 0.036], black, b)
        organic([((0.11, 0.33, 0), (0.14, 0.11, 0.11)), ((0.2, 0.36, 0), (0.07, 0.06, 0.06))], deep, b, 0.01)
        for side in (-1, 1):
            for k in range(4):
                limb([V(0.17 - k * 0.07, 0.42, side * 0.06), V(0.12 - k * 0.09, 0.54, side * 0.1)], [0.016, 0.001], light, b)
        head = (0.31, 0.36, 0)
        face(head, 0.105, skin, black, eye, b)
        spec = (3, 0.29, 0.32, 0.2, 0.026)
        head_r, jaw, ant = 0.105, 0.14, 0.22
    else:  # adaptive: inseto cristalino
        eye = glow("eye", (0.006, 0.8, 1.0))
        gem = mat_glass("gem", shade(color, 1.4), 0.5)
        organic([((-0.08, 0.26, 0), (0.22, 0.13, 0.19)), ((-0.24, 0.25, 0), (0.12, 0.09, 0.12)), ((-0.33, 0.24, 0), (0.07, 0.06, 0.08))], skin, b)
        for i in range(9):
            a = math.tau * i / 9.0 + 0.3
            at = V(math.cos(a) * 0.14 - 0.08, 0.34, math.sin(a) * 0.13)
            lean = V(math.cos(a), 0, math.sin(a)) * 0.9
            n = len(scene.collection.objects)
            crystal(at, 0.15 + (i % 3) * 0.07, 0.042, lean, gem)
            for o in list(scene.collection.objects)[n:]:
                o.parent = b
        ball(0.075, V(-0.08, 0.43), glow("core", (1.0, 0.75, 0.15), 2.0), parent=b)
        head = (0.19, 0.27, 0)
        face(head, 0.095, light, black, eye, b)
        spec = (3, 0.24, 0.34, 0.13, 0.028)
        head_r, jaw, ant = 0.095, 0.1, 0.2

    root = bpy.data.objects.new("root", None)
    scene.collection.objects.link(root)
    body.parent = root
    root.scale = ((0.75 + radius / 22.0) * (0.9 if kind == "brute" else 1.0),) * 3
    moving = []

    def pose(direction, phase):
        for o in moving:
            data = o.data
            bpy.data.objects.remove(o)
            (bpy.data.meshes if isinstance(data, bpy.types.Mesh) else bpy.data.curves).remove(data)
        moving.clear()
        before = set(scene.collection.objects)
        legs(*spec, phase, deep, root)
        jaws(head, head_r, jaw, phase, black, body)
        if ant:
            antennae(head, head_r, ant, phase, black, body)
        if kind in ("infiltrator", "predator"):
            big = kind == "predator"
            flap = (0.35 if big else 0.25) + (0.45 if big else 0.35) * math.sin(phase * math.tau * 2.0)
            for side in (-1, 1):
                wing((0.1, 0.43, side * 0.05) if big else (0.05, 0.3, side * 0.04), 0.26 if big else 0.19, 0.1 if big else 0.075, side, flap, membrane, deep, body)
        moving.extend(set(scene.collection.objects) - before)
        body.location.z = math.sin(phase * math.tau * 2.0) * 0.012
        root.rotation_euler.z = -direction * math.tau / 32  # 0 a 90 graus

    return pose


def creatures(wanted):
    for kind in ("infiltrator", "raider", "brute", "armored", "predator", "adaptive"):
        if not wanted(kind):
            continue
        scene = reset()
        scene.cycles.samples = 24
        scene.render.use_persistent_data = True
        camera(scene, 200, 190, 138)
        random.seed(3)
        pose = make_creature(kind)
        for d in range(9):
            for f in range(20):
                if PREVIEW and (d, f) != (0, 2):
                    continue
                pose(d, f / 20.0)
                shot("creature_%s_%d_%d" % (kind, d, f))


PREVIEW = "preview" in sys.argv


# --- Terreno ---------------------------------------------------------------------
# Coordenadas de grade (gx, gy) -> Blender (gx, -gy, altura). Mesmas 6 imagens do jogo.
WORLD = (4608.0, 2592.0)
WORLD_PPU = PPU * 0.5
TILES = (3, 2)
TILE_PX = (3087, 2604)


class Route:
    def __init__(self):
        text = open(os.path.join("data", "map", "planet_01_map.tres"), encoding="utf8").read()
        line = re.search(r"^waypoints = .*$", text, re.M).group(0)
        points = [(int(x), int(y)) for x, y in re.findall(r"Vector2i\((-?\d+), (-?\d+)\)", line)]
        ext = int(re.search(r"route_extension_cells = (\d+)", text).group(1))
        self.grid = 32

        def step(a, b):
            return ((b[0] > a[0]) - (b[0] < a[0]), (b[1] > a[1]) - (b[1] < a[1]))

        d_in, d_out = step(points[0], points[1]), step(points[-2], points[-1])
        points = ([(points[0][0] - d_in[0] * 40, points[0][1] - d_in[1] * 40)] + points +
                  [(points[-1][0] + d_out[0] * 40, points[-1][1] + d_out[1] * 40)])
        # corredor de 4 blocos: c-1 .. c+2, centro em c + 0,5
        self.points = [(x + 0.5, y + 0.5) for x, y in points]
        # linha por onde as criaturas andam (waypoints sem o +0,5), com as quinas arredondadas como no jogo
        samples = []
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            steps = int(max(abs(bx - ax), abs(by - ay)) / 0.1)
            samples += [(ax + (bx - ax) * i / steps, ay + (by - ay) * i / steps) for i in range(steps)]
        self.walk = KDTree(len(samples))
        for i in range(len(samples)):
            near = samples[max(i - 6, 0):i + 7]
            self.walk.insert((sum(p[0] for p in near) / len(near), sum(p[1] for p in near) / len(near), 0), i)
        self.walk.balance()

    def distance(self, x, y):
        """Blocos até a borda do caminho; negativo dentro dele."""
        best = 1e9
        for (ax, ay), (bx, by) in zip(self.points, self.points[1:]):
            dx = x - min(max(x, min(ax, bx)), max(ax, bx))
            dy = y - min(max(y, min(ay, by)), max(ay, by))
            best = min(best, max(abs(dx), abs(dy)))
        return best - 2.0

    def outside(self, x, y):
        """Blocos fora da área jogável (negativo dentro)."""
        return max(-0.5 - x, x - (self.grid - 0.5), -0.5 - y, y - (self.grid - 0.5))


def smooth01(a, b, v):
    t = min(max((v - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def ground_height(route, x, y):
    n = noise.noise
    d = route.distance(x, y)
    far = smooth01(2.0, 10.0, route.outside(x, y)) * smooth01(1.0, 5.0, d)
    h = far * (1.3 + 2.0 * max(0.0, n((x * 0.07, y * 0.07, 2.0))) + 0.5 * n((x * 0.25, y * 0.25, 5.0)))
    h += 0.02 * n((x * 0.9, y * 0.9, 0.0))
    h += 0.10 * math.exp(-((d - 0.35) ** 2) * 9.0)  # beirada do caminho
    h -= 0.06 * smooth01(0.3, -0.5, d)
    return h


def terrain_material():
    m = bpy.data.materials.new("terrain")
    m.use_nodes = True
    nt = m.node_tree
    link = nt.links.new
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.95
    bsdf.inputs["Specular IOR Level"].default_value = 0.15
    coord = nt.nodes.new("ShaderNodeTexCoord")

    def mapped(scale, angle):
        node = nt.nodes.new("ShaderNodeMapping")
        node.inputs["Scale"].default_value = (scale,) * 3
        node.inputs["Rotation"].default_value = (0, 0, angle)
        link(coord.outputs["Object"], node.inputs["Vector"])
        return node.outputs["Vector"]

    def image(name, file, vector, data=False):
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(os.path.join(TEX, name, file), check_existing=True)
        if data:
            node.image.colorspace_settings.name = "Non-Color"
        link(vector, node.inputs["Vector"])
        return node.outputs["Color"]

    def noise_mask(scale, low, high, detail=6):
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = scale
        tex.inputs["Detail"].default_value = detail
        link(coord.outputs["Object"], tex.inputs["Vector"])
        ramp = nt.nodes.new("ShaderNodeMapRange")
        ramp.inputs["From Min"].default_value = low
        ramp.inputs["From Max"].default_value = high
        link(tex.outputs["Fac"], ramp.inputs["Value"])
        return ramp.outputs["Result"]

    def mix(a, b, factor, mode="MIX"):
        node = nt.nodes.new("ShaderNodeMixRGB")
        node.blend_type = mode
        for socket, value in (("Color1", a), ("Color2", b), ("Fac", factor)):
            if isinstance(value, (int, float)):
                node.inputs[socket].default_value = value
            elif isinstance(value, tuple):
                node.inputs[socket].default_value = (*value, 1)
            else:
                link(value, node.inputs[socket])
        return node.outputs["Color"]

    def photo(name, tint, scale=0.23):
        # duas amostras giradas, alternadas por ruído, escondem a repetição
        both = mix(image(name, "color.jpg", mapped(scale, 0.0)), image(name, "color.jpg", mapped(scale * 0.71, 0.66)), noise_mask(0.13, 0.42, 0.58))
        return mix(both, tint, 1.0, "MULTIPLY")

    def math_node(op, a, b):
        node = nt.nodes.new("ShaderNodeMath")
        node.operation = op
        for i, value in enumerate((a, b)):
            if isinstance(value, (int, float)):
                node.inputs[i].default_value = value
            else:
                link(value, node.inputs[i])
        return node.outputs["Value"]

    color = mix(photo("Ground037", (0.40, 0.40, 0.33)), photo("Grass004", (0.30, 0.42, 0.30)), noise_mask(0.11, 0.44, 0.60))
    color = mix(color, photo("Moss002", (0.22, 0.34, 0.30)), noise_mask(0.075, 0.50, 0.62))
    color = mix(color, photo("Gravel023", (0.16, 0.15, 0.13), 0.3), noise_mask(0.09, 0.66, 0.74))
    attr = nt.nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "path"  # distância à borda do caminho, em blocos
    wobbled = math_node("ADD", attr.outputs["Fac"], math_node("MULTIPLY", math_node("SUBTRACT", noise_mask(0.9, 0.0, 1.0), 0.5), 1.1))
    road = nt.nodes.new("ShaderNodeMapRange")
    road.inputs["From Min"].default_value = -0.15
    road.inputs["From Max"].default_value = 0.35
    road.inputs["To Min"].default_value = 1.0
    road.inputs["To Max"].default_value = 0.0
    link(wobbled, road.inputs["Value"])
    earth = photo("Ground103", (0.95, 0.66, 0.42), 0.26)
    earth = mix(earth, photo("Gravel023", (0.45, 0.33, 0.22), 0.45), noise_mask(0.35, 0.55, 0.68))
    earth = mix(earth, (0.55, 0.45, 0.38), noise_mask(0.55, 0.48, 0.66), "MULTIPLY")

    def band(value, inner, outer):
        """1 até `inner`, 0 a partir de `outer`."""
        node = nt.nodes.new("ShaderNodeMapRange")
        node.interpolation_type = "SMOOTHSTEP"
        node.inputs["From Min"].default_value = inner
        node.inputs["From Max"].default_value = outer
        node.inputs["To Min"].default_value = 1.0
        node.inputs["To Max"].default_value = 0.0
        link(value, node.inputs["Value"])
        return node.outputs["Result"]

    # terra pisada: faixa compactada, sulcos tortuosos e pegadas onde as criaturas passam
    walk = nt.nodes.new("ShaderNodeAttribute")
    walk.attribute_name = "walk"
    lateral = math_node("ADD", walk.outputs["Fac"], math_node("MULTIPLY", math_node("SUBTRACT", noise_mask(0.45, 0.3, 0.7, 2), 0.5), 0.55))
    earth = mix(earth, (0.68, 0.62, 0.56), band(lateral, 0.7, 1.35), "MULTIPLY")
    for offset, depth in ((0.3, 0.25), (0.85, 0.15)):
        rut = band(math_node("ABSOLUTE", math_node("SUBTRACT", lateral, offset), 0.0), 0.04, 0.17)
        earth = mix(earth, (0.36, 0.29, 0.24), math_node("MULTIPLY", rut, math_node("ADD", noise_mask(1.6, 0.35, 0.6), depth)), "MULTIPLY")
    prints = math_node("MULTIPLY", noise_mask(3.2, 0.52, 0.60, 1), band(lateral, 1.1, 1.6))
    earth = mix(earth, (0.33, 0.27, 0.23), prints, "MULTIPLY")
    color = mix(color, earth, road.outputs["Result"])
    color = mix(color, (0.62, 0.66, 0.72), noise_mask(0.035, 0.45, 0.62), "MULTIPLY")
    link(color, bsdf.inputs["Base Color"])
    bump = nt.nodes.new("ShaderNodeNormalMap")
    bump.inputs["Strength"].default_value = 1.5
    link(image("Ground037", "normalgl.jpg", mapped(0.23, 0.0), True), bump.inputs["Color"])
    link(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def mesh_of(build):
    """Gera uma malha-modelo (para repetir por instância) a partir de um bmesh."""
    bm = bmesh.new()
    mats = build(bm)
    mesh = bpy.data.meshes.new("proto")
    bm.to_mesh(mesh)
    bm.free()
    for m in mats:
        mesh.materials.append(m)
    return mesh


def instance(mesh, loc, scale, rz, tilt=0.0):
    o = bpy.data.objects.new("i", mesh)
    bpy.context.scene.collection.objects.link(o)
    o.location, o.scale = loc, (scale,) * 3
    o.rotation_euler = (random.uniform(-tilt, tilt), random.uniform(-tilt, tilt), rz)
    return o


def leaf(bm, at, direction, length, width, index):
    d = direction.normalized()
    side = d.orthogonal().normalized() * width
    tip = at + d * length
    mid = at + d * length * 0.5
    face = bm.faces.new([bm.verts.new(p) for p in (at, mid + side, tip, mid - side)])
    face.material_index = index


def rand_dir():
    return Vector((random.gauss(0, 1), random.gauss(0, 1), random.gauss(0, 1))).normalized()


def prototypes():
    greens = [mat("g%d" % i, c, 0.0, 0.5) for i, c in enumerate(((0.035, 0.12, 0.02), (0.08, 0.17, 0.025), (0.02, 0.10, 0.07), (0.16, 0.06, 0.18)))]
    bark = mat("bark", (0.35, 0.27, 0.2), 0.0, 0.9, "Bark012", 1.5)
    stone = mat("boulder", (0.34, 0.33, 0.31), 0.0, 0.92, "Rock058", 0.9)
    mossy = mat("mossy", (0.26, 0.40, 0.24), 0.0, 0.95, "Moss002", 1.6)

    def tuft(tone):
        def build(bm):
            for _ in range(34):
                a, lean = random.uniform(0, math.tau), random.uniform(0.3, 1.0)
                h, w = random.uniform(0.18, 0.42), 0.017
                d = Vector((math.cos(a), math.sin(a), 0))
                side = Vector((-d.y, d.x, 0)) * w
                base = d * random.uniform(0, 0.09)
                mid = base + d * h * lean * 0.35 + Vector((0, 0, h * 0.7))
                tip = base + d * h * lean + Vector((0, 0, h * (1.0 - lean * 0.35)))
                v = [bm.verts.new(p) for p in (base - side, base + side, mid + side * 0.7, mid - side * 0.7, tip)]
                bm.faces.new(v[:4])
                bm.faces.new((v[3], v[2], v[4]))
            return [greens[tone]]
        return build

    def bush(tone):
        def build(bm):
            for _ in range(260):
                d = rand_dir()
                d.z = abs(d.z)
                leaf(bm, d * random.uniform(0.15, 0.55), d + rand_dir() * 0.7, 0.17, 0.055, 0)
            return [greens[tone]]
        return build

    def tree(tone):
        def build(bm):
            made = bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.17, radius2=0.07, depth=2.0)["verts"]
            bmesh.ops.translate(bm, verts=made, vec=(0, 0, 1.0))
            for _ in range(11):
                c = Vector((random.uniform(-0.8, 0.8), random.uniform(-0.8, 0.8), random.uniform(1.6, 2.8)))
                for _ in range(230):
                    d = rand_dir()
                    leaf(bm, c + d * random.uniform(0.2, 0.55), d + rand_dir(), 0.2, 0.07, 1)
            return [bark, greens[tone]]
        return build

    def boulder(seed, m):
        def build(bm):
            bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
            for v in bm.verts:
                d = v.co.normalized()
                v.co *= 1.0 + 0.55 * noise.noise(d * 1.4 + Vector((seed * 6.0, 0, 0))) + 0.22 * noise.noise(d * 4.5)
                v.co.z *= 0.72
            return [m]
        return build

    petals = [mat("petal%d" % i, c, 0.0, 0.5) for i, c in enumerate(((0.55, 0.45, 0.06), (0.62, 0.62, 0.55), (0.35, 0.10, 0.45)))]

    def flower(tone):
        def build(bm):
            for _ in range(5):
                c = Vector((random.uniform(-0.12, 0.12), random.uniform(-0.12, 0.12), random.uniform(0.1, 0.22)))
                for k in range(5):
                    a = k * math.tau / 5
                    leaf(bm, c, Vector((math.cos(a), math.sin(a), 0.25)), 0.055, 0.022, 1)
                leaf(bm, Vector((c.x, c.y, 0)), Vector((0, 0, 1)), c.z, 0.008, 0)
            return [greens[1], petals[tone]]
        return build

    def log(bm):
        made = bmesh.ops.create_cone(bm, cap_ends=True, segments=10, radius1=0.15, radius2=0.12, depth=1.5)["verts"]
        bmesh.ops.rotate(bm, verts=made, cent=(0, 0, 0), matrix=mathutils.Matrix.Rotation(math.pi / 2, 3, "Y"))
        return [bark]

    return dict(
        flower=[mesh_of(flower(i)) for i in range(3)],
        log=[mesh_of(log)],
        tuft=[mesh_of(tuft(i)) for i in range(3)],
        bush=[mesh_of(bush(i)) for i in (0, 1, 2, 3)],
        tree=[mesh_of(tree(i)) for i in (0, 1, 2)] + [mesh_of(tree(0))],
        rock=[mesh_of(boulder(i, stone)) for i in range(4)] + [mesh_of(boulder(7, mossy))],
    )


def build_terrain(route):
    step, lo, hi = 0.28, -56.0, 88.0
    n = int((hi - lo) / step)
    bm = bmesh.new()
    rows = []
    for j in range(n + 1):
        gy = lo + j * step
        rows.append([bm.verts.new((lo + i * step, -gy, ground_height(route, lo + i * step, gy))) for i in range(n + 1)])
    for j in range(n):
        for i in range(n):
            bm.faces.new((rows[j][i], rows[j + 1][i], rows[j + 1][i + 1], rows[j][i + 1]))
    mesh = bpy.data.meshes.new("ground")
    bm.to_mesh(mesh)
    bm.free()
    attr = mesh.attributes.new("path", "FLOAT", "POINT")
    attr.data.foreach_set("value", [route.distance(v.co.x, -v.co.y) for v in mesh.vertices])
    attr = mesh.attributes.new("walk", "FLOAT", "POINT")
    attr.data.foreach_set("value", [route.walk.find((v.co.x, -v.co.y, 0))[2] for v in mesh.vertices])
    mesh.materials.append(terrain_material())
    ground = bpy.data.objects.new("ground", mesh)
    bpy.context.scene.collection.objects.link(ground)
    for p in mesh.polygons:
        p.use_smooth = True

    random.seed(20261226)
    lib = prototypes()

    def put(kind, gx, gy, scale, sink=0.0, tilt=0.0):
        instance(random.choice(lib[kind]), (gx, -gy, ground_height(route, gx, gy) - sink), scale, random.uniform(0, math.tau), tilt)

    def point(low=-48.0, high=80.0):
        return random.uniform(low, high), random.uniform(low, high)

    # capim em moitas: ralo e baixo onde se constrói, farto fora
    for _ in range(9000):
        gx, gy = point()
        inside = route.outside(gx, gy) < 0
        if inside and (noise.noise((gx * 0.16, gy * 0.16, 9.0)) < 0.12 or random.random() < 0.45):
            continue
        for _ in range(random.randint(2, 7)):
            x, y = gx + random.gauss(0, 0.45), gy + random.gauss(0, 0.45)
            if route.distance(x, y) > 0.35:
                put("tuft", x, y, random.uniform(0.35, 0.75) if inside else random.uniform(0.7, 1.5))
    # pedrinhas, também sobre o caminho
    for _ in range(9000):
        gx, gy = point(-20.0, 52.0)
        put("rock", gx, gy, random.uniform(0.025, 0.09), 0.0, 0.5)
    for _ in range(1500):
        gx, gy = point()
        d = route.distance(gx, gy)
        if 0.1 < d < 0.8:  # pedras na beirada do caminho
            put("rock", gx, gy, random.uniform(0.12, 0.3), 0.03, 0.4)
    # vegetação baixa dentro da área: só enfeite, os prédios ficam por cima
    def inside(gap=0.8):
        while True:
            gx, gy = random.uniform(0.0, 31.0), random.uniform(0.0, 31.0)
            if route.distance(gx, gy) > gap:
                return gx, gy

    for _ in range(170):  # touceiras de folhas
        gx, gy = inside()
        for _ in range(random.randint(1, 3)):
            put("bush", gx + random.gauss(0, 0.4), gy + random.gauss(0, 0.4), random.uniform(0.2, 0.42), 0.03)
    for _ in range(90):  # canteiros de flores
        gx, gy = inside()
        tone = random.choice(lib["flower"])
        for _ in range(random.randint(4, 10)):
            x, y = gx + random.gauss(0, 0.35), gy + random.gauss(0, 0.35)
            instance(tone, (x, -y, ground_height(route, x, y)), random.uniform(0.7, 1.2), random.uniform(0, math.tau))
    for _ in range(45):  # pedras com musgo
        put("rock", *inside(), random.uniform(0.18, 0.36), 0.03, 0.3)
    for _ in range(12):  # troncos caídos
        gx, gy = inside(1.5)
        instance(lib["log"][0], (gx, -gy, ground_height(route, gx, gy) + 0.1), random.uniform(0.7, 1.1), random.uniform(0, math.tau))
    # arbustos, árvores e rochedos só fora da área jogável
    for _ in range(5200):
        gx, gy = point()
        o = route.outside(gx, gy)
        if o > 0.8 and route.distance(gx, gy) > 1.2:
            put("bush", gx, gy, random.uniform(0.5, 1.2))
    for _ in range(2600):
        gx, gy = point()
        o = route.outside(gx, gy)
        if o > 3.0 and route.distance(gx, gy) > 2.5 and noise.noise((gx * 0.09, gy * 0.09, 4.0)) > -0.15:
            put("tree", gx, gy, random.uniform(0.6, 1.15), 0.1)
    # muralha de rochas acompanhando a borda da área
    for side in range(4):
        t = -3.0
        while t < 35.0:
            edge = random.uniform(1.6, 3.2)
            gx, gy = ((t, -edge), (31 + edge, t), (t, 31 + edge), (-edge, t))[side]
            t += random.uniform(0.7, 1.3)
            if route.distance(gx, gy) > 1.6:
                put("rock", gx, gy, random.uniform(0.7, 1.7), 0.35, 0.25)
    for _ in range(700):
        gx, gy = point()
        if route.outside(gx, gy) > 3.0 and route.distance(gx, gy) > 2.5:
            put("rock", gx, gy, random.uniform(0.4, 1.3), 0.2, 0.3)


def terrain(wanted):
    import numpy as np
    out = os.path.join(OUT, "..", "terrain")
    scene = reset()
    scene.cycles.samples = 40
    scene.render.use_persistent_data = True
    scene.render.film_transparent = False
    scene.view_settings.exposure = 0.2
    build_terrain(Route())
    tile = (WORLD[0] / TILES[0], WORLD[1] / TILES[1])
    scale = TILE_PX[0] / tile[0]
    pad = 24
    w, h = TILE_PX[0] + pad * 2, TILE_PX[1] + pad * 2
    camera(scene, w, h, h * 0.5)
    cam = scene.camera
    cam.data.ortho_scale = (w / scale) / WORLD_PPU
    cam.data.clip_end = 1000
    origin = (0.0 - WORLD[0] / 2, 496.0 - WORLD[1] / 2)  # centro da grade na tela: (0, 496)
    for y in range(TILES[1]):
        for x in range(TILES[0]):
            name = "terrain_%d_%d" % (x, y)
            if not wanted(name):
                continue
            mx, my = origin[0] + tile[0] * (x + 0.5), origin[1] + tile[1] * (y + 0.5)
            gx, gy = (mx / 32 + my / 16) * 0.5, (my / 16 - mx / 32) * 0.5
            cam.location = Vector((gx, -gy, 0)) + BACK * 200
            path = os.path.join(out, name + ".png")
            scene.render.filepath = path
            bpy.ops.render.render(write_still=True)
            img = bpy.data.images.load(path)
            px = np.empty(w * h * 4, np.float32)
            img.pixels.foreach_get(px)
            cut = px.reshape(h, w, 4)[pad:h - pad, pad:w - pad]
            final = bpy.data.images.new(name, TILE_PX[0], TILE_PX[1], alpha=False)
            final.pixels.foreach_set(cut.ravel())
            final.filepath_raw, final.file_format = path, "PNG"
            final.save()
            bpy.data.images.remove(img)
            bpy.data.images.remove(final)


def save_faded():
    """Desfaz a sombra antes da borda da imagem, para não sair cortada em linha reta."""
    import numpy as np
    path = bpy.context.scene.render.filepath
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    x, y = np.arange(w), np.arange(h)
    edge = np.minimum(np.minimum(x, w - 1 - x)[None, :], np.minimum(y, h - 1 - y)[:, None])
    px[..., 3] *= np.clip((edge - 1) / 26.0, 0.0, 1.0)
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    bpy.data.images.remove(img)


def shot(name):
    bpy.context.scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


def sprite(name, build, size=(340, 420), anchor_y=320, shadow=1.85, scale=1.0):
    scene = reset()
    scene.cycles.samples = 64
    camera(scene, size[0], size[1], anchor_y)
    build(materials())
    if scale != 1.0:
        root = bpy.data.objects.new("root", None)
        scene.collection.objects.link(root)
        for o in list(scene.collection.objects):
            if o.parent is None and o.type in ("MESH", "CURVE", "EMPTY") and o != root:
                o.parent = root
        root.scale = (scale,) * 3
    if shadow:
        catcher(shadow)
    shot(name)
    if shadow:
        save_faded()


TOWERS = ("machine_gun", "laser", "flamethrower", "missile_launcher")


def run(args):
    os.makedirs(OUT, exist_ok=True)
    only = [a[5:] for a in args if a.startswith("only:")]
    wanted = lambda name: not only or any(o in name for o in only)
    if "buildings" in args:
        jobs = {t: (lambda M, t=t: tower_base(M, t)) for t in TOWERS}
        jobs.update({f.__name__: f for f in (ore_extractor, biomass_producer, generator, research_center, matter_converter, space_elevator, recovery_station)})
        for name, build in jobs.items():
            if wanted(name):
                sprite("building_" + name, build)
    if "turrets" in args:
        for kind in REF_TOWERS:
            for d in range(32):
                if wanted("%s_%d" % (kind, d)):
                    sprite("turret_%s_%d" % (kind, d), lambda M: turret(M, kind, d), shadow=0)
    if "catalog" in args:
        for kind in REF_TOWERS:
            for level in (1, 2, 3, 4):
                if wanted("%s_n%d" % (kind, level)):
                    sprite("%s_n%d" % (kind, level), lambda M: catalog_tower(M, kind, level))
    if "extractors" in args:
        for kind in EX:
            for level in (1, 2, 3, 4):
                name = "building_%s_n%d" % (kind, level)
                if wanted(name):
                    sprite(name, lambda M: ex_build(kind, level), shadow=0)
    if "auxiliaries" in args:
        for kind in AUX:
            for level in (1, 2, 3, 4):
                name = "building_%s_n%d" % (kind, level)
                if wanted(name):
                    sprite(name, lambda M: ax_build(kind, level), shadow=0)
    if "mg" in args:
        for level in (1, 2, 3, 4):
            for view in ("game", "side"):
                if wanted("mg_n%d_%s" % (level, view)):
                    sprite("mg_n%d_%s" % (level, view), lambda M: mg_tower(level, view), shadow=0)
    if "tw" in args:  # prévia e conferência das demais torres
        for kind in REF_TOWERS:
            for level in (1, 2, 3, 4):
                views = ["front", "side"] + (["base", 0, 8, 16, 24] if level == 4 else [])
                for view in views:
                    name = "tw_%s%d_%s" % (kind, level, view)
                    if wanted(name):
                        sprite(name, lambda M: tw_tower(kind, level, view), shadow=0)
    if "tw_game" in args:  # sprites usados no jogo; pula os que já existem
        for kind, type_id in (("flame", "flamethrower"), ("missile", "missile_launcher"), ("laser", "laser")):
            for level in (1, 2, 3, 4):
                jobs = [("building_%s_n%d" % (type_id, level), "base")]
                jobs += [("turret_%s_n%d_%d" % (type_id, level, d), d) for d in range(32)]
                for name, part in jobs:
                    if wanted(name) and not os.path.exists(os.path.join(OUT, name + ".png")):
                        sprite(name, lambda M: tw_tower(kind, level, part), shadow=0)
    if "mg_game" in args:  # sprites usados no jogo; pula os que já existem (dá para retomar)
        for level in (1, 2, 3, 4):
            jobs = [("building_machine_gun_n%d" % level, "base")]
            jobs += [("turret_machine_gun_n%d_%d" % (level, d), d) for d in range(32)]
            for name, part in jobs:
                if wanted(name) and not os.path.exists(os.path.join(OUT, name + ".png")):
                    sprite(name, lambda M: mg_part(level, part), shadow=0)
    if "props" in args:
        sprite("prop_ore_node", ore_node, (230, 260), 200, 1.15)
        sprite("prop_vent_node", vent, (230, 260), 200, 1.15)
    if "creatures" in args:
        creatures(wanted)
    if "terrain" in args:
        terrain(wanted)
    print("arte pronta")


run(sys.argv[sys.argv.index("--") + 2:])
