extends Node3D

var data:Dictionary
var profiles:Dictionary
var actors={}
var metrics={}
var cam:=Camera3D.new()
var optics:=CameraAttributesPractical.new()
var soil:=ShaderMaterial.new()
var clock:=0.
var frame_number:=0
var contacts:=true
var highlight:=false
var paused:=false
var mode:=0
var inspect_face:=false
var selected_actor:="CC"
var selected_au:=0
var amount:=.85
var capture_dir:=""
var audit_path:=""
var snapshots:Array=[]
var bake_path:=""
var baked:Array=[]
var face_dir:=""
var face_jobs:Array=[]
var audit_face_name:=""
var face_pending:=false
var proof:=false
var fixed_capture:=false
var benchmark_path:=""
var timings:Array=[]
var gpu_times:Array=[]
var tri_counts:Array=[]
var draw_counts:Array=[]
var wide_lod:=true
var start_ticks:=0
var last_ticks:=0
var warm:=false
var label:=Label.new()
var sequence_len:=14.
var contact_shader=preload("res://contact.gdshader")
var skin_shader=preload("res://skin.gdshader")

func v(a):return Vector3(a[0],a[1],a[2])
func quat(a):return Quaternion(a[0],a[1],a[2],a[3]).normalized()
func shot_ease(t):return smoothstep(0.,1.,t)

func _ready():
    data=JSON.parse_string(FileAccess.get_file_as_string("res://run.json"))
    profiles=JSON.parse_string(FileAccess.get_file_as_string("res://contact.json"))
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--shots="):capture_dir=arg.trim_prefix("--shots=")
        if arg.begins_with("--audit="):audit_path=arg.trim_prefix("--audit=")
        if arg.begins_with("--bake="):bake_path=arg.trim_prefix("--bake=")
        if arg.begins_with("--bench="):benchmark_path=arg.trim_prefix("--bench=")
        if arg.begins_with("--faces="):face_dir=arg.trim_prefix("--faces=")
        if arg=="--capture":fixed_capture=true
        if arg=="--proof":proof=true
        if arg=="--free":contacts=false
        if arg=="--highlight":highlight=true
    snapshots=[.2,1.28,2.9,4.29,4.77,5.40,5.88,6.86,7.75,8.73,9.15,10.61,11.49,12.45,13.65]
    build_actor("CC");build_actor("Roger");landscape()
    add_child(cam);cam.attributes=optics;cam.near=.038;cam.far=120.;cam.current=true
    var ui:=CanvasLayer.new();add_child(ui);ui.add_child(label);label.position=Vector2(26,26);label.add_theme_font_size_override("font_size",24);label.add_theme_constant_override("outline_size",5);label.visible=false
    wide_lod=not ("--baseline-lod" in OS.get_cmdline_user_args())
    if benchmark_path:
        DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
        RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
    print("DEVICE ",RenderingServer.get_video_adapter_name()," ",RenderingServer.get_current_rendering_driver_name()," ",get_viewport().get_texture().get_size())
    if face_dir:
        for who in ["CC","Roger"]:
            var names=actors[who].morph.keys();names.sort();face_jobs.append([who,"Neutral"])
            for key in names:face_jobs.append([who,key])
            for event in ["AU45","AU46_L","AU46_R","Neutral2"]:face_jobs.append([who,event])
    last_ticks=Time.get_ticks_usec();start_ticks=last_ticks

