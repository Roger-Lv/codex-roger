extends Node3D

var clip: Dictionary
var setups: Dictionary
var camera := Camera3D.new()
var t := 0.0
var total := 0.0
var freeze := false
var secondary := true
var wind := 1.0
var mode := 0
var benchmark := false
var last_tick := 0
var frame_ms: Array = []
var gpu_ms: Array = []
var cpu_ms: Array = []
var counts: Array = []
var diagnostics: Dictionary = {}
var first_yaw: Dictionary = {}
var snap_times: Array = []
var snap_out := ""
var bench_out := ""
var elapsed_ticks := 0.0
var audit_done := false
var study := false
var capture_started := false

func _ready():
    clip = JSON.parse_string(FileAccess.get_file_as_string("res://performance.json"))
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--snaps="): snap_out = arg.trim_prefix("--snaps=")
        if arg.begins_with("--benchmark="): bench_out = arg.trim_prefix("--benchmark="); benchmark=true
        if arg == "--no-secondary": secondary=false
        if arg == "--study": study=true
    if benchmark:
        var pixels=Vector2i(1280,720) if "--720p" in OS.get_cmdline_user_args() else Vector2i(1920,1080)
        get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
        get_window().content_scale_size=pixels
        get_window().size=pixels
    if snap_out: snap_times=[0.50,2.75,4.3,5.82,7.57,8.57,10.21,12.70]
    for who in ["CC","Roger"]: setup_actor(who)
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    env.sky = Sky.new()
    var panorama := PanoramaSkyMaterial.new()
    panorama.panorama = load("res://assets/Alps.hdr")
    env.sky.sky_material = panorama
    env.sky_rotation.y = deg_to_rad(-10)
    env.background_energy_multiplier = .71
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_energy = .57
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.tonemap_mode = Environment.TONE_MAPPER_ACES
    env.tonemap_exposure = 1.0
    world.environment=env
    add_child(world)
    sun(Vector3(-2.2,3.3,3.1),Color(1.0,.86,.74),.85,false)
    sun(Vector3(1.7,2.2,-1.7),Color(.89,.95,1.0),.85,false)
    sun(Vector3(2,.8,3),Color(.79,.88,1),.25,false)
    var path := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size=Vector2(10.,10.)
    path.mesh=plane
    path.position.y=-.006
    var ground := ShaderMaterial.new()
    ground.shader=preload("res://ground.gdshader")
    ground.set_shader_parameter("ground_tex",load("res://assets/Trail.jpg"))
    ground.set_shader_parameter("relief",load("res://assets/TrailNormal.jpg"))
    path.material_override=ground
    add_child(path)
    add_child(camera)
    camera.near=.035
    camera.far=200
    camera.current=true
    place_camera(0)
    RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
    print("ENGINE ",Engine.get_version_info().string," / ",RenderingServer.get_video_adapter_name()," / ",RenderingServer.get_current_rendering_driver_name()," / ",RenderingServer.get_current_rendering_method()," size ",get_viewport().get_visible_rect().size," framebuffer ",get_viewport().get_texture().get_size())
    last_tick=Time.get_ticks_usec()

func sun(pos:Vector3,col:Color,energy:float,shadow:bool):
    var light := DirectionalLight3D.new()
    add_child(light)
    light.position=pos
    light.look_at(Vector3.ZERO)
    light.light_color=col
    light.light_energy=energy
    light.shadow_enabled=shadow
    light.directional_shadow_max_distance=5
    light.shadow_bias=.035
    light.shadow_normal_bias=.65

