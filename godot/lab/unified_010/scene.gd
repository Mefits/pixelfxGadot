extends Node2D
const World=preload("res://lab/unified_motion/spatial_world.gd")
const View=preload("res://lab/unified_010/view.gd")
var world
var authored:Dictionary={}
var authored_source:String="standard"
var authored_status:String=""
const Asset=preload("res://lab/authoring/asset.gd")
const Diagnostic=preload("res://lab/combat_study_009/view.gd")
var diagnostic_view=Diagnostic.new()
var view=View.new()
var sprite:Sprite2D
var hud:Label
var hint:Label
var pending:Array=[0,0]
const CommandMap=preload("res://lab/combat_study_006/control.gd")
var paused:bool=false
var accum:float=0.
var gap:float=52.
var profile:int=2
var tempo:int=2
var arsenal:bool=true
var knockdown:bool=false
var spatial:bool=false
const SharedConfig=preload("res://lab/unified_motion/workshop_config.gd")
const Polish=preload("res://lab/jump_polish_panel.gd")
const AttackPolish=preload("res://lab/attack_polish_panel.gd")
var polish
var attack_polish
var kick_trace:Array=[]
var previous_kick_trace:Array=[]
var kick_serial:int=-1
var kick_repeat:bool=false
var kick_repeat_age:int=0
var kick_impact:Vector2=Vector2.INF
var trace_overlay:Node2D
var trajectory:Array=[]
var playback_speed:float=1.
var forced_direction:int=2
var last_jump:int=0
var measured_peak:float=0.
const Policy=preload("res://lab/combat_study_002/policy.gd")
var last_result:String=""
const Bot=preload("res://lab/combat_study_009/bot.gd")
const OldBot=preload("res://lab/combat_study_006/bot.gd")
var bot_enabled:bool=false
var bot_style:int=2
var demo:bool=false
var history:Array=[]

func _ready()->void:
    sprite=Sprite2D.new()
    sprite.centered=false
    view.extended=true
    sprite.scale=Vector2.ONE*(360./420.)
    sprite.position=Vector2((960.-792.*sprite.scale.x)*.5,98.)
    sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    add_child(sprite)
    hud=Label.new()
    hud.position=Vector2(16,7)
    hud.add_theme_font_size_override("font_size",14)
    add_child(hud)
    hint=Label.new()
    hint.position=Vector2(16,463)
    hint.add_theme_font_size_override("font_size",12)
    hint.text="P1 A/D Space F/G/H Shift W Q S | T/Y/J E fist | C/V original K/L | 3/4 spatial\nP2 arrows Enter K/L/O Ctrl U | I/P/; M fist | , / original K/L | 5/6 spatial | B bot | F2 style | N demo\nM/T combo: P1 7/8/9 · P2 numpad 1/2/3 | low: 0 / numpad 0 (F10) | 1/2 arsenal | X/Z FX | . step | R reset | +/- gap | Esc\nF3 jump | F4 kicks | F8 pause | F9 M jab | F10 down | F11 spatial | M edits: save, return to C"
    add_child(hint)
    trace_overlay=Node2D.new()
    trace_overlay.z_index=1
    trace_overlay.draw.connect(draw_trajectory)
    add_child(trace_overlay)
    polish=Polish.new()
    polish.scale=Vector2.ONE*.50
    polish.position=Vector2(8,96)
    polish.z_index=20
    add_child(polish)
    polish.step_button.text="Кадр +1 (.)"
    SharedConfig.bind_jump(polish)
    polish.jump_requested.connect(panel_jump)
    polish.pause_requested.connect(func():paused=not paused;redraw())
    polish.step_requested.connect(func():paused=true;advance();redraw())
    polish.speed_changed.connect(func(v):playback_speed=v;accum=0.)
    polish.trace_changed.connect(trace_overlay.queue_redraw)
    polish.hide()
    attack_polish=AttackPolish.new()
    attack_polish.scale=Vector2.ONE*.45
    attack_polish.position=Vector2(8,96)
    attack_polish.z_index=20
    add_child(attack_polish)
    attack_polish.step_button.text="Кадр (.)"
    SharedConfig.bind_attacks(attack_polish)
    attack_polish.attack_requested.connect(panel_kick)
    attack_polish.pause_requested.connect(func():paused=not paused;redraw())
    attack_polish.step_requested.connect(func():paused=true;advance();redraw())
    attack_polish.speed_changed.connect(func(v):playback_speed=v;accum=0.;polish.speed_choice.select(attack_polish.speed_choice.selected))
    polish.speed_changed.connect(attack_polish.sync_speed)
    attack_polish.trace_changed.connect(trace_overlay.queue_redraw)
    attack_polish.repeat_changed.connect(func(on):kick_repeat=on;kick_repeat_age=0)
    attack_polish.hide()
    reset()

