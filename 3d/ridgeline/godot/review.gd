extends "res://ridge.gd"

var batch:=[]
var out_dir:=""
var old_path:=""
var waiting:=false
var original_materials:=[]
func _ready():
    super._ready()
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--review="):out_dir=arg.trim_prefix("--review=")
        if arg.begins_with("--old="):old_path=arg.trim_prefix("--old=")
    for pair in [["front",0.],["side",90.],["back",180.]]:
        batch.append(["ortho","both",pair[1],"orthographic-"+pair[0]])
    for who in ["CC","Roger"]:
        for ang in [0.,45.,90.]:batch.append(["profile",who,ang,who+"-profile-"+str(int(ang))])
        for stage in [0.,.5,1.]:
            var smark=str(roundi(stage*100))
            batch.append(["eye",who,stage,who+"-eye-"+smark])
            batch.append(["mouth",who,stage,who+"-mouth-"+smark])
            batch.append(["hand",who,stage,who+"-hand-"+smark])
            batch.append(["knee",who,stage,who+"-knee-"+smark])
        batch.append(["cloth",who,0.,who+"-fabric-after"])
        if old_path:batch.append(["cloth",who,1.,who+"-fabric-before"])
    if not out_dir:out_dir=OS.get_user_data_dir()
    for child in get_children():
        if child is MeshInstance3D:child.visible=false
        if child is WorldEnvironment:
            child.environment.background_mode=Environment.BG_COLOR
            child.environment.background_color=Color(.20,.23,.25)
    optics.dof_blur_far_enabled=false
    for who in actors:
        for mesh in actors[who].node.find_children("*","MeshInstance3D",true,false):
            for j in mesh.mesh.get_surface_count():
                var mat=mesh.get_active_material(j)
                if mat is StandardMaterial3D and mesh.name.ends_with("_Body") and mat.albedo_texture:
                    original_materials.append([who,mat,mat.albedo_texture])
func _process(_d):
    if waiting:return
    if not batch:get_tree().quit();return
    var job=batch.pop_front();var typ=job[0];var who=job[1];var f=job[2]
    for item in original_materials:item[1].albedo_texture=item[2]
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    for n in actors:
        var a=actors[n];a.node.visible=(n==who or who=="both");a.node.position=Vector3((-.49 if n=="CC" else .49) if who=="both" else 0.,0,0);a.node.rotation=Vector3.ZERO
        a.sk.reset_bone_poses();a.rest_cache.clear();a.initialized=false
        for k in a.morph:
            for pair in a.morph[k]:pair[0].set_blend_shape_value(pair[1],0.)
        for mat in a.skin:mat.set_shader_parameter("strain",Vector3.ZERO)
        if typ=="ortho":a.node.rotation.y=deg_to_rad(f)
        build_caps(n)
    var target=Vector3(0,.94,0);var direction=Vector3(0,0,1);cam.size=2.04
    if who!="both":
        var a=actors[who];var cc=who=="CC"
        if typ in ["profile","eye","mouth"]:
            target=Vector3(0,1.52 if cc else 1.660,.055)
            if typ=="profile":direction=Vector3(sin(deg_to_rad(f)),.02,cos(deg_to_rad(f)));cam.size=.39
            else:
                cam.size=.295;direction=Vector3(-.10,.015,1.).normalized()
                for side in ["L","R"]:
                    var keys={"AU43_"+side:f} if typ=="eye" else {"AU12_"+side:f*.65,"AU25":f*.42,"AU26":f*.60}
                    for k in keys:
                        for pair in a.morph[k]:pair[0].set_blend_shape_value(pair[1],keys[k])
        elif typ=="hand":
            set_rot(a,"upper_arm.R",Quaternion(Vector3.BACK,deg_to_rad(-48.))*Quaternion(Vector3.RIGHT,deg_to_rad(-26.)))
            set_rot(a,"forearm.R",Quaternion(Vector3.RIGHT,deg_to_rad(-50.)))
            for digit in ["Thumb","Index","Middle","Ring","Little"]:
                for joint in ["","_Mid","_Tip"]:
                    var q=(38 if digit=="Thumb" else 84 if joint=="" else 94 if joint=="_Mid" else 57)*(f*.90+.10)*(1.04 if digit=="Little" else .96 if digit=="Index" else 1.)
                    var spread=(.19 if digit=="Thumb" else .0)*f
                    set_rot(a,"Finger_"+digit+"_R"+joint,Quaternion(Vector3.FORWARD,-deg_to_rad(q))*Quaternion(Vector3.RIGHT,spread+(deg_to_rad(37.)*f if digit=="Thumb" else 0.)))
            target=a.sk.get_bone_global_pose(a.bones["hand.R"].i).origin+Vector3(-.006,-.058,.010)
            direction=Vector3(.87,-.16,1.42).normalized()
            # Hide neighbouring torso and garment using the camera near plane only in the hand inspection.
            cam.size=.178
        elif typ=="knee":
            for key in ["thigh.L","shin.L","foot.L"]:
                var angle=-67*f if key=="thigh.L" else 95*f if key=="shin.L" else -28*f
                set_rot(a,key,Quaternion(Vector3.RIGHT,deg_to_rad(angle)))
            var b=a.bones["thigh.L"];target=a.sk.get_bone_global_pose(b.i).origin+Vector3(0,-.12,.09);direction=Vector3(.75,-.01,1.).normalized();cam.size=.54
        elif typ=="cloth":
            # Replay a fixed running pose. Switch only the albedo atlas in the comparison.
            animate(who,1.28,0.);target=a.node.position+Vector3(.0,.85,0.);direction=Vector3(.43,.04,1.).normalized();cam.size=.65
            if f>0. and old_path:
                var path=old_path+"/"+who+"/BaseColor.jpg"
                var old_image=Image.load_from_file(path)
                if not old_image.is_empty():
                    old_image.generate_mipmaps();var tex=ImageTexture.create_from_image(old_image)
                    for item in original_materials:
                        if item[0]==who and item[2].get_width()>=4000:item[1].albedo_texture=tex
    cam.position=target+direction*4.;cam.look_at(target);cam.near=.025
    if typ=="hand":
        # Body geometry on the camera-to-hand segment can occlude an inward-facing palm.
        var actor=actors[who];actor.rest_cache.clear()
        var hand_world=skin_bone(actor,"hand.R");var rest=actor.bones["hand.R"].rest.origin
        target=hand_world*(rest+Vector3(.002,-.063,.009))
        direction=(hand_world.basis*Vector3(.86,.04,.68)).normalized()
        cam.position=target+direction*.35;cam.look_at(target,(hand_world.basis*Vector3.UP).normalized())
    label.visible=false;waiting=true;review_snap.call_deferred(job[3])
func review_snap(file):
    await RenderingServer.frame_post_draw
    var pic=get_viewport().get_texture().get_image();pic.resize(960,540,Image.INTERPOLATE_LANCZOS);pic.save_png(out_dir+"/"+file+".png");waiting=false