func build_actor(who):
    var model=load("res://assets/"+who+".glb").instantiate();add_child(model)
    var sk:Skeleton3D=model.find_children("*","Skeleton3D",true,false)[0]
    var a={"node":model,"sk":sk,"bones":{},"morph":{},"spring":{},"skin":[],"caps":{},"materials":{"Hair":[],"Cloth":[]},"prev_v":Vector3.ZERO,"prev_p":Vector3.ZERO,"yaw":0.,"initialized":false,"rest_cache":{}}
    for i in sk.get_bone_count():
        var name_=String(sk.get_bone_name(i));var g=sk.get_bone_global_rest(i)
        var prev=sk.get_bone_parent(i)
        a.bones[name_]={"i":i,"rest":g,"inv":g.affine_inverse(),"q":g.basis.get_rotation_quaternion(),"local":sk.get_bone_rest(i),"parent":prev}
        if name_.begins_with("Hair_") or name_.begins_with("Hem_"):
            a.spring[name_]={"q":Vector3.ZERO,"dq":Vector3.ZERO,"salt":float(i%9)*.66}
    for mesh in model.find_children("*","MeshInstance3D",true,false):
        # Large per-character bounds keep accelerated hair and limbs inside culling.
        mesh.extra_cull_margin=.45
        for idx in mesh.get_blend_shape_count():
            var n=String(mesh.mesh.get_blend_shape_name(idx))
            if not a.morph.has(n):a.morph[n]=[]
            a.morph[n].append([mesh,idx])
        var tag="Hair" if String(mesh.name).ends_with("_Hair") else "Cloth" if String(mesh.name).ends_with("_Cloth") else ""
        for j in mesh.mesh.get_surface_count():
            var m=mesh.get_active_material(j)
            if not m is StandardMaterial3D:continue
            if tag:
                var dm:=ShaderMaterial.new();dm.shader=contact_shader
                dm.set_shader_parameter("tint",m.albedo_color);dm.set_shader_parameter("rough",m.roughness)
                dm.set_shader_parameter("vertex_pigment",m.vertex_color_use_as_albedo);dm.set_shader_parameter("fibrous",tag=="Hair")
                if m.albedo_texture:dm.set_shader_parameter("pigment",m.albedo_texture)
                if m.normal_texture:dm.set_shader_parameter("relief",m.normal_texture)
                if m.roughness_texture:dm.set_shader_parameter("surface_map",m.roughness_texture)
                dm.set_shader_parameter("normal_depth",m.normal_scale*.68)
                mesh.set_surface_override_material(j,dm);a.materials[tag].append(dm)
            elif "skin micro" in m.resource_name or "lid " in m.resource_name:
                var skin:=ShaderMaterial.new();skin.shader=skin_shader;skin.set_shader_parameter("complexion",m.albedo_texture)
                if m.normal_texture:skin.set_shader_parameter("pores",m.normal_texture)
                if m.roughness_texture:skin.set_shader_parameter("surface_data",m.roughness_texture)
                if "skin micro" in m.resource_name:
                    skin.set_shader_parameter("face_map",true);skin.set_shader_parameter("female",who=="CC");a.skin.append(skin)
                mesh.set_surface_override_material(j,skin)
            elif "waterline" in m.resource_name:
                m.cull_mode=BaseMaterial3D.CULL_DISABLED;m.disable_receive_shadows=true
                m.roughness=.24;m.metallic_specular=.41;m.clearcoat_enabled=true;m.clearcoat=.78;m.clearcoat_roughness=.12
            elif String(mesh.name).contains("Eyes"):
                m.cull_mode=BaseMaterial3D.CULL_DISABLED;m.metallic_specular=.12;m.roughness=.66;m.disable_receive_shadows=true
            elif "enamel" in m.resource_name or "oral interior" in m.resource_name or "tongue" in m.resource_name:
                m.roughness=.86;m.metallic_specular=.04;m.disable_receive_shadows=true
                if "enamel" in m.resource_name:m.albedo_color=Color(.52,.40,.34)

    a["level_meshes"]=model.find_children("*","MeshInstance3D",true,false);actors[who]=a
    metrics[who]={"armature":sk.get_bone_count(),"controls":a.morph.size(),"peak_speed_m_s":0.,"yaw_min":180.,"yaw_max":-180.,"plant_samples":0,"max_plant_error_mm":0.,"Hair":{"samples":0,"contacts":0,"pre_mm":0.,"post_mm":0.},"Cloth":{"samples":0,"contacts":0,"pre_mm":0.,"post_mm":0.}}
    print("RIG ",who," shapes ",a.morph.size()," groups ",a.materials.Hair.size(),"/",a.materials.Cloth.size())

func light_at(pos,col,power,shadows):
    var l:=DirectionalLight3D.new();add_child(l);l.position=pos;l.look_at(Vector3.ZERO)
    l.light_color=col;l.light_energy=power;l.shadow_enabled=shadows;l.directional_shadow_max_distance=21.;l.shadow_bias=.028;l.shadow_normal_bias=.70
    l.light_angular_distance=.8
