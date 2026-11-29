extends SceneTree

const Unified=preload("res://lab/unified_010/scene.tscn")
const Preview=preload("res://lab/character_vfx/scene.tscn")
var failures:Array[String]=[]
var output:String=""

func _initialize()->void:
    call_deferred("run")

func check(ok:bool,msg:String)->void:
    if not ok:
        failures.append(msg)
        print("FAIL ",msg)

func press(node,key:int,unified:bool)->void:
    var event:=InputEventKey.new()
    event.physical_keycode=key
    event.pressed=true
    if unified:node._unhandled_input(event)
    else:node._unhandled_key_input(event)

func capture(im:Image,name:String)->void:
    check(im!=null and not im.is_empty(),name+" image")
    if im!=null and not im.is_empty() and not output.is_empty():
        check(im.save_png(output.path_join(name+".png"))==OK,name+" save")

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty():
        output=args[0]
        DirAccess.make_dir_recursive_absolute(output)
    var scene=Unified.instantiate()
    root.add_child(scene)
    scene.paused=true
    scene.set_process(false)
    check(scene.character_vfx_ready,"Unified ready")
    if not scene.character_vfx_ready:
        quit(2)
        return
    var cv=scene.character_vfx_view
    check(int(cv.sidecar.schema)==1,"default legacy schema")
    var before:PackedByteArray=scene.world.save()
    var legacy:Image=scene.view.render(scene.world)
    capture(legacy,"unified-legacy")
    press(scene,KEY_F7,true)
    check(int(cv.sidecar.schema)==2 and int(cv.fx.data.schema)==2 and int(cv.fx_secondary.data.schema)==2,"F7 configures both actors")
    check(scene.world.save()==before,"profile selection is presentation only")
    for i in 36:
        scene.world.step({"forward":i<18},{"back":i<18})
        scene.view.render(scene.world)
    var modern:Image=scene.view.render(scene.world)
    capture(modern,"unified-modern")
    check(modern!=null and cv.window_count>0,"modern visible active windows")
    var switched:PackedByteArray=scene.world.save()
    press(scene,KEY_F7,true)
    check(int(cv.sidecar.schema)==1 and int(cv.fx.data.schema)==1 and int(cv.fx_secondary.data.schema)==1,"F7 returns to legacy")
    check(scene.world.save()==switched,"legacy selection leaves World exact")
    press(scene,KEY_F7,true)
    scene.reset()
    check(int(cv.sidecar.schema)==2,"reset preserves selection")
    scene.queue_free()
    await process_frame
    var preview=Preview.instantiate()
    root.add_child(preview)
    preview.set_physics_process(false)
    check(preview.ready_ok,"standalone preview ready")
    if preview.ready_ok:
        check(int(preview.view.sidecar.schema)==1,"preview default legacy")
        press(preview,KEY_M,false)
        check(int(preview.view.sidecar.schema)==2,"preview M selects modern")
        for i in 36:preview._physics_process(1./60.)
        check(preview.view.window_count>0,"preview active modern windows")
        var preview_image:Image=preview.view.render(preview.view.bridge.prepare(preview.rig,preview.idle.pose,preview.view.player_profile),preview.t-1)
        capture(preview_image,"character-preview-modern")
        press(preview,KEY_M,false)
        check(int(preview.view.sidecar.schema)==1,"preview M returns legacy")
    preview.queue_free()
    print("Character VFX profile switch failures: ",failures.size())
    quit(0 if failures.is_empty() else 1)