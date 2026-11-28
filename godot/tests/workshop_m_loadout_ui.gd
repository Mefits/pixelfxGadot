extends SceneTree
## Real M save -> C reload, including slot-local rejection. Never overwrite
## an existing authored motion; restore the user's loadout file byte-for-byte.
const Asset=preload("res://lab/authoring/asset.gd")
const Punch=preload("res://lab/training_punch.gd")
const World=preload("res://lab/unified_motion/spatial_world.gd")
const CONFIG="user://training_loadout.json"
var failures:Array=[]
var ids:Array=[]
var had_config:bool=false
var config_before:PackedByteArray
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok:failures.append(label);print("FAIL ",label)
func key(code:Key)->InputEventKey:
    var e:=InputEventKey.new()
    e.physical_keycode=code
    e.keycode=code
    e.pressed=true
    return e
func open_route(code:Key)->void:
    change_scene_to_file("res://lab/main.tscn")
    await process_frame
    await process_frame
    current_scene._unhandled_input(key(code))
    await process_frame
    await process_frame
func write_config()->bool:
    var f:=FileAccess.open(CONFIG,FileAccess.WRITE)
    if f==null:return false
    f.store_string(JSON.stringify({"slots":ids}))
    f.close()
    return true
func cleanup()->void:
    if had_config:
        var f:=FileAccess.open(CONFIG,FileAccess.WRITE)
        if f!=null:
            f.store_buffer(config_before)
            f.close()
        check(FileAccess.get_file_as_bytes(CONFIG)==config_before,"original loadout restored")
    elif FileAccess.file_exists(CONFIG):
        check(DirAccess.remove_absolute(CONFIG)==OK,"temporary loadout removed")
    for id in ids:
        var path:String=Asset.FOLDER+id+".json"
        if FileAccess.file_exists(path):check(DirAccess.remove_absolute(path)==OK,"temporary motion removed")
func run()->void:
    var out:String=""
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty():out=args[0];DirAccess.make_dir_recursive_absolute(out)
    had_config=FileAccess.file_exists(CONFIG)
    if had_config:config_before=FileAccess.get_file_as_bytes(CONFIG)
    var prefix:String="unified_loadout_test_"+str(OS.get_process_id())+"_"
    for i in 3:
        if FileAccess.file_exists(Asset.FOLDER+prefix+str(i)+".json"):
            check(false,"unique test document collision")
            quit(1)
            return
    await open_route(KEY_M)
    var m=current_scene
    check(m.raster!=null,"M native editor")
    var edited:Array=[]
    var defaults:Dictionary={}
    for i in 3:
        defaults[i+1]=Punch.default_doc(Punch.IDS[i])
        m.open_motion(Punch.IDS[i])
        m.document=defaults[i+1].duplicate(true)
        m.document.id=prefix+str(i)
        ids.append(m.document.id)
        if i==0:
            m.document.events[0].t=float(ceili(float(m.document.events[0].t)*60.)+1)/60.
            for k in m.document.keys:k.angles.chest+=8.
        m.save_file()
        var saved:Dictionary=Asset.read(Asset.FOLDER+ids[i]+".json")
        check(Asset.problem(saved).is_empty(),"M saved slot "+str(i+1))
        edited.append(Asset.normalise(saved))
    check(write_config(),"M loadout persisted")
    await open_route(KEY_C)
    var c=current_scene
    c.paused=true
    c.gap=26.
    c.reset()
    check(c.world.training_fallbacks.is_empty(),"all three saved slots accepted")
    for i in 3:check(c.world.training_docs[i+1]==edited[i],"C uses saved document "+str(i+1))
    var baseline=World.new(26.,true,2,true,1,{},false)
    check(baseline.configure_training(defaults),"source baseline accepted")
    c._unhandled_input(key(KEY_7))
    for t in 30:
        c.advance()
        baseline.step({"action":"workshop_combo_1"} if t==0 else {},{})
    check(c.world.contacts.size()==1 and baseline.contacts.size()==1,"single actual contact each")
    var actual:Dictionary={}
    var old:Dictionary={}
    if c.world.contacts.size()==1 and baseline.contacts.size()==1:
        actual=c.world.contacts[0]
        old=baseline.contacts[0]
        check(actual.tick==old.tick+1,"saved marker changes real C contact tick")
        check(actual.point!=old.point,"saved key changes real C strike geometry")
    c.redraw()
    await process_frame
    await RenderingServer.frame_post_draw
    if not out.is_empty():check(root.get_texture().get_image().save_png(out.path_join("C-edited-loadout.png"))==OK,"native viewport")
    # A valid M/T endpoint marker cannot become a valid C strike calendar.
    var invalid:Dictionary=edited[1].duplicate(true)
    invalid.events[0].t=0.
    check(Asset.persist(invalid)==OK,"M-valid endpoint fixture")
    c.reset()
    check(c.world.training_fallbacks.keys()==[2],"only incompatible slot rejected")
    check(c.world.training_docs[1]==edited[0] and c.world.training_docs[3]==edited[2],"unaffected edits preserved")
    check(c.world.training_docs[2]==defaults[2],"source fallback for slot two")
    check(c.hud.text.contains("source fallback for slot(s) [2]"),"visible fallback warning")
    c._unhandled_input(key(KEY_KP_2))
    c.advance()
    check(c.world.actors[1].action=="workshop_combo_2_1","fallback remains playable")
    var replay=World.new(26.,true,2,true,1,{},false)
    replay.restore(c.world.save())
    for t in 25:
        c.advance()
        replay.step({},{})
        check(c.world.save()==replay.save(),"saved loadout rollback")
    cleanup()
    print("WORKSHOP_M_LOADOUT_UI ",JSON.stringify({"failures":failures,"source":old,"edited":actual,"fallback":c.world.training_fallbacks}))
    quit(0 if failures.is_empty() else 1)