func _draw()->void:
    draw_rect(Rect2(0,0,960,540),Color("#111923"))
    if sprite!=null:
        draw_rect(Rect2(sprite.position-Vector2.ONE,Vector2(792,420)*sprite.scale+Vector2.ONE*2.),Color("#40515d"),false,1.)

func reset()->void:
    world=World.new(gap,true,profile,arsenal,1,authored,knockdown,polish.settings(),[{},{}],true,spatial)
    world.configure_workshop_attacks(attack_polish.profiles)
    kick_trace=[]
    previous_kick_trace=[]
    kick_serial=-1
    kick_impact=Vector2.INF
    trajectory=[]
    last_jump=0
    measured_peak=0.
    forced_direction=2
    view.reset()
    pending=[0,0]
    accum=0.
    last_result=""
    history=[]
    redraw()

func advance()->void:
    var a:Dictionary={"edge":pending[0],"forward":Input.is_physical_key_pressed(KEY_D),"back":Input.is_physical_key_pressed(KEY_A),"guard":Input.is_physical_key_pressed(KEY_S),"modifier":Input.is_physical_key_pressed(KEY_SHIFT)}
    var b:Dictionary={"edge":pending[1],"forward":Input.is_physical_key_pressed(KEY_LEFT),"back":Input.is_physical_key_pressed(KEY_RIGHT),"guard":Input.is_physical_key_pressed(KEY_DOWN),"modifier":Input.is_physical_key_pressed(KEY_CTRL)}
    if forced_direction!=2:
        a.forward=forced_direction>0
        a.back=forced_direction<0
        forced_direction=2
    for c in [a,b]:
        if c.edge in [4096,8192,131072]:
            var edge:int=c.edge
            c.erase("edge")
            c.action="ground_strike" if edge==131072 else ("spatial_g20" if edge==4096 else "spatial_hook")
    pending=[0,0]
    world.configure_workshop(polish.settings())
    world.configure_workshop_attacks(attack_polish.profiles)
    if kick_repeat and attack_polish.visible and not demo and not paused and world.actors[0].remaining==0 and world.actors[0].stun==0 and not world.airborne(0):
        kick_repeat_age+=1
        if kick_repeat_age>=roundi(float(attack_polish.repeat_delay.value)*60.) and int(a.get("edge",-1))==0:
            a.edge=1024 if attack_polish.index==0 else 2048
            kick_repeat_age=0
    else:kick_repeat_age=0
    history.append(Bot.observe(world))
    var obs:Dictionary=history[maxi(0,history.size()-7)]
    if demo:a=Bot.command(obs,0,0,world.tick) if arsenal else OldBot.command(obs,0,0,world.tick)
    if bot_enabled or demo:b=Bot.command(obs,1,bot_style,world.tick) if arsenal else OldBot.command(obs,1,bot_style,world.tick)
    if history.size()>7:history.pop_front()
    world.step(a,b)
    if not world.kick_active[0].is_empty():
        var k:Dictionary=world.kick_active[0]
        var serial:int=world.players[0].serial
        if serial!=kick_serial:
            previous_kick_trace=kick_trace.duplicate()
            kick_trace=[]
            kick_impact=Vector2.INF
            kick_serial=serial
        if world.freeze==0 or kick_trace.is_empty():
            kick_trace.append(world.tip(0,k.anchor))
    for e in world.events:
        if e.attacker==0 and world.is_workshop_kick(e.attack):kick_impact=e.point
    var j=world.jumps[0]
    if j.state!=0 and last_jump==0:
        trajectory=[]
        measured_peak=0.
    if j.state!=0 or last_jump!=0:
        trajectory.append(Vector2(world.root_x(0),float(world.actors[0].y)))
        measured_peak=maxf(measured_peak,j.altitude)
    last_jump=j.state
    view.update_motion_fx(world)
    for e in world.events:last_result="%s %s %s"%[e.attacker+1,e.attack,e.result]

