extends SceneTree
const CAT=preload("res://addons/creature/catalog.gd")
const MAIN=preload("res://lab/main.tscn")
var failures: int=0
func _initialize() -> void:call_deferred("_run")
func check(ok: bool,msg: String) -> void:
    if not ok:failures+=1;push_error(msg)
func _run() -> void:
    root.size=Vector2i(960,540)
    var menu=MAIN.instantiate()
    root.add_child(menu)
    await process_frame
    await process_frame
    var expected:Dictionary={
        "N":"character_lab/scene","U":"pose_workshop","M":"authoring/editor",
        "B":"unified_010/scene","C":"unified_010/scene",
        "V":"vfx_workshop","Y":"vfx_workshop","J":"original_catalog",
        "R":"aura_study_003/scene","X":"character_vfx/scene",
        "E":"environment/lighting_demo","Q":"qa_preview/scene","A":"atlas_lab",
        "T":"walk_studio","P":"motionphysics_studio","H":"hybrid_studio",
        "I":"physics_lab","L":"live_lightning","D":"crit_hit","Z":"unified_010/ability_entry"
    }
    check(menu.routes.size()==expected.size() and menu.buttons.size()==6,"Six primary modules and all additional routes available")
    var primary:Array[String]=[]
    for button in menu.buttons:primary.append(button.text.get_slice(" ",0))
    check(primary==["N","M","B","V","E","Q"],"Six primary modules in order; Atlas is an additional tool")
    for key in expected:
        var route:String="res://lab/"+expected[key]+".tscn"
        check(menu.routes.get(key)==route,"Correct route "+key)
        check(ResourceLoader.exists(route,"PackedScene"),"Scene exists "+route)
    for button in menu.buttons:check(button.get_global_rect().end.x<=960 and button.get_global_rect().end.y<=485,"Menu button fits")
    check(menu.get_child_count()==1 and menu.preview==null,"No simulation or pool at startup")
    check(menu.entries.size()>=37,"Unified catalogue populated")
    for e in CAT.builtins():check(CAT.valid(e),"Builtin template valid: "+str(e.id))
    menu.category.select(1)
    menu.search.text="шлейф"
    menu._filter()
    check(menu.filtered.size()>=1,"Category and search")
    if not menu.filtered.is_empty():
        menu.catalog_list.select(0)
        menu._select_entry(0)
        check(is_instance_valid(menu.preview),"Lazy preview on selection")
    menu.search.text=""
    menu.category.select(0)
    menu._filter()
    check(menu.preview==null,"Preview released on filter")
    var builtin:Dictionary=CAT.builtins()[0]
    var copy:Dictionary=CAT.save_copy(builtin)
    check(not copy.is_empty() and copy.id!=builtin.id and copy.source=="library","Independent copy")
    if not copy.is_empty():
        var path:String=CAT.FOLDER.path_join(copy.id+".json")
        check(CAT.valid(CAT.read_entry(path)),"Copy roundtrip")
        var edited:Dictionary=copy.payload.duplicate(true)
        edited.name="Test edit"
        var saved:Dictionary=CAT.save_draft(copy,edited,edited.name)
        check(saved.id==copy.id and builtin.payload.name!=edited.name,"Only copy updated")
        var renamed:Dictionary=CAT.rename_copy(copy.id,"Test renamed")
        check(renamed.id==copy.id and renamed.payload.name=="Test renamed","Rename only own copy")
        check(CAT.rename_copy(builtin.id,"Forbidden").is_empty(),"Builtins protected")
        check(CAT.trash_copy(builtin.id)!=OK,"Cannot trash builtin")
        menu._show_saved(copy.id)
        check(menu._selected_entry().id==copy.id and menu.scope.selected==1,"New copy visible immediately")
        menu.view_state.toggle(copy.id)
        menu.scope.select(2)
        menu._filter()
        check(menu.filtered.any(func(e):return e.id==copy.id),"Favorite filter")
        menu.view_state.opened(copy.id)
        menu.scope.select(3)
        menu._filter()
        check(menu.filtered[0].id==copy.id,"Recent first")
        check(CAT.trash_copy(copy.id)==OK and not FileAccess.file_exists(path),"Recoverable trash move")
        menu.scope.select(4)
        menu._filter()
        check(menu.filtered.any(func(e):return e.id==copy.id and e.source=="trash"),"Trash filter")
        check(CAT.restore_copy(copy.id)==OK and FileAccess.file_exists(path),"Restore copy")
        check(CAT.read_entry(path).name=="Test renamed","Restore preserves data")
        DirAccess.remove_absolute(path)
        menu.view_state.remove(copy.id)
        menu.scope.select(0)
        menu._reload()
    set_meta(CAT.HANDOFF,builtin)
    check(not CAT.consume(self,"vfx").is_empty() and not has_meta(CAT.HANDOFF),"One-shot handoff")
    var user_args:PackedStringArray=OS.get_cmdline_user_args()
    var dir:String=user_args[0] if not user_args.is_empty() else ProjectSettings.globalize_path("res://../reports")
    DirAccess.make_dir_recursive_absolute(dir)
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(dir.path_join("launcher.png"))==OK,"Launcher capture")
    root.remove_child(menu)
    menu.queue_free()
    change_scene_to_file("res://lab/main.tscn")
    await process_frame
    await process_frame
    var russian_key:=InputEventKey.new()
    russian_key.keycode=0x43D
    russian_key.physical_keycode=KEY_Y
    russian_key.pressed=true
    current_scene._unhandled_input(russian_key)
    await process_frame
    await process_frame
    check(current_scene.scene_file_path=="res://lab/vfx_workshop.tscn","Launch VFX using physical Y on Russian layout")
    change_scene_to_file("res://lab/main.tscn")
    await process_frame
    await process_frame
    check(current_scene.scene_file_path=="res://lab/main.tscn","Return to menu")
    # Exercise the actual physical-key route and the real embedded renderer.
    var qa_key:=InputEventKey.new()
    qa_key.physical_keycode=KEY_Q
    qa_key.pressed=true
    current_scene._unhandled_input(qa_key)
    await process_frame
    await process_frame
    check(current_scene.scene_file_path=="res://lab/qa_preview/scene.tscn","Q opens QA & Preview")
    if current_scene.scene_file_path=="res://lab/qa_preview/scene.tscn":
        var qa=current_scene
        check(qa.viewport.size==Vector2i(960,540) and qa.combat.get_parent()==qa.viewport,"QA owns the fixed-size embedded viewport")
        check(qa.combat.scene_file_path=="res://lab/unified_010/scene.tscn","QA uses the actual Unified Combat scene")
        check(qa.combat.paused and qa.combat.character_vfx_ready and qa.combat.sprite.texture!=null,"QA opens paused with native Combat preview")
        qa.toggle_pause()
        check(not qa.combat.paused,"QA resume")
        qa.toggle_pause()
        check(qa.combat.paused,"QA pause")
        var initial_tick:int=qa.combat.world.tick
        qa.step_preview()
        check(qa.combat.world.tick==initial_tick+1,"QA steps the existing authoritative world")
        qa.reset_preview()
        check(qa.combat.world.tick==initial_tick and qa.combat.paused,"QA reset restores the initial tick")
        var snapshot:PackedByteArray=qa.combat.world.save()
        var events:Array=qa.combat.world.events.duplicate(true)
        var replay:Dictionary=qa.run_replay_probe()
        check(replay.get("ok",false) and replay.get("restore_ok",false) and replay.get("ticks",0)==24 and replay.get("contact_count",0)==2,"QA replay compares a real two-fighter contact trace")
        check(qa.combat.world.save()==snapshot and qa.combat.world.events==events,"QA replay restores the original preview state and events")
        var render:Dictionary=qa.run_render_probe()
        check(render.get("ok",false) and render.get("unchanged",false) and qa.combat.world.save()==snapshot,"QA real render leaves authoritative snapshot unchanged")
        var png:String=await qa.capture_png()
        check(png.begins_with("user://lab_captures/") and FileAccess.file_exists(png),"QA writes actual user capture")
        await RenderingServer.frame_post_draw
        var qa_window:Image=root.get_texture().get_image()
        check(qa_window!=null and not qa_window.is_empty() and qa_window.get_size()==Vector2i(960,540),"QA full-window capture dimensions")
        if qa_window!=null and not qa_window.is_empty():
            check(qa_window.save_png(dir.path_join("qa-window.png"))==OK,"QA full-window artifact")
        if not png.is_empty() and FileAccess.file_exists(png):
            var captured:=Image.load_from_file(png)
            check(captured!=null and not captured.is_empty() and captured.get_size()==Vector2i(960,540),"QA viewport PNG dimensions")
            if captured!=null and not captured.is_empty():
                var first:Color=captured.get_pixel(0,0)
                var varied:bool=false
                for y in range(0,captured.get_height(),16):
                    for x in range(0,captured.get_width(),16):
                        if captured.get_pixel(x,y)!=first:varied=true;break
                    if varied:break
                check(varied,"QA capture contains rendered content")
                check(captured.save_png(dir.path_join("qa-preview.png"))==OK,"QA viewport artifact")
        check(qa.combat.world.save()==snapshot,"QA capture does not advance the paused world")
        qa.back()
    else:
        change_scene_to_file("res://lab/main.tscn")
    await process_frame
    await process_frame
    check(current_scene.scene_file_path=="res://lab/main.tscn","QA Back returns to main menu")
    var native_key:=InputEventKey.new()
    native_key.physical_keycode=KEY_D
    native_key.pressed=true
    current_scene._unhandled_input(native_key)
    await process_frame
    await process_frame
    check(current_scene.scene_file_path=="res://lab/crit_hit.tscn","D opens Native PixelFX")
    if current_scene.scene_file_path=="res://lab/crit_hit.tscn":
        var native=current_scene
        check(native.effect_ids.size()==7 and native.picker.item_count==7,"All seven Native effects exposed")
        check(native.cpp,"Native preview uses integrated C++ backend")
        for i in range(native.effect_ids.size()):
            native.picker.select(i)
            native.picker.item_selected.emit(i)
            native.paused=true
            native.fx.update(float(native.meta["duration"])*0.25)
            native._process(0.0)
            var painter=native.surface.painter
            var size:Vector2i=native.meta["size"]
            check(native.selected==native.effect_ids[i] and painter.width==size.x and painter.height==size.y,"Native selection/resizing "+native.selected)
            var visible:bool=false
            for pixel in painter.color:
                if pixel!=0:visible=true;break
            if not visible:
                for pixel in painter.light:
                    if pixel!=0:visible=true;break
            check(visible,"Native effect draws actual pixels "+native.selected)
            await RenderingServer.frame_post_draw
            check(root.get_texture().get_image().save_png(dir.path_join("native-"+native.selected.replace("/","-")+".png"))==OK,"Native preview capture "+native.selected)
        var backend_key:=InputEventKey.new()
        backend_key.physical_keycode=KEY_A
        backend_key.pressed=true
        native._unhandled_input(backend_key)
        check(not native.cpp,"Native backend can select scalar")
        native._unhandled_input(backend_key)
        check(native.cpp,"Native backend can restore C++")
        var escape_key:=InputEventKey.new()
        escape_key.physical_keycode=KEY_ESCAPE
        escape_key.pressed=true
        native._unhandled_input(escape_key)
    else:
        change_scene_to_file("res://lab/main.tscn")
    await process_frame
    await process_frame
    check(current_scene.scene_file_path=="res://lab/main.tscn","Native Escape returns to main menu")
    var aura_key:=InputEventKey.new()
    aura_key.physical_keycode=KEY_Z
    aura_key.pressed=true
    current_scene._unhandled_input(aura_key)
    await process_frame
    await process_frame
    check(current_scene.scene_file_path=="res://lab/unified_010/ability_entry.tscn","Z opens integrated Aura + Ability 0.28")
    if current_scene.scene_file_path=="res://lab/unified_010/ability_entry.tscn":
        var aura=current_scene
        check(aura.ability_mode and aura.world.has_method("save") and aura.world.has_method("step"),"Aura 0.28 uses the existing Unified world")
        check(aura.view.presenter.bank.size()>=19 and aura.view.presenter.compositor!=null,"Aura and ability VFX roles use Native PixelFX")
        var manual_key:=InputEventKey.new()
        manual_key.physical_keycode=KEY_M
        manual_key.pressed=true
        aura._unhandled_input(manual_key)
        check(aura.manual_ability_mode,"M enables manual ability mode")
        var select_key:=InputEventKey.new()
        select_key.physical_keycode=KEY_3
        select_key.pressed=true
        aura._unhandled_input(select_key)
        check(aura.selected_ability[0]=="impact_dash","1–7 selects P1 ability")
        var select_p2:=InputEventKey.new()
        select_p2.physical_keycode=KEY_5
        select_p2.shift_pressed=true
        select_p2.pressed=true
        aura._unhandled_input(select_p2)
        check(aura.selected_ability[1]=="beam_lance","Shift+1–7 selects P2 ability")
        var vfx_key:=InputEventKey.new()
        vfx_key.physical_keycode=KEY_V
        vfx_key.pressed=true
        aura._unhandled_input(vfx_key)
        check(not aura.view.ability_vfx_enabled,"V toggles ability VFX")
        var reaction_key:=InputEventKey.new()
        reaction_key.physical_keycode=KEY_B
        reaction_key.pressed=true
        aura._unhandled_input(reaction_key)
        check(not aura.view.ability_reaction_enabled,"B toggles Impact Landing")
        var aura_escape:=InputEventKey.new()
        aura_escape.physical_keycode=KEY_ESCAPE
        aura_escape.pressed=true
        aura._unhandled_input(aura_escape)
    else:
        change_scene_to_file("res://lab/main.tscn")
    await process_frame
    await process_frame
    check(current_scene.scene_file_path=="res://lab/main.tscn","Aura + Ability Escape returns to main menu")
    var atlas_key:=InputEventKey.new()
    atlas_key.physical_keycode=KEY_A
    atlas_key.pressed=true
    current_scene._unhandled_input(atlas_key)
    await process_frame
    await process_frame
    check(current_scene.scene_file_path=="res://lab/atlas_lab.tscn","A still opens Atlas Lab")
    change_scene_to_file("res://lab/main.tscn")
    await process_frame
    await process_frame
    for kind in CAT.KINDS:
        var entry:Dictionary={}
        for candidate in CAT.builtins():
            if candidate.kind==kind:entry=candidate;break
        set_meta(CAT.HANDOFF,entry)
        change_scene_to_file("res://lab/"+CAT.route(entry)+".tscn")
        await process_frame
        await process_frame
        check(not has_meta(CAT.HANDOFF) and current_scene.catalog_entry.id==entry.id,"Editor receives catalogue template: "+kind)
        if kind=="animation":check(current_scene.name_id==entry.payload.slot and current_scene.clip_select.disabled,"Isolated animation slot")
        if kind=="vfx":check(current_scene.preset.name==entry.payload.name,"Selected VFX opened")
        if kind=="ability":check(current_scene.ability_profile.name==entry.payload.name,"Selected ability opened")
        if kind=="creature":check(current_scene.creature.tail_count==entry.payload.tail,"Selected creature configuration opened")
        change_scene_to_file("res://lab/main.tscn")
        await process_frame
        await process_frame
    print("Launcher graphical failures: ",failures)
    quit(0 if failures==0 else 1)
