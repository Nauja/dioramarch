"""Opens the FBX files that scene.mjs saved, checks the meshes, and renders each one from the page's camera.

    blender -b --python-exit-code 1 -P .agents/skills/diorama-scene/scripts/blender_check.py -- DIR [name,name]

DIR holds views.json. Writes DIR/<name>-compare.png: the page on the left, Blender on the right.
"""
import bpy, json, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index('--') + 1:]
folder = os.path.abspath(args[0]); wanted = args[1].split(',') if len(args) > 1 else None
views = [v for v in json.load(open(os.path.join(folder, 'views.json'))) if v.get('fbx') and (not wanted or v['name'] in wanted)]
failed = 0; LIMIT = 15
def report(ok, text):
    global failed; failed += not ok; print(('ok   ' if ok else 'FAIL ') + text, flush=True)
def blender(p): return Vector((p[0], -p[2], p[1]))                       # the page has Y up, Blender has Z up

def mesh_check(name, o):
    me = o.data; n = len(me.vertices); co = np.empty(n*3, np.float32); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
    names = [m.name for m in me.materials]; at = np.empty(len(me.polygons), np.int32); me.polygons.foreach_get('material_index', at)
    report(np.isfinite(co).all() and not me.validate(), f'{name}/{o.name}: {len(me.polygons):,} faces, valid')
    count = np.bincount(at, minlength=len(names)); lost = sum(c for m, c in zip(names, count) if m.startswith('Other'))
    report(lost <= .001*len(at), f'{name}/{o.name}: materials {", ".join(f"{m} {c}" for m, c in zip(names, count))}')
    pictures = [any(k.type == 'TEX_IMAGE' and k.image and k.image.size[0] for k in m.node_tree.nodes) for m in me.materials]
    report(all(pictures) and len(me.uv_layers) == 1 and len(me.color_attributes) == 1, f'{name}/{o.name}: palette picture, UVs and vertex colours are there')

def compare(v, meshes):
    # Send the page's own rays through the mesh. Holes, missing parts and filled gaps all show as rays that
    # stop somewhere else. Pixels on an outline are skipped: there, half a pixel decides what a ray hits.
    w, h = v['hitSize']; hits = np.fromfile(os.path.join(folder, v['hits']), np.float32).reshape(h, w, 2); dist, kind = hits[..., 0], hits[..., 1].astype(int)
    calm = np.zeros((h, w), bool); inner = dist[1:-1, 1:-1]; calm[1:-1, 1:-1] = inner > 0
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            near = dist[1 + dy:h - 1 + dy, 1 + dx:w - 1 + dx]; calm[1:-1, 1:-1] &= (np.abs(near - inner) < .02*inner) & (kind[1 + dy:h - 1 + dy, 1 + dx:w - 1 + dx] == kind[1:-1, 1:-1])
    points, faces = [], []; base = 0
    for o in meshes:
        me = o.data; a = np.empty(len(me.vertices)*3, np.float32); me.vertices.foreach_get('co', a); points.append(a.reshape(-1, 3) @ np.array(o.matrix_world.to_3x3()).T)
        a = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', a); faces.append(a.reshape(-1, 4) + base); base += len(me.vertices)
    tree = BVHTree.FromPolygons(np.concatenate(points).tolist(), np.concatenate(faces).tolist())
    eye, f = blender(v['eye']), (blender(v['target']) - blender(v['eye'])).normalized(); right = f.cross(Vector((0, 0, 1))).normalized(); up = right.cross(f); k = v['tan']; ys, xs = np.nonzero(calm); seen, off, fat = {}, {}, 0
    for y, x in zip(ys.tolist(), xs.tolist()):
        d = (f + right*(k*(2*x + 1 - w)/h) + up*(k*(2*y + 1 - h)/h)).normalized(); r = tree.ray_cast(eye, d); m = int(kind[y, x]); seen[m] = seen.get(m, 0) + 1
        # Within two cells is a match, or more where the ray only grazes.
        if r[3] is None or abs(r[3] - dist[y, x]) > 2*v['cell']/max(.1, abs(d.dot(r[1]))): off[m] = off.get(m, 0) + 1; fat += r[3] is not None and r[3] < dist[y, x]
    names = {int(a): b for a, b in v['materials'].items()}; total = 100*sum(off.values())/max(1, len(ys))
    by = sorted(((100*off.get(m, 0)/c, names.get(m, str(m)), c) for m, c in seen.items() if c >= 60), reverse=True)
    report(total < 1 and (not by or by[0][0] < LIMIT), f"{v['name']}: {total:.2f}% of {len(ys):,} rays stop elsewhere than on the page (limit 1), {fat} too early (parts too fat) and {sum(off.values()) - fat} too late (parts missing); worst: " + ', '.join(f'{n} {p:.1f}% of {c}' for p, n, c in by[:4]) + f' (limit {LIMIT})')

for v in views:
    name = v['name']; bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
    bpy.ops.import_scene.fbx(filepath=os.path.join(folder, v['fbx']))
    meshes = [o for o in sc.objects if o.type == 'MESH']
    report(bool(meshes) and all(tuple(round(s, 3) for s in o.scale) == (1, 1, 1) for o in meshes), f'{name}: objects {", ".join(o.name for o in meshes)}, scale 1')
    for o in meshes: mesh_check(name, o)
    if v.get('hits'): compare(v, meshes)
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 20; sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = v['width'], v['height']; sc.view_settings.view_transform = 'Standard'
    w = sc.world = bpy.data.worlds.new('sky'); w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.45, .55, .70, 1); w.node_tree.nodes['Background'].inputs[1].default_value = .7
    eye, target = blender(v['eye']), blender(v['target']); look = target - eye
    def light(kind, energy, place, colour=(1, 1, 1)):
        l = bpy.data.lights.new(kind, kind); l.energy = energy; l.color = colour; o = bpy.data.objects.new(kind, l); o.location = place; sc.collection.objects.link(o); return o
    if v['inside']:                                                      # no daylight gets in: carry a lamp, and leave one ahead
        light('POINT', 45, eye + Vector((0, 0, .25)), (1, .86, .7)); light('POINT', 45, target + Vector((0, 0, .7)), (1, .8, .6))
    else: light('SUN', 3, (0, 0, 9)).rotation_euler = (.8, .1, .9)
    c = bpy.data.cameras.new('view'); cam = bpy.data.objects.new('view', c); sc.collection.objects.link(cam); sc.camera = cam
    cam.location = eye; cam.rotation_euler = look.to_track_quat('-Z', 'Y').to_euler(); c.clip_start = .01
    c.sensor_fit = 'VERTICAL'; c.sensor_height = 24; c.lens = 12/v['tan']
    shot = os.path.join(folder, name + '-blender.png'); sc.render.filepath = shot; bpy.ops.render.render(write_still=True)
    if v.get('png'):
        def load(f):
            i = bpy.data.images.load(f); a = np.empty(len(i.pixels), np.float32); i.pixels.foreach_get(a); return a.reshape(i.size[1], i.size[0], -1)[:, :, :3]
        both = np.concatenate([load(os.path.join(folder, v['png'])), load(shot)], 1); h, wide = both.shape[:2]; rgba = np.ones((h, wide, 4), np.float32); rgba[:, :, :3] = both
        i = bpy.data.images.new('both', wide, h); i.pixels.foreach_set(rgba.ravel()); i.file_format = 'PNG'; i.filepath_raw = os.path.join(folder, name + '-compare.png'); i.save(); os.remove(shot)
        print('see  ' + i.filepath_raw)
if not views: report(False, 'no exported moments in ' + folder)
sys.exit(1 if failed else 0)
