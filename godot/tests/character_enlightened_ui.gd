extends SceneTree
const Studio=preload("res://lab/character_lab/studio.gd")
const Profile=preload("res://lab/character_lab/profile.gd")
const Body=preload("res://lab/character_lab/body.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Neutral=preload("res://lab/body_weighted_057.gd")
var failures:Array[String]=[]
var out:String
var studio

func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)
func same_joints(a,b)->bool:
    for id in a.ids_in_order():
        if a.point3(id).distance_to(b.point3(id))>1e-4:return false
    return true
func capture(name:String)->void:
    await process_frame
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(out.path_join(name))==OK,"save "+name)
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1:quit(2);return
    out=args[0]
    DirAccess.make_dir_recursive_absolute(out)
    studio=Studio.new()
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.load_preset("enlightened")
    await process_frame
    check(studio.d.id=="enlightened","load Enlightened preset")
    var options_rect:Rect2=studio.options_container.get_global_rect()
    var last_option:Control=studio.options_container.get_child(studio.options_container.get_child_count()-1)
    check(last_option.get_global_rect().end.x<=options_rect.end.x+1. and last_option.get_global_rect().position.y>=options_rect.position.y and last_option.get_global_rect().end.y<=studio.get_window().size.y,"top toolbar wraps without clipping profile actions")
    check(studio.mode==3,"reference pose selected for reference profile")
    check(studio.reference_image!=null and studio.reference_image.get_width()==1024 and studio.reference_image.get_height()==1800,"load exact original reference")
    check(studio.reference_path.get_file()=="Просветленный.jpg","correct local reference path")
    check(is_equal_approx(studio.reference_scale,.8) and studio.reference_offset.is_equal_approx(Vector2(0,22)),"restore reference transform")
    check(is_equal_approx(studio.reference_alpha,.42) and studio.reference_behind,"restore reference alpha/order")
    check(is_equal_approx(studio.density,4.8),"restore model zoom")
    check(studio.overlay.get_index()<studio.picture.get_index(),"reference behind body")
    check(is_equal_approx(studio.params.chest_volume.value,1.6),"extended chest slider range")
    check(is_equal_approx(studio.params.pec_volume.value,1.0),"independent chest depth slider")
    check(is_equal_approx(studio.params.upper_arm_length.value,1.08) and is_equal_approx(studio.params.forearm_length.value,1.1),"independent arm length sliders")
    var neutral_pose:Dictionary=Neutral.stance()
    var neutral_rig=FK.new()
    neutral_rig.evaluate_spatial(neutral_pose,0)
    var ref_source:Dictionary=studio.source_pose()
    check(ref_source.rig.point3("elbow_near").x>neutral_rig.point3("elbow_near").x and ref_source.rig.point3("elbow_far").x<neutral_rig.point3("elbow_far").x,"reference pose spreads both arms outward")
    await capture("ui-enlightened-reference-behind.png")
    studio.select_mode(0)
    await capture("ui-enlightened-neutral.png")
    studio.select_mode(3)
    await capture("ui-enlightened-reference-pose.png")
    studio.reference_behind=false
    studio.layout_reference()
    check(studio.overlay.get_index()>studio.picture.get_index(),"reference can be placed in front")
    await capture("ui-enlightened-reference-front.png")
    studio.reference_behind=true
    studio.layout_reference()
    studio.angle_slider.value=90.
    await capture("ui-enlightened-090.png")
    studio.angle_slider.value=180.
    await capture("ui-enlightened-180.png")
    studio.angle_slider.value=0.
    studio.select_mode(1)
    await capture("ui-enlightened-guard.png")
    studio.select_mode(2)
    for i in 30:studio.advance()
    await capture("ui-enlightened-hook.png")

    var art:Dictionary=Neutral.stance()
    var rig=FK.new()
    rig.evaluate_spatial(art,0)
    var control:Dictionary=Profile.load_profile("res://lab/character_lab/profiles/control.json")
    var body=Body.new()
    var q0=body.preview_rig(rig,control,art)
    var qe=body.preview_rig(rig,studio.d,art)
    check(body.make(rig,art,studio.d)!=body.make(rig,art,control),"actual anatomy differs from control")
    check(qe.point3("knee_near").distance_to(qe.point3("thigh_near"))>q0.point3("knee_near").distance_to(q0.point3("thigh_near")),"thigh length affects solved skeleton")
    check(qe.point3("foot_near").distance_to(qe.point3("knee_near"))>q0.point3("foot_near").distance_to(q0.point3("knee_near")),"shin length affects solved skeleton")
    var chest:Dictionary=studio.d.duplicate(true)
    chest.shape.chest_volume=1.2
    var chest_q=body.preview_rig(rig,chest,art)
    check(same_joints(chest_q,qe) and body.make(rig,art,chest)!=body.make(rig,art,studio.d),"chest volume changes mesh only")
    var head:Dictionary=studio.d.duplicate(true)
    head.shape.head_width=1.2
    var head_q=body.preview_rig(rig,head,art)
    check(same_joints(head_q,qe) and body.make(rig,art,head)!=body.make(rig,art,studio.d),"head width changes head volume only")
    var arm:Dictionary=studio.d.duplicate(true)
    arm.shape.upper_arm_volume=1.0
    var arm_q=body.preview_rig(rig,arm,art)
    check(same_joints(arm_q,qe) and body.make(rig,art,arm)!=body.make(rig,art,studio.d),"upper arm volume changes mesh only")

    var id: String="enlightened-qa-"+str(Time.get_ticks_usec())
    studio.profile_id.text=id
    studio.profile_name.text="Enlightened QA"
    studio.save_profile()
    var path:String=studio.PROFILE_FOLDER+id+".json"
    var loaded:Dictionary=Profile.load_profile(path)
    check(not loaded.is_empty(),"save profile")
    check(loaded==studio.d,"exact saved profile roundtrip")
    check(loaded.has("reference") and loaded.reference.path.begins_with("../../../visual-results/_references/"),"portable reference path persisted")
    studio.d=loaded
    studio.sync_controls()
    check(studio.reference_image!=null and studio.reference_path.get_file()=="Просветленный.jpg","reload saved reference")
    check(is_equal_approx(studio.reference_scale,.8) and is_equal_approx(studio.density,4.8),"reload saved fitting transform")
    if FileAccess.file_exists(path):DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
    if FileAccess.file_exists(path+".tmp"):DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".tmp"))
    var large_offset:Dictionary=studio.d.duplicate(true)
    large_offset.reference.offset[1]=260.
    studio.d=large_offset
    studio.sync_controls()
    check(is_equal_approx(studio.reference_y_slider.value,260.),"reference Y slider covers validated offset range")
    studio.load_preset("enlightened")
    var unavailable:Dictionary=studio.d.duplicate(true)
    unavailable.reference.path+=".missing"
    studio.d=unavailable
    studio.sync_controls()
    check(studio.reference_image==null and studio.d.has("reference"),"missing source keeps reference metadata")
    var missing_id:String="enlightened-missing-qa-"+str(Time.get_ticks_usec())
    studio.profile_id.text=missing_id
    studio.profile_name.text="Missing reference QA"
    studio.save_profile()
    var missing_path:String=studio.PROFILE_FOLDER+missing_id+".json"
    var missing_loaded:Dictionary=Profile.load_profile(missing_path)
    check(not missing_loaded.is_empty() and missing_loaded.reference.path.ends_with(".missing"),"save retains unresolved reference path")
    if FileAccess.file_exists(missing_path):DirAccess.remove_absolute(ProjectSettings.globalize_path(missing_path))
    studio.load_preset("enlightened")
    print("CHARACTER_ENLIGHTENED_UI ",JSON.stringify({"reference":studio.reference_path,"shape":studio.d.shape,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
