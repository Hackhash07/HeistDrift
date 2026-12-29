"""Offline conversion of the two inspected files with Blender 4.5 LTS."""
from pathlib import Path
import bpy, sys
from mathutils import Vector, Matrix

assert not bpy.context.preferences.filepaths.use_scripts_auto_execute
root = Path(__file__).resolve().parents[1]
kind = sys.argv[-1]
assert kind in ('player','police')
player = kind == 'player'
src = next((root/'.checks/raw'/kind).glob('*.blend'))
bpy.ops.wm.open_mainfile(filepath=str(src),load_ui=False,use_scripts=False)
scene=bpy.context.scene
source=[o for o in scene.objects if o.type=='MESH' and o.name not in ('Circle.005' if player else 'Studio-Floor-Bckgrnd',)]
for obj in source:
    for mod in obj.modifiers:
        if mod.type=='SUBSURF':
            mod.levels = 1 if player and not obj.name.startswith('rim') else 0
    if player and obj.name.startswith('tire'):
        obj.modifiers.new('Tread budget','DECIMATE').ratio=0.42
bpy.context.view_layer.update()
dg=bpy.context.evaluated_depsgraph_get()
pieces=[]
for obj in source:
    ob=obj.evaluated_get(dg)
    mesh=bpy.data.meshes.new_from_object(ob)
    if not mesh.polygons:continue
    mesh.transform(ob.matrix_world)
    pieces.append((obj.name,mesh))
def bounds(meshes):
    low=Vector((1e6,)*3)
    high=-low
    for m in meshes:
        for v in m.vertices:
            for i in range(3):
                low[i]=min(low[i],v.co[i])
                high[i]=max(high[i],v.co[i])
    return low,high
lo,hi=bounds(m for _,m in pieces)
print('extents',lo,hi,'dimensions',hi-lo)
scale=4.8/(hi.x-lo.x)
center=(lo+hi)/2
center.z=lo.z
transform=Matrix.Diagonal(Vector((-scale,-scale,scale,1.0))) @ Matrix.Translation(-center)
wheels={}
for name,mesh in pieces:
    mesh.transform(transform)
    if player and name.startswith('tire'):
        a,b=bounds([mesh])
        wheels[name[4:]]=(a+b)/2
print('scale',scale,'dimensions',(hi-lo)*scale,'wheels',wheels)
print('tris',sum(len(m.loop_triangles) for _,m in pieces))
# Rebuild only geometry and material names in an empty scene. No source
# actions, images, cameras, custom properties, drivers or scripts exported.
clean=bpy.data.scenes.new("Vehicle")
bpy.context.window.scene=clean
mats={}
for name,mesh in pieces:
    slots=[m.name if m else 'dark' for m in mesh.materials]
    for i,slot in enumerate(slots):
        if slot not in mats:
            mats[slot]=bpy.data.materials.new("HD_"+slot.replace(" ","_"))
        mesh.materials[i]=mats[slot]
    obj=bpy.data.objects.new("HD_"+name.replace('.','_'),mesh)
    if player and name.startswith(('tire','rim')):
        pivot=wheels[name[4:] if name.startswith('tire') else name[3:]]
        mesh.transform(Matrix.Translation(-pivot))
        obj.location=pivot
    clean.collection.objects.link(obj)
bpy.context.view_layer.update()
path=root/('assets/coupe.glb' if player else '.checks/police-evaluation.glb')
bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_active_scene=True,
    export_animations=False,export_skins=False,export_morph=False,export_cameras=False,
    export_lights=False,export_extras=False,export_texcoords=False,export_yup=True)
print('Output',path,path.stat().st_size)
