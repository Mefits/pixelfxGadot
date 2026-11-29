extends Node2D
## QA shell around the existing Unified Combat scene. No separate World,
## renderer or combat rules. Probes run against the embedded authoritative world.
const COMBAT=preload("res://lab/unified_010/scene.tscn")
const PREVIEW_SIZE=Vector2i(960,540)
const CAPTURE_DIR="user://lab_captures"
const PROBE_TICKS=24

var viewport:SubViewport
var combat
var pause_button:Button
var live:Label
var result:Label
var capture_busy:bool=false
var last_capture_path:String=""
var replay_result:Dictionary={}
var render_result:Dictionary={}
var status_elapsed:float=0.

func _ready()->void:
    var title:=Label.new()
    title.text="QA & Preview  /  Unified Combat"
    title.position=Vector2(16,10)
    title.add_theme_font_size_override("font_size",22)
    add_child(title)
    var preview:=SubViewportContainer.new()
    preview.position=Vector2(16,48)
    preview.size=Vector2(PREVIEW_SIZE)
    preview.scale=Vector2(.75,.75)
    preview.stretch=false
    preview.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    preview.focus_mode=Control.FOCUS_ALL
    add_child(preview)
    viewport=SubViewport.new()
    viewport.size=PREVIEW_SIZE
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    preview.add_child(viewport)
    combat=COMBAT.instantiate()
    combat.paused=true
    viewport.add_child(combat)
    pause_button=_button("Пуск / пауза",Vector2(752,48),toggle_pause)
    _button("Сброс",Vector2(752,84),reset_preview)
    _button("Шаг +1",Vector2(752,120),step_preview)
    _button("Replay / restore",Vector2(752,156),func():run_replay_probe())
    _button("Render isolation",Vector2(752,192),func():run_render_probe())
    _button("Сохранить PNG",Vector2(752,228),func():await capture_png())
    _button("Назад / Esc",Vector2(752,264),back)
    live=Label.new()
    live.position=Vector2(752,302)
    live.size=Vector2(192,220)
    live.add_theme_font_size_override("font_size",11)
    live.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    add_child(live)
    result=Label.new()
    result.position=Vector2(16,462)
    result.size=Vector2(720,64)
    result.add_theme_font_size_override("font_size",13)
    result.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    result.text="Пауза. Replay проверяет 24 фиксированных тика; PNG сохраняет полный viewport 960×540. Esc — меню."
    add_child(result)
    refresh_status()

func _draw()->void:
    draw_rect(Rect2(0,0,960,540),Color("#111923"))
    draw_rect(Rect2(744,40,208,492),Color("#192634"))
    draw_rect(Rect2(15,47,722,407),Color("#40515d"),false)

func _button(label:String,at:Vector2,action:Callable)->Button:
    var b:=Button.new()
    b.text=label
    b.position=at
    b.size=Vector2(192,32)
    # Avoid consuming combat keyboard controls after a QA button click.
    b.focus_mode=Control.FOCUS_NONE
    add_child(b)
    b.pressed.connect(action)
    return b

func _process(dt:float)->void:
    status_elapsed+=dt
    if status_elapsed>=.2:
        status_elapsed=0.
        refresh_status()

func _mark(value:bool)->String:
    return "OK" if value else "—"