func landscape():
    var world:=WorldEnvironment.new();var env:=Environment.new();env.background_mode=Environment.BG_SKY;env.sky=Sky.new()
    var pano:=PanoramaSkyMaterial.new();pano.panorama=load("res://assets/Alps.hdr");env.sky.sky_material=pano;env.sky_rotation.y=deg_to_rad(107.)
    env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY;env.ambient_light_energy=.58;env.background_energy_multiplier=.72;env.tonemap_mode=Environment.TONE_MAPPER_ACES;world.environment=env;add_child(world)
    light_at(Vector3(-3.,3.8,2.),Color(1,.86,.73),1.22,true);light_at(Vector3(2.,2.,-3.),Color(.88,.95,1),.79,false);light_at(Vector3(1.,1.,3.),Color(.87,.92,1),.30,false)
    var terrain:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(78,64);terrain.mesh=plane;terrain.position=Vector3(0,-.003,0);add_child(terrain)
    soil.shader=preload("res://terrain.gdshader");soil.set_shader_parameter("soil",load("res://assets/Trail.jpg"));soil.set_shader_parameter("relief",load("res://assets/TrailNormal.jpg"));terrain.material_override=soil
    trail_edges()

func trail_edges():
    var rng:=RandomNumberGenerator.new();rng.seed=23091
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in 10500:
        var x=rng.randf_range(-21,24);var z=rng.randf_range(-13,12)
        if abs(z-x*.21+.22*sin(x*.72))<1.40:continue
        var tall=rng.randf_range(.033,.14);var width=rng.randf_range(.0018,.0056)
        var p=Vector3(x,0,z);var c=Color(.20,.22,.088).lerp(Color(.44,.40,.21),rng.randf())
        for j in 3:
            var angle=rng.randf_range(0,TAU);var axis=Vector3(cos(angle),0,sin(angle));var bend=Vector3(sin(angle),0,-cos(angle))*tall*.31
            for vert in [p-axis*width,p+axis*width,p+bend+Vector3.UP*tall]:
                st.set_color(c);st.set_normal(Vector3.UP);st.add_vertex(vert)
    var grass:=MeshInstance3D.new();grass.mesh=st.commit();var gm:=StandardMaterial3D.new();gm.vertex_color_use_as_albedo=true;gm.vertex_color_is_srgb=true;gm.cull_mode=BaseMaterial3D.CULL_DISABLED;gm.roughness=1.;grass.material_override=gm;add_child(grass)

func set_rot(a,n,q):
    var b=a.bones[n];a.sk.set_bone_pose_rotation(b.i,(b.local.basis.get_rotation_quaternion()*b.q.inverse()*q*b.q).normalized())
func plant_leg(a,side,goal):
    # Preserve foot orientation while making the planted ankle coincide with its world anchor.
    var sk:Skeleton3D=a.sk
    var thigh=a.bones["thigh."+side].i;var shin=a.bones["shin."+side].i;var foot=a.bones["foot."+side].i
    var hip=sk.get_bone_global_pose(thigh);var knee=sk.get_bone_global_pose(shin);var ankle=sk.get_bone_global_pose(foot)
    var end=sk.to_local(goal);var axis=(end-hip.origin).normalized()
    var upper=knee.origin-hip.origin;var lower=ankle.origin-knee.origin
    var d=clampf(end.distance_to(hip.origin),absf(upper.length()-lower.length())+.00001,upper.length()+lower.length()-.00001)
    var along=(d*d+upper.length_squared()-lower.length_squared())/(2.*d)
    var normal=(upper-axis*upper.dot(axis)).normalized()
    var new_knee=hip.origin+axis*along+normal*sqrt(maxf(0.,upper.length_squared()-along*along))
    hip.basis=Basis(Quaternion(upper.normalized(),(new_knee-hip.origin).normalized()))*hip.basis
    sk.set_bone_global_pose(thigh,hip);knee=sk.get_bone_global_pose(shin)
    var curr=sk.get_bone_global_pose(foot)
    knee.basis=Basis(Quaternion((curr.origin-knee.origin).normalized(),(end-knee.origin).normalized()))*knee.basis
    sk.set_bone_global_pose(shin,knee);curr=sk.get_bone_global_pose(foot);curr.basis=ankle.basis;sk.set_bone_global_pose(foot,curr)