func setup_actor(who:String):
    var scene:Node3D=load("res://assets/"+who+".glb").instantiate()
    add_child(scene)
    var sk:Skeleton3D=scene.find_children("*","Skeleton3D",true,false)[0]
    var bones={}
    var spring={}
    for i in sk.get_bone_count():
        var bn=String(sk.get_bone_name(i))
        bones[bn]={"i":i,"basis":sk.get_bone_global_rest(i).basis.orthonormalized().get_rotation_quaternion(),"local":sk.get_bone_rest(i).basis.orthonormalized().get_rotation_quaternion()}
        if bn.begins_with("Hair_") or bn.begins_with("Hem_"):
            var salt:=0
            for cp in bn.to_utf32_buffer().size()/4: salt+=bn.unicode_at(cp)
            spring[bn]=[0.,0.,(salt%29)*.14]
    var morphs={}
    for m in scene.find_children("*","MeshInstance3D",true,false):
        for i in m.get_blend_shape_count():
            var key=String(m.mesh.get_blend_shape_name(i))
            if not morphs.has(key):morphs[key]=[]
            morphs[key].append([m,i])
        for j in m.mesh.get_surface_count():
            var mat=m.get_active_material(j)
            if mat is StandardMaterial3D:
                if "skin micro" in mat.resource_name or "lid " in mat.resource_name:
                    var skin := ShaderMaterial.new()
                    skin.shader=preload("res://skin.gdshader")
                    skin.set_shader_parameter("complexion",mat.albedo_texture)
                    if mat.normal_texture:skin.set_shader_parameter("pores",mat.normal_texture)
                    if mat.roughness_texture:skin.set_shader_parameter("surface_data",mat.roughness_texture)
                    m.set_surface_override_material(j,skin)
                if "longitudinal" in mat.resource_name:
                    mat.anisotropy_enabled=true
                    mat.anisotropy=.53
                if m.name.contains("Eyes"):
                    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    setups[who]={"skeleton":sk,"bones":bones,"spring":spring,"morphs":morphs}
    diagnostics[who]={"bone_count":bones.size(),"spring_count":spring.size(),"morphs":morphs.keys(),"skeleton_at":str(sk.global_position),"max_hair_angle":0.,"max_hem_angle":0.}
    first_yaw[who]=0.
    print("ACTOR ",who," ",bones.keys()," MORPHS ",morphs.keys()," head ",sk.to_global(sk.get_bone_global_rest(sk.find_bone("head")).origin))

func delta_quat(a:Vector3):
    # Change Basis from source Z-up to Godot Y-up. Blender Euler XYZ applies Z * Y * X.
    return Quaternion(Vector3.UP,deg_to_rad(a.z))*Quaternion(Vector3.BACK,deg_to_rad(-a.y))*Quaternion(Vector3.RIGHT,deg_to_rad(a.x))

func rotate_bone(skel:Skeleton3D,b:Dictionary,a:Vector3):
    var basis:Quaternion=b.basis
    skel.set_bone_pose_rotation(b.i,(b.local*basis.inverse()*delta_quat(a)*basis).normalized())

func animate_actor(who:String,clock:float,dt:float):
    var d:Dictionary=setups[who]
    var source_time=.5 if study else clock
    var cursor=clampf(source_time*30,0,419.999)
    var n=floori(cursor)
    var mixval=cursor-n
    var a:Dictionary=clip.frames[n][who]
    var b:Dictionary=clip.frames[n+1][who]
    for name_ in a.bones:
        var v:Array=a.bones[name_]
        var w:Array=b.bones[name_]
        var vec=Vector3(v[0],v[1],v[2]).lerp(Vector3(w[0],w[1],w[2]),mixval)
        if d.bones.has(name_):rotate_bone(d.skeleton,d.bones[name_],vec)
    for key in a.face:
        var value=lerpf(a.face[key],b.face[key],mixval)
        for target in d.morphs.get(key,[]):
            target[0].set_blend_shape_value(target[1],value)
    var yaw=lerpf(a.bones.head[2],b.bones.head[2],mixval)
    var velocity=clampf((yaw-first_yaw[who])/maxf(dt,.001),-100.,100.)
    first_yaw[who]=yaw
    for key in d.spring:
        var st:Array=d.spring[key]
        var hair=key.begins_with("Hair_")
        var angle=(sin(clock*2.9+st[2])*.58+sin(clock*1.13+.7)*.4+sin(clock*5.3+st[2])*.20)*wind*(6.3 if hair and who=="CC" else 4.5 if hair else 4.1)-velocity*(.044 if hair else .022)
        var hz=68. if hair else 88.
        var damp=10.5 if hair else 12.
        var steps=maxi(1,ceili(dt*120.))
        var step=dt/steps
        for _j in steps:
            st[1]+=((angle-st[0])*hz-st[1]*damp)*step
            st[0]+=st[1]*step
        var z=st[0] if secondary else 0.
        rotate_bone(d.skeleton,d.bones[key],Vector3(.33*z,z,.18*z))
        var param="max_hair_angle" if hair else "max_hem_angle"
        diagnostics[who][param]=maxf(diagnostics[who][param],abs(z))

