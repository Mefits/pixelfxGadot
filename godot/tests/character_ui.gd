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
    s.profile_id.text="qa-"+str(Time.get_ticks_usec())
    s.profile_name.text="QA only"
    var path:String=s.PROFILE_FOLDER+s.profile_id.text+".json"
    check(not FileAccess.file_exists(path),"test id unique")
    s.save_profile()
    var loaded:=Profile.load_profile(path)
    check(not loaded.is_empty() and is_equal_approx(float(loaded.get("shape",{}).get("torso",0.)),1.19),"saved actual profile")
    s.load_preset("control")
    check(is_equal_approx(float(s.d.shape.torso),1.),"preset reset")
    if not loaded.is_empty():
        s.d=loaded
        s.sync_controls()
        check(is_equal_approx(s.params.torso.value,1.19),"loaded slider")
    if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
    s.reference_image=null
    s.overlay.texture=null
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