func skin_bone(a,n):
    if not a.rest_cache.has(n):
        var b=a.bones[n];a.rest_cache[n]=a.sk.global_transform*a.sk.get_bone_global_pose(b.i)*b.inv
    return a.rest_cache[n]
func build_caps(who):
    var a=actors[who]
    for tag in ["Hair","Cloth"]:
        var us=PackedVector4Array();var ue=PackedVector4Array();var list=[]
        for c in profiles[who].capsules[tag]:
            var start=skin_bone(a,c[1])*v(c[2]);var end=skin_bone(a,c[3])*v(c[4]);list.append([start,end,c[5]])
            us.append(Vector4(start.x,start.y,start.z,c[5]));ue.append(Vector4(end.x,end.y,end.z,0.))
        a.caps[tag]=list
        while us.size()<8:us.append(Vector4.ZERO);ue.append(Vector4.ZERO)
        for m in a.materials[tag]:
            m.set_shader_parameter("starts",us);m.set_shader_parameter("ends",ue);m.set_shader_parameter("count",list.size());m.set_shader_parameter("constrain",contacts);m.set_shader_parameter("diagnostic",highlight)

func pushout(p,c,pin):
    var ab=c[1]-c[0];var center=c[0]+ab*clampf((p-c[0]).dot(ab)/maxf(ab.length_squared(),.00000001),0.,1.)
    var dv=p-center;var dep=c[2]*(.72+.28*pin)+.0015*pin-dv.length()
    return dv.normalized()*maxf(0.,dep)