func redraw()->void:
    hint.visible=not polish.visible and not attack_polish.visible
    # Reserve a real side column while an editor is open, rather than
    # drawing controls over the arena and hiding the fighter near its edge.
    sprite.position.x=140. if hint.visible else 230.
    queue_redraw()
    var im:Image=view.render(world)
    if im==null:
        hud.text="Native render error"
        return
    if sprite.texture==null:sprite.texture=ImageTexture.create_from_image(im)
    else:sprite.texture.update(im)
    var data:Dictionary=diagnostic_view.hud(world)
    var a:Dictionary=data.sides[0]
    var b:Dictionary=data.sides[1]
    hud.text="UNIFIED 0.10e candidate | %s | tick %d | gap %.1f | freeze %d\nP1 %d HP %s %s %d | P2 %d HP %s %s %d\n%s | bot %s style %d | demo %s"%[("Abilities ON" if arsenal else "Abilities OFF") + (" | FX ON" if view.enabled else " | FX OFF"),world.tick,data.gap,data.freeze,a.hp,a.action,a.phase,a.left,b.hp,b.action,b.phase,b.left,last_result,str(bot_enabled),bot_style,str(demo)]
    hud.text+=" | Jab: "+authored_source+" | Smear: "+str(view.stylized)
    hud.text+=" | Spatial: "+("EXP" if spatial else "OFF")
    if knockdown:hud.text+="\nDOWN (torso geometry): "+world.presentation_phase(0)+" / "+world.presentation_phase(1)
    if not authored_status.is_empty():hud.text+=" | "+authored_status
    if not world.training_fallbacks.is_empty():
        hud.text+="\nM combo: source fallback for slot(s) "+str(world.training_fallbacks.keys())+" (marker outside C calendar)"
    var j=world.jumps[0]
    polish.set_status(paused,j.state==0 and world.actors[0].stun==0 and not world.airborne(0) and world.actors[0].remaining==0,"P1 · %s · высота %.1f · пик %.1f"%[["Земля","Подготовка","Полёт"][j.state],j.altitude,measured_peak],j.can_second())
    polish.pause_button.text="Продолжить" if paused else "Пауза (F8)"
    attack_polish.pause_button.text="Продолжить" if paused else "Пауза"
    attack_polish.launch.disabled=world.actors[0].remaining>0 or world.actors[0].stun>0 or world.airborne(0)
    var k:Dictionary=world.kick_active[0]
    attack_polish.stats.text="P1 · "+last_result
    if not k.is_empty():
        attack_polish.stats.text+="\n%s · %d/%d · маркер %d\n%s"%[k.frames[k.age].phase,k.age,k.frames.size()-1,k.marker,k.anchor]
    else:attack_polish.stats.text+="\nТраектория: %d кадров"%kick_trace.size()
    trace_overlay.queue_redraw()

func panel_jump(direction:int)->void:
    pending[0]=256
    forced_direction=direction
    if paused:advance();redraw()

func panel_kick(index:int)->void:
    kick_repeat=false
    attack_polish.sync_repeat(false)
    pending[0]=1024 if index==0 else 2048
    if paused:advance();redraw()

func draw_trajectory()->void:
    if polish==null:return
    if attack_polish!=null and attack_polish.visible:
        for t in [0,1]:
            if (t==0 and not attack_polish.trace_box.button_pressed) or (t==1 and not attack_polish.previous_trace_box.button_pressed):continue
            var line:=PackedVector2Array()
            for p in (kick_trace if t==0 else previous_kick_trace):line.append(sprite.position+(Vector2(p)+view.offset())*float(view.density)*sprite.scale.x)
            if line.size()>1:trace_overlay.draw_polyline(line,Color("#7cdbbf" if t==0 else "#efac67"),1.5,true)
        if kick_impact.is_finite() and attack_polish.trace_box.button_pressed:trace_overlay.draw_circle(sprite.position+(kick_impact+view.offset())*float(view.density)*sprite.scale.x,3.,Color("#ffdc83"))
    if not polish.visible or not polish.trace_box.button_pressed:return
    var points:=PackedVector2Array()
    for p in trajectory:points.append(sprite.position+(Vector2(p)+view.offset())*float(view.density)*sprite.scale.x)
    if points.size()>1:trace_overlay.draw_polyline(points,Color("#7cdbbf"),1.5,true)
    for i in range(0,points.size(),6):trace_overlay.draw_circle(points[i],2.,Color("#7cdbbf"))

