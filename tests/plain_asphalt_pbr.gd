extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
func _initialize()->void: run.call_deferred()
func run()->void:
	var diffuse:=load("res://assets/environment/plain_asphalt_diffuse_2k.jpg") as Texture2D
	var pbr:=load("res://assets/environment/plain_asphalt_pbr_2k.png") as Texture2D
	check(diffuse!=null and pbr!=null,"both packed source textures import")
	if diffuse==null or pbr==null:
		quit(1)
		return
	var d:=diffuse.get_image()
	var p:=pbr.get_image()
	check(d.get_size()==Vector2i(2048,2048) and p.get_size()==Vector2i(2048,2048),"actual 2K diffuse and data")
	check(d.has_mipmaps() and p.has_mipmaps(),"mipmaps survive native import")
	var raw:=Image.load_from_file(ProjectSettings.globalize_path("res://assets/environment/plain_asphalt_pbr_2k.png"))
	var alpha_max_error:=0.0
	var n:=0
	var sum:=Vector4.ZERO
	var sum_sq:=Vector4.ZERO
	var d_avg:=Vector3.ZERO
	var contrast:=0.0
	for y in range(17,2048,31):
		for x in range(11,2048,29):
			var col:=p.get_pixel(x,y)
			var tex:=d.get_pixel(x,y)
			alpha_max_error=maxf(alpha_max_error,absf(raw.get_pixel(x,y).a-col.a))
			var v:=Vector4(col.r,col.g,col.b,col.a)
			sum+=v
			sum_sq+=v*v
			var rgb:=Vector3(tex.r,tex.g,tex.b)
			d_avg+=rgb
			contrast+=pow(rgb.dot(Vector3(0.2126,0.7152,0.0722)),2)
			n+=1
	var avg:=sum/float(n)
	var std:=sum_sq/float(n)-avg*avg
	std=Vector4(sqrt(std.x),sqrt(std.y),sqrt(std.z),sqrt(std.w))
	d_avg/=float(n)
	var d_std:=sqrt(maxf(0.0,contrast/float(n)-pow(d_avg.dot(Vector3(0.2126,0.7152,0.0722)),2)))
	print("Source sample ",n," diffuse mean=",d_avg," luma_std=",d_std," pbr mean=",avg," channel_std=",std)
	check(d_avg.x>0.24 and d_avg.x<0.30 and absf(d_avg.z-d_avg.x)<0.02 and d_std>0.03,"charcoal near-neutral source with actual grain contrast")
	check(absf(avg.x-0.5)<0.01 and absf(avg.y-0.5)<0.01 and std.x>0.035 and std.y>0.035,"both normal axes preserve aggregate variation")
	check(avg.z>0.63 and avg.z<0.69 and std.z>0.025,"sampled real roughness, not constant")
	print("Packed height source-to-import max alpha difference ",alpha_max_error)
	check(avg.w>0.25 and avg.w<0.36 and std.w>0.03 and alpha_max_error<=0.004,"height alpha preserved against exact source pixels")
	var shader:=load("res://art/plain_asphalt.gdshader") as Shader
	check(shader!=null and shader.code.contains("asphalt_pbr") and shader.code.contains("filter_linear_mipmap_anisotropic"),"PBR shader resource and anisotropic minification")
	check(not shader.code.contains("stripe(") and not shader.code.contains("vec3(0.12,0.115,0.105)"),"no marking code or beige distant fade")
	print("Plain asphalt PBR: ",checks-failures,"/",checks," checks (native CPU/import only; no rendered GPU verification)")
	quit(1 if failures>0 else 0)