func animate(who,now,dt):
    var a=actors[who];var stats=metrics[who];a.rest_cache.clear()
    var index=clampf(now*30.,0.,419.9999);var n=floori(index);var u=index-n
    var previous=data.frames[n][who];var next=data.frames[n+1][who]
    var pos=v(previous.root).lerp(v(next.root),u);var yaw=lerpf(previous.yaw,next.yaw,u)
    a.node.position=pos;a.node.rotation.y=deg_to_rad(yaw)
    var b=a.bones.pelvis
    a.sk.set_bone_pose_position(b.i,b.local.origin+v(previous.pelvis).lerp(v(next.pelvis),u))
    for name_ in previous.bones:
        if a.bones.has(name_):set_rot(a,name_,quat(previous.bones[name_]).slerp(quat(next.bones[name_]),u))
    for side in ["L","R"]:
        if previous.feet[side][3]==1 and next.feet[side][3]==1:
            plant_leg(a,side,v(previous.feet[side]).lerp(v(next.feet[side]),u))
    var list=a.morph.keys();list.append_array(["AU45","AU46_L","AU46_R"]);list.sort()
    var tested=audit_face_name if face_dir else String(list[selected_au%list.size()])
    for key in a.morph:
        var val=lerpf(previous.face.get(key,0.),next.face.get(key,0.),u)
        if key.begins_with("AU43_"):
            for event in ["AU45","AU46_"+key.right(1)]:val=maxf(val,lerpf(previous.face.get(event,0.),next.face.get(event,0.),u))
        if inspect_face:
            val=amount if who==selected_actor and key==tested else 0.
            if who==selected_actor and key.begins_with("AU43_") and (tested=="AU45" or tested=="AU46_"+key.right(1)):
                val=amount*(1. if face_dir else sin(PI*clampf(fmod(now,1.8)/.21,0.,1.))**2)
        for pair in a.morph[key]:pair[0].set_blend_shape_value(pair[1],val)
    if inspect_face and who==selected_actor:label.text="%s    %s    %.2f   [← →  ↑ ↓   Tab]"%[who,tested,amount]
    var grin=previous.face.AU12_L;var brow=previous.face.AU04_L;var nose=previous.face.AU09_L
    for m in a.skin:
        m.set_shader_parameter("strain",Vector3(0,0,0) if inspect_face else Vector3(brow,nose,grin))
    build_caps(who)
    var velocity=(pos-a.prev_p)/maxf(dt,.0001) if a.initialized else Vector3.ZERO
    var accel=(velocity-a.prev_v)/maxf(dt,.0001) if a.initialized else Vector3.ZERO
    var twist=clampf((yaw-a.yaw)/maxf(dt,.001),-175.,175.) if a.initialized else 0.
    var local=a.node.global_basis.inverse()*accel.limit_length(17.0)
    a.initialized=true;a.yaw=yaw;a.prev_p=pos;a.prev_v=velocity
    var guide={}
    for nm in a.spring:
        var st=a.spring[nm];var hair=nm.begins_with("Hair");var phase=st.salt
        var vel=lerpf(previous.speed,next.speed,u);var stride=sin(now*(18.6 if who=="CC" else 17.8)+phase)
        var base=Vector3(2.5*sin(now*2.+phase)+vel*(2.2+1.6*stride)-local.z*.78,twist*.025,3.1*sin(now*2.6+phase)-local.x*.85+twist*(.053 if hair else .038))
        base*=1.14 if hair else .80
        if who=="Roger" and hair:base*=.76
        var steps=maxi(1,ceili(dt*120.));var h=dt/steps
        for j in steps:
            st.dq+=((base-st.q)*(75. if hair else 110.)-st.dq*(11. if hair else 14.))*h;st.q+=st.dq*h
        var q=Quaternion.from_euler(st.q*PI/180.)
        set_rot(a,nm,q)
        if contacts and profiles[who].anchors.has(nm):
            var bone=a.bones[nm];var pose=a.sk.global_transform*a.sk.get_bone_global_pose(bone.i)
            var tip=pose*bone.inv*v(profiles[who].anchors[nm]);var moved=tip
            for cap in a.caps["Hair" if hair else "Cloth"]:moved+=pushout(moved,cap,1.)
            var length=pose.origin.distance_to(tip)
            if moved.distance_to(tip)>.0001 and length>.006:
                var turn=Quaternion((tip-pose.origin).normalized(),(moved-pose.origin).normalized())
                var axis=(a.sk.global_transform*a.sk.get_bone_global_pose(bone.parent)).basis.orthonormalized().inverse()*turn.get_axis()
                axis=a.sk.get_bone_global_rest(bone.parent).basis*axis
                var correction=Quaternion(axis.normalized(),minf(turn.get_angle(),.20)*minf(1.,dt*32.)) if axis.length_squared()>.000001 else Quaternion.IDENTITY
                q=(correction*q).normalized()
                st.q=q.get_euler()*180./PI;st.dq*=exp(-7.*dt)
                set_rot(a,nm,q)
        guide[nm]=[q.x,q.y,q.z,q.w]
    a.rest_cache.clear()
    if audit_path:
        stats.peak_speed_m_s=maxf(stats.peak_speed_m_s,previous.speed);stats.yaw_min=minf(stats.yaw_min,yaw);stats.yaw_max=maxf(stats.yaw_max,yaw)
        if frame_number%2==0:sample_mesh(who)
        for side in ["L","R"]:
            if previous.feet[side][3]==1 and next.feet[side][3]==1:
                var bn=a.bones["foot."+side];var act=a.sk.global_transform*a.sk.get_bone_global_pose(bn.i).origin
                var goal=v(previous.feet[side]).lerp(v(next.feet[side]),u);stats.max_plant_error_mm=maxf(stats.max_plant_error_mm,act.distance_to(goal)*1000.);stats.plant_samples+=1
    return guide