func _process(dt:float)->void:
    if paused:return
    accum+=minf(dt,.1)*playback_speed
    var changed:bool=false
    while accum>=1./60.:
        advance()
        accum-=1./60.
        changed=true
    if changed:redraw()

func _unhandled_input(e:InputEvent)->void:
    if not e is InputEventKey or not e.pressed or e.echo:return
    match e.physical_keycode:
        KEY_1:arsenal=false;reset()
        KEY_2:arsenal=true;reset()
        KEY_B:bot_enabled=not bot_enabled;demo=false
        KEY_F2:bot_style=(bot_style+1)%3
        KEY_3:pending[0]=4096
        KEY_4:pending[0]=8192
        KEY_5:pending[1]=4096
        KEY_6:pending[1]=8192
        KEY_7:pending[0]=16384
        KEY_8:pending[0]=32768
        KEY_9:pending[0]=65536
        KEY_KP_1:pending[1]=16384
        KEY_KP_2:pending[1]=32768
        KEY_KP_3:pending[1]=65536
        KEY_0:pending[0]=131072
        KEY_KP_0:pending[1]=131072
        KEY_C:pending[0]=1024
        KEY_V:pending[0]=2048
        KEY_COMMA:pending[1]=1024
        KEY_SLASH:pending[1]=2048
        KEY_N:demo=not demo;reset()
        KEY_F:pending[0]=int(pending[0])|CommandMap.LIGHT
        KEY_G:pending[0]=int(pending[0])|CommandMap.HEAVY
        KEY_H:pending[0]=int(pending[0])|CommandMap.SKILL
        KEY_W:pending[0]=int(pending[0])|CommandMap.MOBILITY
        KEY_Q:pending[0]=int(pending[0])|CommandMap.DEFENSE
        KEY_K:pending[1]=int(pending[1])|CommandMap.LIGHT
        KEY_L:pending[1]=int(pending[1])|CommandMap.HEAVY
        KEY_O:pending[1]=int(pending[1])|CommandMap.SKILL
        KEY_UP:pending[1]=int(pending[1])|CommandMap.MOBILITY
        KEY_U:pending[1]=int(pending[1])|CommandMap.DEFENSE
        KEY_SPACE:pending[0]=int(pending[0])|256
        KEY_ENTER:pending[1]=int(pending[1])|256
        KEY_E:pending[0]=int(pending[0])|512
        KEY_M:pending[1]=int(pending[1])|512
        KEY_X:view.enabled=not view.enabled;redraw()
        KEY_F3:polish.visible=not polish.visible;attack_polish.hide();redraw()
        KEY_F4:attack_polish.visible=not attack_polish.visible;polish.hide();redraw()
        KEY_F8:paused=not paused;redraw()
        KEY_F9:toggle_authoring()
        KEY_F10:knockdown=not knockdown;reset()
        KEY_F11:spatial=not spatial;reset()
        KEY_Z:view.stylized=not view.stylized;redraw()
        KEY_PERIOD:
            if paused:advance();redraw()
        KEY_T:pending[0]=int(pending[0])|32
        KEY_Y:pending[0]=int(pending[0])|64
        KEY_J:pending[0]=int(pending[0])|128
        KEY_I:pending[1]=int(pending[1])|32
        KEY_P:pending[1]=int(pending[1])|64
        KEY_SEMICOLON:pending[1]=int(pending[1])|128
        KEY_R:reset()
        KEY_EQUAL:gap=clampf(gap+2.,16.,90.);reset()
        KEY_MINUS:gap=clampf(gap-2.,16.,90.);reset()
        KEY_ESCAPE:get_tree().change_scene_to_file("res://lab/main.tscn")

func _notification(what:int)->void:
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
        pending=[0,0]
        paused=true

func toggle_authoring()->void:
    if not authored.is_empty():
        authored={}
        authored_source="standard"
        authored_status=""
        reset()
        return
    var path:String=Asset.FOLDER+"jab.json"
    if not FileAccess.file_exists(path):path=Asset.DIR+"jab.json"
    var doc:Dictionary=Asset.read(path)
    var problem:String=World.document_problem(doc)
    if not problem.is_empty():
        authored_status="M jab rejected: "+problem
        redraw()
        return
    authored=doc
    authored_source="M user" if path.begins_with("user://") else "M source"
    authored_status=""
    reset()