func refresh_status()->void:
    if live==null or not is_instance_valid(combat) or combat.world==null:return
    pause_button.text="Продолжить" if combat.paused else "Пауза"
    var stage=combat.stage
    var original_bundle:bool=ClassDB.class_exists("PixelFXOriginal") and FileAccess.file_exists("res://generated/original_bundle.txt")
    var character=combat.character_vfx_view
    live.text="Tick %d · %s\nCharacterVFX: %s\nStage: %s · Original: %s (%d)\nNative Body %s · Aura %s\nOriginal %s (%s) · Physics %s\nCPU last frame (ms)\nBody %.2f · FX %.2f\nChar P1 %.2f · P2 %.2f\nAura %.2f · Env %.2f\nOriginal %.2f · Events %.2f"%[
        combat.world.tick,"paused" if combat.paused else "60 Hz",
        _mark(combat.character_vfx_active),_mark(stage.environment_enabled),
        _mark(stage.original_enabled and stage.original_available),stage.original_active,
        _mark(ClassDB.class_exists("PixelFXBodyRaster")),_mark(ClassDB.class_exists("PixelFXAuraRaster")),
        _mark(original_bundle),"C++" if stage.original_acceleration_enabled else "JS",_mark(ClassDB.class_exists("MotionPhysics099D")),
        combat.view.body_us/1000.,combat.view.fx_us/1000.,character.fighter_body_us[0]/1000.,character.fighter_body_us[1]/1000.,combat.view.aura_us/1000.,
        stage.environment_us/1000.,stage.original_us/1000.,stage.contacts_us/1000.]
    live.tooltip_text="CharacterVFX ready: "+str(combat.character_vfx_ready)+"\n"+combat.character_vfx_reason+"\nOriginal: "+stage.original_error

func _pause()->void:
    combat.paused=true
    combat.accum=0.

func toggle_pause()->void:
    if capture_busy:return
    combat.paused=not combat.paused
    combat.accum=0.
    refresh_status()

func reset_preview()->void:
    if capture_busy:return
    _pause()
    combat.reset()
    replay_result={}
    render_result={}
    result.text="Сброс: Unified Combat, tick %d."%combat.world.tick
    refresh_status()

func step_preview()->void:
    if capture_busy:return
    _pause()
    combat.advance()
    combat.redraw()
    refresh_status()

func run_replay_probe()->Dictionary:
    if capture_busy:return {}
    _pause()
    var w=combat.world
    var start:PackedByteArray=w.save()
    # The base World deliberately clears transient per-tick events on restore.
    # Preserve the caller's event view as well as the authoritative snapshot.
    var initial_events:Array=w.events.duplicate(true)
    var start_tick:int=w.tick
    var trace:Array=[]
    var expected_states:Array=[]
    var expected_events:Array=[]
    var event_count:int=0
    var contact_count:int=0
    var step_us:int=0
    for i in PROBE_TICKS:
        var pair:Array=[{"edge":512 if i==0 else 0},{"edge":512 if i==0 else 0}]
        trace.append(pair)
        var t:int=Time.get_ticks_usec()
        w.step(pair[0].duplicate(true),pair[1].duplicate(true))
        step_us+=Time.get_ticks_usec()-t
        expected_states.append(w.save())
        expected_events.append(w.events.duplicate(true))
        event_count+=w.events.size()
        for event in w.events:
            if event.get("attack","")=="avatar_fist" and event.get("result","") in ["hit","block","parry"]:
                contact_count+=1
    var progressed:bool=w.tick==start_tick+PROBE_TICKS
    var t0:int=Time.get_ticks_usec()
    w.restore(start)
    w.events=initial_events.duplicate(true)
    var restore_ok:bool=w.save()==start
    var restore_us:int=Time.get_ticks_usec()-t0
    var replay_us:int=0
    var first_mismatch:int=-1
    for i in PROBE_TICKS:
        var pair:Array=trace[i]
        var t:int=Time.get_ticks_usec()
        w.step(pair[0].duplicate(true),pair[1].duplicate(true))
        replay_us+=Time.get_ticks_usec()-t
        if first_mismatch<0 and (w.save()!=expected_states[i] or w.events!=expected_events[i]):
            first_mismatch=i+1
    w.restore(start)
    w.events=initial_events
    var final_restore:bool=w.save()==start and w.events==initial_events
    var deterministic:bool=progressed and restore_ok and final_restore and first_mismatch<0
    var contact_trace_ok:bool=contact_count==2
    replay_result={"ok":deterministic and contact_trace_ok,"deterministic":deterministic,
        "contact_trace_ok":contact_trace_ok,
        "ticks":PROBE_TICKS,"start_tick":start_tick,"first_mismatch":first_mismatch,
        "event_count":event_count,"contact_count":contact_count,"restore_ok":restore_ok and final_restore,
        "snapshot_bytes":start.size(),"step_us":step_us,"restore_us":restore_us,"replay_us":replay_us}
    result.text="Replay %s · determinism %s · %d тиков · событий %d · avatar_fist %d/2 · snapshot %d B\nStep %.2f ms · restore %.2f ms · replay %.2f ms · первое расхождение: %s"%[
        "PASS" if replay_result.ok else "FAIL","OK" if deterministic else "FAIL",PROBE_TICKS,event_count,contact_count,start.size(),
        step_us/1000.,restore_us/1000.,replay_us/1000.,str(first_mismatch) if first_mismatch>=0 else "нет"]
    # No presentation was invoked for speculative replay ticks.
    refresh_status()
    return replay_result

