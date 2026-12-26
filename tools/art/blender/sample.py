"""Amostra da arte feita no Blender (Cycles): torre, gerador e um pedaço de terreno.
Mesmo enquadramento dos sprites do jogo. Rodar:
  blender -b --factory-startup --python tools/art/blender/sample.py -- <pasta de saída>"""
import math, os, random, sys
import bpy, bmesh
from mathutils import Vector, noise

OUT = sys.argv[sys.argv.index("--") + 1]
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
    for kind in ("OPTIX", "CUDA", "HIP", "ONEAPI"):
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
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = 0.35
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


def materials():
    return dict(
        hull=mat("hull", (0.62, 0.66, 0.70), 0.75, 0.42, "Metal032", 0.8),
        dark=mat("dark", (0.13, 0.14, 0.16), 0.7, 0.45, "Metal032", 1.2),
        plate=mat("plate", (0.55, 0.57, 0.60), 0.8, 0.4, "DiamondPlate009", 0.9),
        stone=mat("stone", (0.50, 0.49, 0.46), 0.0, 0.9, "Rock058", 0.6),
        yellow=mat("yellow", (1.0, 0.56, 0.04), 0.35, 0.35, "Metal032", 1.0),
        copper=mat("copper", (0.85, 0.42, 0.18), 1.0, 0.28),
        warm=mat("warm", (1.0, 0.48, 0.08), glow=7.0),
        red=mat("red", (1.0, 0.09, 0.05), glow=6.0),
        core=mat("core", (1.0, 0.58, 0.08), glow=3.2),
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


def tower_base(M):
    platform(M, M["red"])
    cyl(1.02, 0.80, 0.52, (0, 0, 0.70), M["hull"], 8, 0.06, (0, 0, math.pi / 8))
    cyl(0.86, 0.86, 0.10, (0, 0, 1.00), M["dark"])
    for i in range(8):
        a = i * math.pi / 4
        box((0.10, 0.36, 0.30), (math.cos(a) * 0.93, math.sin(a) * 0.93, 0.68), M["yellow"] if i % 2 == 0 else M["dark"], 0.03, (0, 0, a))
        ball(0.05, (math.cos(a + 0.4) * 0.74, math.sin(a + 0.4) * 0.74, 1.07), M["dark"])


def turret(M, direction):
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    pivot.rotation_euler = (0, 0, -direction * math.tau / 16)
    pivot.scale = (1.18, 1.18, 1.18)
    pivot.location.z = -0.2  # compensa a escala: o eixo continua apoiado na base
    p = pivot
    cyl(0.52, 0.52, 0.14, (0, 0, 1.12), M["dark"], parent=p)
    box((1.05, 0.66, 0.52), (-0.08, 0, 1.45), M["yellow"], 0.14, parent=p, top=0.78)
    box((0.62, 0.40, 0.16), (-0.22, 0, 1.78), M["dark"], 0.05, parent=p)
    for side in (-1, 1):
        box((0.74, 0.22, 0.42), (-0.05, side * 0.48, 1.40), M["hull"], 0.08, parent=p, top=0.85)
        cyl(0.17, 0.17, 0.44, (-0.38, side * 0.48, 1.40), M["dark"], rot=(0, math.pi / 2, 0), parent=p)
        cyl(0.125, 0.125, 0.95, (0.90, side * 0.21, 1.46), M["dark"], rot=(0, math.pi / 2, 0), parent=p)
        for x in (0.62, 0.82):
            cyl(0.165, 0.165, 0.07, (x, side * 0.21, 1.46), M["hull"], rot=(0, math.pi / 2, 0), parent=p)
        cyl(0.17, 0.17, 0.22, (1.40, side * 0.21, 1.46), M["yellow"], rot=(0, math.pi / 2, 0), parent=p)
        cyl(0.075, 0.075, 0.02, (1.52, side * 0.21, 1.46), M["warm"], rot=(0, math.pi / 2, 0), parent=p, bevel=0)
    ball(0.11, (0.47, 0, 1.63), M["red"], parent=p)
    pipe([(-0.6, 0.2, 1.3), (-0.85, 0.3, 1.45), (-0.55, 0.24, 1.72)], 0.045, M["copper"], p)


def generator(M):
    platform(M, M["warm"])
    box((1.56, 1.56, 0.56), (0, 0, 0.73), M["hull"], 0.14, top=0.86)
    for turn in range(4):
        a = turn * math.pi / 2
        for x in (-0.36, 0.0, 0.36):
            box((0.22, 0.05, 0.22), (x * math.cos(a) + 0.745 * math.sin(a), x * math.sin(a) - 0.745 * math.cos(a), 0.70), M["warm"], 0.012, (0, 0, a))
    cyl(0.74, 0.62, 0.18, (0, 0, 1.08), M["dark"], 8)
    cyl(0.40, 0.40, 0.62, (0, 0, 1.46), M["dark"])
    for i in range(5):
        cyl(0.50, 0.50, 0.055, (0, 0, 1.24 + i * 0.12), M["copper"], bevel=0.012)
    ball(0.42, (0, 0, 2.08), M["core"])
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 4
        c, s = math.cos(a), math.sin(a)
        pipe([(c * 0.62, s * 0.62, 1.10), (c * 0.66, s * 0.66, 1.90), (c * 0.30, s * 0.30, 2.50), (0, 0, 2.60)], 0.06, M["hull"])
    cyl(0.20, 0.12, 0.16, (0, 0, 2.62), M["dark"])
    for x, y in ((0.86, 0.30), (0.30, -0.86)):
        cyl(0.20, 0.20, 0.55, (x, y, 0.72), M["yellow"])
        ball(0.20, (x, y, 1.00), M["yellow"], scale=(1, 1, 0.5))
        pipe([(x, y, 1.10), (x * 0.8, y * 0.8, 1.30), (x * 0.45, y * 0.45, 1.22)], 0.05, M["copper"])


def catcher():
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=48, radius=1.85)
    obj(bm, mat("catch")).is_shadow_catcher = True