func sample_mesh(who):
    var a=actors[who]
    for tag in ["Hair","Cloth"]:
        var stats=metrics[who][tag]
        for probe in profiles[who].probes[tag]:
            var rest=Vector3(probe[0],probe[1],probe[2]);var p=Vector3.ZERO;var weights=0.
            for j in probe[4]:
                p+=(skin_bone(a,j[0])*rest)*j[1];weights+=j[1]
            p/=maxf(weights,.001);var pin=smoothstep(.02,.34,probe[3]);var q=p;var pre=0.;var after=0.
            for cap in a.caps[tag]:pre=maxf(pre,pushout(q,cap,pin).length())
            if contacts and pre>.000001:
                for pass_ in 10:
                    var worst=0.
                    for cap in a.caps[tag]:
                        var correction=pushout(q,cap,pin);q+=correction;worst=maxf(worst,correction.length())
                    if worst<.00001:break
                var outward=(q-p+Vector3(.00013,.00004,.00009)).normalized()
                for hop in 32:
                    var depth=0.
                    for cap in a.caps[tag]:depth=maxf(depth,pushout(q,cap,pin).length())
                    if depth<.00001:break
                    q+=outward*maxf(.002,depth)
            if contacts:
                var missed=0.
                for cap in a.caps[tag]:missed=maxf(missed,pushout(q,cap,pin).length())
                if missed>.00001:
                    var dir=(q-p+Vector3(.00013,.00004,.00009)).normalized();var hi=0.;var lo=0.
                    for cap in a.caps[tag]:hi=maxf(hi,maxf((cap[0]-q).dot(dir),(cap[1]-q).dot(dir))+cap[2]+.002)
                    for i in 12:
                        var mid=(hi+lo)*.5;var inside=false
                        for cap in a.caps[tag]:
                            if pushout(q+dir*mid,cap,pin).length()>.0000001:inside=true
                        if inside:lo=mid
                        else:hi=mid
                    q+=dir*hi
            for cap in a.caps[tag]:after=maxf(after,pushout(q,cap,pin).length())
            stats.samples+=1;stats.contacts+=int(pre>.0001);stats.pre_mm=maxf(stats.pre_mm,pre*1000.);stats.post_mm=maxf(stats.post_mm,after*1000.)

func camera_pose(now):
    var cc=actors.CC.node;var ro=actors.Roger.node;var center=(cc.position+ro.position)*.5
    var eye:Vector3;var target:Vector3
    var shot=mode
    if shot==0:shot=1 if now<3.72 else 2 if now<7.36 else 3 if now<9.95 else 4 if now<12.67 else 5
    if inspect_face:shot=3 if selected_actor=="CC" else 4
    if shot==1:
        var u=shot_ease(now/3.72);eye=center+Vector3(2.28-.85*u,1.02+.18*u,3.93-.57*u);target=center+Vector3(.20,.96,.03);cam.fov=34.
    elif shot==2:
        var u=shot_ease((now-3.72)/3.64);eye=center+Vector3(2.30-2.65*u,.87+.36*u,3.15+.22*u);target=center+Vector3(.12,.89,.03);cam.fov=36.2
    elif shot==3 or shot==4:
        var a=actors.CC if shot==3 else actors.Roger;var who="CC" if shot==3 else "Roger"
        var near=Vector3(0.,1.545 if shot==3 else 1.663,.085)
        var h=skin_bone(a,"head")*near
        var forward=a.node.global_basis*Vector3.BACK;var right=a.node.global_basis*Vector3.RIGHT
        var u=shot_ease((now-(7.36 if shot==3 else 9.95))/2.59)
        eye=h+forward*(.66-.082*u)+right*((.13-.12*u) if shot==3 else -.13+.1*u)+Vector3.UP*.010
        target=h+Vector3.DOWN*.014+right*(.03 if who=="CC" else -.025);cam.fov=29.5
    else:
        eye=center+Vector3(-.18,1.47,2.17);target=center+Vector3(.0,1.38,.05);cam.fov=32.
    for ch in actors:
        var wide=wide_lod and shot in [1,2] and not proof
        for mesh in actors[ch].level_meshes:
            if String(mesh.name).ends_with("_Body") or String(mesh.name).ends_with("_Hair") or String(mesh.name).ends_with("_Cloth"):
                mesh.lod_bias=.52 if wide else 1.
    optics.dof_blur_far_enabled=true;optics.dof_blur_far_distance=eye.distance_to(target)+(0.14 if shot==3 or shot==4 else 1.5)
    optics.dof_blur_far_transition=.75 if shot==3 or shot==4 else 5.0
    optics.dof_blur_amount=.105 if shot==3 or shot==4 else .035
    if proof:
        var a=actors.CC if now<4. else actors.Roger
        var p=a.node.global_position
        target=p+a.node.global_basis*(Vector3(-.065,1.32,.04) if now<4. else Vector3(.07,.98,.08))
        eye=target+a.node.global_basis*(Vector3(-.37,.035,.80) if now<4. else Vector3(.47,-.017,.80))
        cam.fov=37.;optics.dof_blur_far_distance=.99;optics.dof_blur_amount=.07
    cam.position=eye;cam.look_at(target)