func place_camera(clock:float):
    var shot=mode
    if shot>=4:shot=2
    if shot==0:shot=1 if clock<3.80 or clock>=11.3 else 2 if clock<6.75 else 3
    var eye:Vector3
    var aim:Vector3
    if mode==0 and clock<1.68:
        var u=clock/1.68
        aim=Vector3(-.015,.953+.025*u,0)
        eye=Vector3(-.35+.14*u,1.02+.04*u,3.39-.10*u)
        camera.fov=33.8
    elif shot==1:
        var u=clampf(clock/3.80,0.,1.) if clock<11.3 else clampf((clock-11.3)/2.7,0.,1.)
        aim=Vector3(-.015,1.36+.014*u,.02)
        eye=Vector3(-.10+.14*u,1.34+.018*u,1.94-.14*u)
        camera.fov=30.
    elif shot==2:
        var u=clampf((clock-3.8)/2.95,0.,1.)
        aim=Vector3(-.505+.10*u,1.474+.013*u,.06)
        eye=Vector3(-.49+.13*u,1.47,1.04-.24*u)
        camera.fov=31.5
    else:
        var u=clampf((clock-6.75)/4.55,0.,1.)
        aim=Vector3(.376,1.615+.009*u,.045)
        eye=Vector3(.18+.11*u,1.60,.86-.10*u)
        camera.fov=30.5
    if mode==4 or (study and clock<3.):
        aim=Vector3(-.44,1.348,.09)
        eye=Vector3(-.63,1.328,.66)
        camera.fov=33.5
    elif mode==5 or study:
        aim=Vector3(.377,.996,.07)
        eye=Vector3(.67,1.006,.742)
        camera.fov=33.
    camera.position=eye
    camera.look_at(aim)

func _unhandled_key_input(e):
    if e is InputEventKey and e.pressed and not e.echo:
        match e.keycode:
            KEY_SPACE:freeze=not freeze
            KEY_D: secondary=not secondary
            KEY_W: wind=0. if wind>0. else 1.
            KEY_0:mode=0
            KEY_1:mode=1
            KEY_2:mode=2
            KEY_3:mode=3
            KEY_4:mode=4
            KEY_5:mode=5
            KEY_R:t=0.; total=0.

func stats(values:Array):
    if values.is_empty():return {}
    var v=values.duplicate();v.sort()
    return {"median":v[v.size()/2],"p95":v[mini(v.size()-1,ceili(v.size()*.95)-1)],"mean":float(v.reduce(func(a,b):return a+b,0.))/v.size()}

func _process(delta):
    var now=Time.get_ticks_usec()
    var wall=(now-last_tick)*.001
    last_tick=now
    var dt=minf(delta,.1) if not freeze else 0.
    var old_t=t
    t=fmod(t+dt,14.)
    total+=dt
    for who in setups:animate_actor(who,t,dt)
    place_camera(t)
    if snap_out and not snap_times.is_empty() and old_t<snap_times[0] and t>=snap_times[0]:
        var at=snap_times.pop_front()
        capture.call_deferred(at)
    if benchmark:
        elapsed_ticks+=wall*.001
        if not capture_started:
            if elapsed_ticks>=3.:
                capture_started=true
                elapsed_ticks=0.
                t=0.
            return
        if elapsed_ticks<14.:
            frame_ms.append(wall)
            var rid=get_viewport().get_viewport_rid()
            gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
            cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
            counts.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
        if elapsed_ticks>=14. and not audit_done:
            audit_done=true
            var result={"engine":Engine.get_version_info().string,"gpu":RenderingServer.get_video_adapter_name(),"backend":RenderingServer.get_current_rendering_driver_name(),"renderer":RenderingServer.get_current_rendering_method(),"viewport":str(get_viewport().get_visible_rect().size),"screen_texture":str(get_viewport().get_texture().get_size()),"samples":frame_ms.size(),"warmup_s":3,"window_s":14,"frame_ms":stats(frame_ms),"gpu_ms":stats(gpu_ms),"cpu_render_ms":stats(cpu_ms),"draw_calls":stats(counts),"fps":1000./stats(frame_ms).mean,"dynamics":secondary,"actors":diagnostics}
            FileAccess.open(bench_out,FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
            print("BENCH ",result)
            get_tree().quit()

func capture(at):
    await RenderingServer.frame_post_draw
    var output=snap_out+"/frame_%05d.png"%roundi(at*100)
    get_viewport().get_texture().get_image().save_png(output)
    if snap_times.is_empty():get_tree().quit()