# --- Terreno -----------------------------------------------------------------
SIZE = 9.0  # metade do lado do pedaço, em blocos


def height(x, y):
    n = noise.noise
    return 0.16 * n((x * 0.22, y * 0.22, 0.0)) + 0.06 * n((x * 0.9, y * 0.9, 3.0)) + 0.015 * n((x * 4, y * 4, 7.0))


def ground_material():
    m = bpy.data.materials.new("ground")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.95
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (0.22,) * 3
    nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])

    def photo(name, tint):
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(os.path.join(TEX, name, "color.jpg"), check_existing=True)
        nt.links.new(mapping.outputs["Vector"], node.inputs["Vector"])
        mul = nt.nodes.new("ShaderNodeMixRGB")
        mul.blend_type = "MULTIPLY"
        mul.inputs["Fac"].default_value = 1.0
        mul.inputs["Color2"].default_value = (*tint, 1)
        nt.links.new(node.outputs["Color"], mul.inputs["Color1"])
        return mul.outputs["Color"]

    def mask(scale, low, high):
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = scale
        tex.inputs["Detail"].default_value = 8
        nt.links.new(coord.outputs["Object"], tex.inputs["Vector"])
        ramp = nt.nodes.new("ShaderNodeMapRange")
        ramp.inputs["From Min"].default_value = low
        ramp.inputs["From Max"].default_value = high
        nt.links.new(tex.outputs["Fac"], ramp.inputs["Value"])
        return ramp.outputs["Result"]

    def mix(a, b, factor):
        node = nt.nodes.new("ShaderNodeMixRGB")
        nt.links.new(a, node.inputs["Color1"])
        nt.links.new(b, node.inputs["Color2"])
        nt.links.new(factor, node.inputs["Fac"])
        return node.outputs["Color"]

    color = mix(photo("Ground037", (0.42, 0.45, 0.40)), photo("Moss002", (0.34, 0.48, 0.42)), mask(0.35, 0.46, 0.58))
    color = mix(color, photo("Ground103", (0.50, 0.40, 0.32)), mask(0.22, 0.60, 0.68))
    nt.links.new(color, bsdf.inputs["Base Color"])
    normal = nt.nodes.new("ShaderNodeTexImage")
    normal.image = bpy.data.images.load(os.path.join(TEX, "Ground037", "normalgl.jpg"), check_existing=True)
    normal.image.colorspace_settings.name = "Non-Color"
    nt.links.new(mapping.outputs["Vector"], normal.inputs["Vector"])
    bump = nt.nodes.new("ShaderNodeNormalMap")
    bump.inputs["Strength"].default_value = 1.4
    nt.links.new(normal.outputs["Color"], bump.inputs["Color"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    # borda irregular que se desfaz sobre o terreno atual
    length = nt.nodes.new("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    nt.links.new(coord.outputs["Object"], length.inputs[0])
    wobble = nt.nodes.new("ShaderNodeMath")
    wobble.operation = "MULTIPLY_ADD"
    wobble.inputs[1].default_value = 6.0
    nt.links.new(mask(0.5, 0.0, 1.0), wobble.inputs[0])
    nt.links.new(length.outputs["Value"], wobble.inputs[2])
    fade = nt.nodes.new("ShaderNodeMapRange")
    fade.inputs["From Min"].default_value = SIZE + 0.5
    fade.inputs["From Max"].default_value = SIZE + 3.0
    fade.inputs["To Min"].default_value = 1.0
    fade.inputs["To Max"].default_value = 0.0
    nt.links.new(wobble.outputs["Value"], fade.inputs["Value"])
    nt.links.new(fade.outputs["Result"], bsdf.inputs["Alpha"])
    return m


def terrain():
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=300, y_segments=300, size=SIZE)
    for v in bm.verts:
        v.co.z = height(v.co.x, v.co.y)
    obj(bm, ground_material(), smooth=True)

    def spot():
        while True:
            x, y = random.uniform(-SIZE, SIZE), random.uniform(-SIZE, SIZE)
            if math.hypot(x, y) < SIZE - 1.2:
                return x, y

    # pedras: esferas deformadas por ruído (sólidas, meio enterradas)
    rocks = []
    stone = mat("rock", (0.55, 0.52, 0.47), 0.0, 0.9, "Rock058", 1.4)
    for seed in range(5):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
        for v in bm.verts:
            v.co *= 1.0 + 0.45 * noise.noise(v.co * 1.3 + Vector((seed * 7.0, 0, 0))) + 0.15 * noise.noise(v.co * 4.0)
            v.co.z *= 0.6
        mesh = bpy.data.meshes.new("rock")
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(stone)
        rocks.append(mesh)

    # tufos de capim
    tufts = []
    for tone in ((0.07, 0.16, 0.05), (0.12, 0.22, 0.05), (0.05, 0.13, 0.09)):
        bm = bmesh.new()
        for i in range(26):
            a, lean = random.uniform(0, math.tau), random.uniform(0.3, 1.0)
            h, w = random.uniform(0.16, 0.34), 0.016
            d = Vector((math.cos(a), math.sin(a), 0))
            side = Vector((-d.y, d.x, 0)) * w
            base = d * random.uniform(0, 0.07)
            mid = base + d * h * lean * 0.35 + Vector((0, 0, h * 0.7))
            tip = base + d * h * lean + Vector((0, 0, h * (1.0 - lean * 0.35)))
            v = [bm.verts.new(p) for p in (base - side, base + side, mid + side * 0.7, mid - side * 0.7, tip)]
            bm.faces.new(v[:4])
            bm.faces.new((v[3], v[2], v[4]))
        mesh = bpy.data.meshes.new("tuft")
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(mat("blade", tone, 0.0, 0.7))
        tufts.append(mesh)

    def scatter(meshes, count, low, high, lift, tilt):
        for _ in range(count):
            x, y = spot()
            s = low + (high - low) * random.random() ** 3
            o = bpy.data.objects.new("i", random.choice(meshes))
            bpy.context.scene.collection.objects.link(o)
            o.location = (x, y, height(x, y) + s * lift)
            o.rotation_euler = (random.uniform(-tilt, tilt), random.uniform(-tilt, tilt), random.uniform(0, math.tau))
            o.scale = (s, s, s)

    scatter(rocks, 500, 0.03, 0.14, 0.15, 0.4)
    scatter(rocks, 14, 0.22, 0.55, 0.12, 0.2)
    for _ in range(190):  # capim em moitas
        cx, cy = spot()
        for _ in range(random.randint(2, 9)):
            x, y = cx + random.gauss(0, 0.35), cy + random.gauss(0, 0.35)
            o = bpy.data.objects.new("g", random.choice(tufts))
            bpy.context.scene.collection.objects.link(o)
            o.location = (x, y, height(x, y))
            o.rotation_euler.z = random.uniform(0, math.tau)
            o.scale = (random.uniform(0.45, 1.0),) * 3


# --- Lote --------------------------------------------------------------------
def shot(name):
    bpy.context.scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


def sprite(name, build, shadow=True):
    scene = reset()
    camera(scene, 340, 420, 320)
    build(materials())
    if shadow:
        catcher()
    shot(name)


def patch():
    scene = reset()
    w = int(SIZE * 2 * 1.4142 * PPU) + 64
    camera(scene, w, w // 2 + 160, (w // 2 + 160) // 2)
    scene.cycles.samples = 32
    terrain()
    shot("patch")


os.makedirs(OUT, exist_ok=True)
args = sys.argv[sys.argv.index("--") + 2:]
if not args or "buildings" in args:
    sprite("building_machine_gun", tower_base)
    sprite("building_generator", generator)
if not args or "turret" in args:
    for d in range(16):
        sprite("turret_machine_gun_%d" % d, lambda M: turret(M, d), False)
if "preview" in args:
    sprite("turret_machine_gun_2", lambda M: turret(M, 2), False)
if not args or "patch" in args:
    patch()
print("amostra pronta")