func run_render_probe()->Dictionary:
    if capture_busy:return {}
    _pause()
    var w=combat.world
    var before:PackedByteArray=w.save()
    var events_before:Array=w.events.duplicate(true)
    var t:int=Time.get_ticks_usec()
    combat.redraw()
    var elapsed:int=Time.get_ticks_usec()-t
    var unchanged:bool=w.save()==before and w.events==events_before
    var image_ready:bool=combat.sprite.texture!=null and combat.hud.text!="Native render error"
    if not unchanged:
        w.restore(before)
        w.events=events_before
    render_result={"ok":unchanged and image_ready,"unchanged":unchanged,"image_ready":image_ready,"render_us":elapsed}
    result.text="Render isolation %s · snapshot %d B · CPU redraw %.2f ms"%[
        "PASS" if render_result.ok else "FAIL",before.size(),elapsed/1000.]
    refresh_status()
    return render_result

func capture_png()->String:
    if capture_busy:return ""
    last_capture_path=""
    if DisplayServer.get_name()=="headless":
        result.text="PNG недоступен: нужен графический Godot."
        return ""
    capture_busy=true
    _pause()
    var input_was_enabled:bool=combat.is_processing_unhandled_input()
    combat.set_process_unhandled_input(false)
    # Wait for the actual embedded viewport (including StageFX) to draw,
    # rather than saving the character-only CPU texture.
    await get_tree().process_frame
    await RenderingServer.frame_post_draw
    var im:Image=viewport.get_texture().get_image()
    if im==null or im.is_empty() or im.get_size()!=PREVIEW_SIZE:
        result.text="PNG: viewport не готов или неверный размер."
    else:
        var directory:String=ProjectSettings.globalize_path(CAPTURE_DIR)
        var err:Error=OK
        if not DirAccess.dir_exists_absolute(directory):
            err=DirAccess.make_dir_recursive_absolute(directory)
        if err==OK:
            var stamp:String=str(int(Time.get_unix_time_from_system()))+"-"+str(Time.get_ticks_usec())
            var path:String=CAPTURE_DIR.path_join("unified-%d-%s.png"%[combat.world.tick,stamp])
            err=im.save_png(path)
            if err==OK:last_capture_path=path
        result.text="PNG: "+last_capture_path if err==OK else "Ошибка PNG: "+error_string(err)
    combat.set_process_unhandled_input(input_was_enabled)
    capture_busy=false
    refresh_status()
    return last_capture_path

func back()->void:
    if not capture_busy:get_tree().change_scene_to_file("res://lab/main.tscn")

func _input(e:InputEvent)->void:
    if e is InputEventKey and e.pressed and not e.echo and (e.physical_keycode==KEY_ESCAPE or e.keycode==KEY_ESCAPE):
        get_viewport().set_input_as_handled()
        back()
