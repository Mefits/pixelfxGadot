extends SceneTree
const Studio=preload("res://lab/character_lab/scene.tscn")
const Profile=preload("res://lab/character_lab/profile.gd")
var failures:Array[String]=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok:failures.append(msg)
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=2:quit(2);return
    var s=Studio.instantiate()
    root.add_child(s)
    await process_frame
    await process_frame
    check(s.picture.texture!=null,"rendered initial preview")
    s.load_preset("lean")
    check(s.d.id=="lean","lean preset")
    s.params.torso.value=1.19
    check(is_equal_approx(float(s.d.shape.torso),1.19),"slider changes actual profile")
    s.colors[0][0].color=Color("#a67768")
    s.colors[0][0].color_changed.emit(s.colors[0][0].color)
    check(s.d.palette[0][0]==s.pack(Color("#a67768")),"palette changes profile")
    s.open_reference(args[1])
    check(s.reference_image!=null and s.overlay.texture!=null,"local image reference import")
    if s.reference_image!=null:
        var old:Vector2=s.overlay.position
        s.reference_offset=Vector2(20.,10.)
        s.reference_alpha=.4
        s.layout_reference()
        check(s.overlay.position.is_equal_approx(old+Vector2(20,10)) and is_equal_approx(s.overlay.modulate.a,.4),"overlay transform")
        s.reference_behind=true
        s.layout_reference()
        check(s.overlay.get_index()<s.picture.get_index(),"reference behind")
        s.reference_behind=false
        s.layout_reference()
        check(s.overlay.get_index()>s.picture.get_index(),"reference in front")
    s.look_buttons.hair.button_pressed=true
    s.look_buttons.collar.button_pressed=true
    s.look_buttons.joints.button_pressed=true
    check(Profile.look(s.d).hair and Profile.look(s.d).collar and Profile.look(s.d).joints,"appearance controls")
    s.show_joints=true
    s.dirty=true
    await process_frame
    await RenderingServer.frame_post_draw
    check(s.guide_points.size()>10 and s.guide_segments.size()==s.guide_points.size()-1,"actual joint guide")
    check(root.get_texture().get_image().save_png(args[0].path_join("studio-reference.png"))==OK,"reference fitting screenshot")
    s.profile_id.text="qa-"+str(Time.get_ticks_usec())
    s.profile_name.text="QA only"
    var path:String=s.PROFILE_FOLDER+s.profile_id.text+".json"
    check(not FileAccess.file_exists(path),"test id unique")
    s.save_profile()
    var loaded:=Profile.load_profile(path)
    check(not loaded.is_empty() and is_equal_approx(float(loaded.get("shape",{}).get("torso",0.)),1.19),"saved actual profile")
    check(Profile.look(loaded).hair and Profile.look(loaded).collar and Profile.look(loaded).joints,"appearance persisted")
    s.load_preset("control")
    check(is_equal_approx(float(s.d.shape.torso),1.),"preset reset")
    if not loaded.is_empty():
        s.d=loaded
        s.sync_controls()
        check(is_equal_approx(s.params.torso.value,1.19),"loaded slider")
        check(s.look_buttons.hair.button_pressed and s.look_buttons.collar.button_pressed and s.look_buttons.joints.button_pressed,"loaded appearance controls")
    if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
    s.reference_image=null
    s.overlay.texture=null
    s.show_joints=false
    s.load_preset("lean-layered")
    check(s.d.id=="lean-layered" and s.look_buttons.hair.button_pressed,"layered preset")
    s.angle_slider.value=90.
    await process_frame
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(args[0].path_join("studio-layered-90.png"))==OK,"layered viewport")
    s.angle_slider.value=0.
    s.load_preset("broad")
    s.select_mode(1)
    await process_frame
    await RenderingServer.frame_post_draw
    check(s.picture.texture!=null and s.status.text.find("Raster:")==-1,"guard preview")
    var image:=root.get_texture().get_image()
    check(image.save_png(args[0].path_join("studio.png"))==OK,"actual viewport screenshot")
    s.select_mode(2)
    for t in 30:s.advance()
    await process_frame
    await RenderingServer.frame_post_draw
    check(s.mode==2 and s.player.age==30,"hook playback")
    check(root.get_texture().get_image().save_png(args[0].path_join("studio-hook.png"))==OK,"hook viewport screenshot")
    print("CHARACTER_UI ",JSON.stringify({"failures":failures,"size":root.size}))
    quit(0 if failures.is_empty() else 1)
