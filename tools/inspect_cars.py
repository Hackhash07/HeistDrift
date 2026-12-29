"""Run only with Blender --background --factory-startup --disable-autoexec --offline-mode."""
import bpy, sys
from mathutils import Vector
from pathlib import Path

assert not bpy.context.preferences.filepaths.use_scripts_auto_execute
src=Path(sys.argv[-1]).resolve()
bpy.ops.wm.open_mainfile(filepath=str(src),load_ui=False,use_scripts=False)
print("file",src.name,"unit",bpy.context.scene.unit_settings.scale_length,"texts",len(bpy.data.texts),"linked libraries",len(bpy.data.libraries))
print("images",[(i.name,bool(i.packed_file)) for i in bpy.data.images])
print("materials",[m.name for m in bpy.data.materials])
objs = [o for o in bpy.context.scene.objects if o.type=="MESH"]
print("objects",len(objs))
bounds=lambda v:','.join('%.3f'%x for x in v)
total=0
for o in objs:
    n=len(o.data.loop_triangles)
    total+=n
    print(o.name,n,bounds(o.matrix_world @ (sum((Vector(c) for c in o.bound_box),Vector())/8)),bounds(o.dimensions),[m.type for m in o.modifiers],','.join(m.name for m in o.material_slots))
print('triangles base',total)
