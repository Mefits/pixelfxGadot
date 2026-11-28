extends SceneTree
const SharedConfig=preload("res://lab/unified_motion/workshop_config.gd")
var failures:Array[String]=[]
var out:String=""
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok:failures.append(msg);print("FAIL ",msg)
func key(code:Key,pressed:bool=true)->InputEventKey:
    var e:=InputEventKey.new()
    e.physical_keycode=code
    e.keycode=code
    e.pressed=pressed
    return e
func capture(name:String)->void:
    await process_frame
    await RenderingServer.frame_post_draw
    var im:Image=root.get_texture().get_image()
    check(im!=null and not im.is_empty(),"viewport "+name)
    if im!=null and not out.is_empty():check(im.save_png(out.path_join(name+".png"))==OK,"capture "+name)
func open_route(code:Key)->void:
    change_scene_to_file("res://lab/main.tscn")
    await process_frame
    await process_frame
    current_scene._unhandled_input(key(code))
    await process_frame
    await process_frame
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty():out=args[0];DirAccess.make_dir_recursive_absolute(out)
    SharedConfig.path="user://unified_ui_test.cfg"
    if FileAccess.file_exists(SharedConfig.path):DirAccess.remove_absolute(ProjectSettings.globalize_path(SharedConfig.path))
    check(ClassDB.class_exists("PixelFXBodyRaster"),"native body")
    check(ClassDB.class_exists("PixelFXAuraRaster"),"native aura")
    check(ClassDB.class_exists("MotionPhysics099D"),"native Box2D isolated studio")
    change_scene_to_file("res://lab/main.tscn")
    await process_frame
    await process_frame
    check(current_scene.routes.has_all(["T","M","C","P","Y","H","J","U","I","A","L"]),"all menu routes retained")
    await capture("menu")
    await open_route(KEY_T)
    var t=current_scene
    t.manual=true
    check(t.last_ok and t.raster!=null,"T native rendered")
    t._input(key(KEY_F3))
    check(t.polish.visible and not t.attack_polish.visible,"F3 panel")
    t.polish.sliders.height_scale.value=1.5
    t.polish.sliders.flight_seconds.value=.9
    t._input(key(KEY_D))
    t._input(key(KEY_SHIFT))
    for k in 20:t.advance(false)
    var speed:float=t.walker.ground_speed
    check(speed>0.,"run")
    t._input(key(KEY_SPACE))
    t._input(key(KEY_SPACE,false))
    for k in 20:t.advance(false)
    check(t.training.jump.state==2 and t.training.jump.flight_ticks==54 and is_equal_approx(t.training.jump.height_scale,1.5),"F3 settings drive real jump")
    t._input(key(KEY_SPACE))
    t._input(key(KEY_SPACE,false))
    check(t.training.jump.second_used and t.impulse_index>=0,"second jump from keyboard")
    await capture("T-F3-double-jump")
    t._input(key(KEY_D,false))
    t._input(key(KEY_SHIFT,false))
    t._input(key(KEY_F4))
    check(t.attack_polish.visible and not t.polish.visible,"F4 panel")
    t.attack_polish.sliders.prep_ticks.value=16.
    t.attack_polish.sliders.strike_ticks.value=6.
    t.attack_polish.sliders.reach_scale.value=.8
    await capture("T-F4")
    await open_route(KEY_M)
    var m=current_scene
    check(m.raster!=null and m.motion.item_count>0 and not m.document.is_empty(),"M editor usable")
    await capture("M")
    await open_route(KEY_C)
    var c=current_scene
    c.paused=true
    check(c.sprite.texture!=null,"C native render")
    c._unhandled_input(key(KEY_F9))
    check(not c.authored.is_empty() and c.world.authoring_error.is_empty(),"C M jab switch")
    c._unhandled_input(key(KEY_F9))
    c._unhandled_input(key(KEY_F3))
    check(c.polish.visible and is_equal_approx(c.polish.sliders.height_scale.value,1.5) and is_equal_approx(c.polish.sliders.flight_seconds.value,.9),"T F3 values shared with C")
    c._unhandled_input(key(KEY_SPACE))
    c.advance()
    check(c.world.jump_log.size()==1 and c.world.jumps[0].flight_ticks==54 and is_equal_approx(c.world.jumps[0].height_scale,1.5),"C F3 drives actual jump")
    for k in 22:c.advance()
    c.redraw()
    await capture("C-F3")
    var before:PackedByteArray=c.world.save()
    c._unhandled_input(key(KEY_X))
    c._unhandled_input(key(KEY_Z))
    check(before==c.world.save(),"C VFX and smear switches read-only")
    c._unhandled_input(key(KEY_F10))
    check(c.world.knockdown_enabled,"C down toggle")
    c._unhandled_input(key(KEY_F10))
    check(not c.world.knockdown_enabled,"C down experimental opt-in")
    c._unhandled_input(key(KEY_F4))
    check(c.attack_polish.visible and not c.polish.visible and c.attack_polish.sliders.prep_ticks.value==16. and c.attack_polish.sliders.strike_ticks.value==6.,"T F4 shared with C")
    c.attack_polish.attack_requested.emit(0)
    check(not c.world.kick_active[0].is_empty() and c.world.kick_active[0].marker==22,"F4 drives original attack")
    for k in 15:c.advance()
    c.redraw()
    await capture("C-F4")
    c._unhandled_input(key(KEY_F4))
    c._unhandled_input(key(KEY_F11))
    check(c.world.spatial_enabled,"C spatial opt-in")
    c._unhandled_input(key(KEY_3))
    for k in 21:c.advance()
    check(c.world.spatial_active(0) and c.world.contacts.size()==1,"C spatial real action")
    c.redraw()
    await capture("C-Spatial")
    c._unhandled_input(key(KEY_F11))
    await capture("C")
    print("UNIFIED_UI ",JSON.stringify({"failures":failures,"run_speed":speed,"F3_height":1.5,"F3_flight_ticks":54}))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(SharedConfig.path))
    quit(0 if failures.is_empty() else 1)