func _process(delta):
    if face_dir:
        if face_pending:return
        if not face_jobs:get_tree().quit();return
        var job=face_jobs.pop_front();selected_actor=job[0];audit_face_name=job[1];inspect_face=true;amount=1.
        clock=8.66 if selected_actor=="CC" else 11.32
        for who in actors:actors[who].initialized=false
    var tick=Time.get_ticks_usec();var wall=(tick-last_ticks)*.001;last_ticks=tick
    var dt=(1./30.) if fixed_capture else clampf(delta,0.0001,.07)
    if paused or face_dir:dt=0.
    var pose={};var feet=PackedVector4Array()
    for who in ["CC","Roger"]:
        pose[who]=animate(who,clock,dt)
        var a=actors[who]
        for side in ["L","R"]:
            var bone=a.bones["foot."+side];var fp=a.sk.global_transform*a.sk.get_bone_global_pose(bone.i).origin
            feet.append(Vector4(fp.x,fp.y,fp.z,1.))
    soil.set_shader_parameter("feet",feet);camera_pose(clock)
    if face_dir:
        label.visible=false;face_pending=true;take_face.call_deferred(selected_actor,audit_face_name);return
    if bake_path:baked.append(pose)
    if capture_dir and snapshots and clock+.0001>=snapshots[0]:
        var when=snapshots.pop_front();snap.call_deferred(when)
    frame_number+=1
    if benchmark_path:
        if not warm and tick-start_ticks>3000000:warm=true;start_ticks=tick;clock=0.
        elif warm:
            timings.append(wall);tri_counts.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME));draw_counts.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
            gpu_times.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
            if tick-start_ticks>=14000000:
                timings.sort();gpu_times.sort();tri_counts.sort();draw_counts.sort()
                save_json(benchmark_path,{"gpu":RenderingServer.get_video_adapter_name(),"backend":RenderingServer.get_current_rendering_driver_name(),"pixels":str(get_viewport().get_texture().get_size()),"frames":timings.size(),"mean_fps":1000.*timings.size()/timings.reduce(func(x,y):return x+y,0.),"p50_ms":timings[timings.size()/2],"p95_ms":timings[ceili(timings.size()*.95)-1],"gpu_p50_ms":gpu_times[gpu_times.size()/2],"median_render_primitives":tri_counts[tri_counts.size()/2],"median_draws":draw_counts[draw_counts.size()/2],"wide_lod":wide_lod});get_tree().quit()
    clock+=dt
    if clock>=sequence_len-.00001:
        if audit_path:save_json(audit_path,{"engine":Engine.get_version_info().string,"contacts_enabled":contacts,"frames":frame_number,"actors":metrics})
        if bake_path:save_json(bake_path,baked)
        if audit_path or bake_path or capture_dir:get_tree().quit()
        clock=0.;frame_number=0
        for who in actors:actors[who].initialized=false

func take_face(who,n):
    await RenderingServer.frame_post_draw
    var pic=get_viewport().get_texture().get_image()
    pic.resize(768,432,Image.INTERPOLATE_LANCZOS)
    pic.save_png(face_dir+"/"+who+"-"+n+".png");face_pending=false

func save_json(path,value):FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(value))
func snap(at):
    await RenderingServer.frame_post_draw
    get_viewport().get_texture().get_image().save_png(capture_dir+"/%04d.png"%roundi(at*100.))
func _unhandled_key_input(e):
    if not e is InputEventKey or not e.pressed or e.echo:return
    match e.keycode:
        KEY_SPACE:paused=not paused
        KEY_R:clock=0.;frame_number=0;actors.CC.initialized=false;actors.Roger.initialized=false
        KEY_C:contacts=not contacts
        KEY_H:highlight=not highlight
        KEY_F2:inspect_face=not inspect_face;label.visible=inspect_face
        KEY_TAB:selected_actor="Roger" if selected_actor=="CC" else "CC"
        KEY_RIGHT:selected_au+=1
        KEY_LEFT:selected_au=maxi(0,selected_au-1)
        KEY_UP:amount=clampf(amount+.1,0.,1.)
        KEY_DOWN:amount=clampf(amount-.1,0.,1.)
        KEY_0,KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:mode=e.keycode-KEY_0
