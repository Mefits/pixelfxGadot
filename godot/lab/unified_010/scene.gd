extends Node2D
@export var ability_mode:bool=false
const World=preload("res://lab/unified_motion/spatial_world.gd")
const View=preload("res://lab/unified_010/view.gd")
const StageFX=preload("res://lab/unified_010/stage_fx.gd")
const AbilityProfiles=preload("res://lab/ability_study_001/profiles.gd")
const CharacterFxProfile=preload("res://lab/character_vfx/profile.gd")
var world
var authored:Dictionary={}
var authored_source:String="standard"
var authored_status:String=""
const Asset=preload("res://lab/authoring/asset.gd")
const Diagnostic=preload("res://lab/combat_study_009/view.gd")
var diagnostic_view=Diagnostic.new()
var view=View.new()
var character_vfx_view=view.character_view
var character_vfx_ready:bool=false
var character_vfx_enabled:bool=true
var character_vfx_active:bool=false
var character_vfx_reason:String=""
var stage=StageFX.new()
var stage_enabled:bool=true
var original_enabled:bool=true
var sprite:Sprite2D
var hud:Label
var hint:Label
var pending:Array=[0,0]
var pending_ability:Array=[false,false]
var manual_ability_mode:bool=false
var selected_ability:Array=["energy_bolt","energy_bolt"]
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
var diagnostics:bool=false

func _ready()->void:
    sprite=Sprite2D.new()
    sprite.centered=false
    view.extended=true
    view.composer_fist_enabled=ability_mode
    stage.composer_fist_enabled=ability_mode
    sprite.scale=Vector2.ONE*(360./420.)
    sprite.position=Vector2((960.-792.*sprite.scale.x)*.5,98.)
    sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    add_child(sprite)
    stage.setup(self,sprite)
    stage.set_environment_enabled(stage_enabled)
    if original_enabled:stage.set_original_enabled(true)
    view.character_enabled=true
    character_vfx_ready=character_vfx_view.setup()
    view.character_ready=character_vfx_ready
    hud=Label.new()
    hud.position=Vector2(16,7)
    hud.add_theme_font_size_override("font_size",14)
    add_child(hud)
    hint=Label.new()
    hint.position=Vector2(16,463)
    hint.add_theme_font_size_override("font_size",12)
    hint.text="M ручные способности · 1–7 выбор P1 · Shift+1–7 P2 · Space/Enter запуск · W/↑ прыжок · G блок P2 · V VFX · B реакция · -/= дистанция · R сброс · Esc" if ability_mode else "F12 Character FX · F5 фон · F6 PixelFX Original · F1 диагностика · F3/F4 настройка · F8 пауза · R сброс · Esc"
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
    if hint!=null and hint.visible and not diagnostics and ability_mode:
        draw_control_panel(8.,128.,"P1 · ABILITY",[
            ["MOVE",["A","D"]],["JUMP",["W"]],["BLOCK",["S"]],["SELECT",["1–7"]],
            ["CAST",["Space"]],["MODE",["M"]],["VFX",["V"]],["REACTION",["B"]],["RESET",["R"]]
        ],["MANUAL: "+("ON" if manual_ability_mode else "OFF"),"G = P2 BLOCK · -/= GAP"])
        draw_control_panel(828.,128.,"P2 · ABILITY",[
            ["MOVE",["←","→"]],["JUMP",["↑"]],["BLOCK",["↓","G"]],["SELECT",["Shift+1–7"]],
            ["CAST",["Enter"]],["MODE",["M"]],["VFX",["V"]],["REACTION",["B"]],["RESET",["R"]]
        ],["SAME WORLD / SAME RESOLVER","ESC = MAIN MENU"])
    elif hint!=null and hint.visible and not diagnostics:
        draw_control_panel(8.,128.,"P1 · PLAYER",[
            ["MOVE",["A","D"]],["RUN",["Shift"]],["JUMP",["Space"]],["BLOCK",["S"]],
            ["LIGHT",["F"]],["HEAVY",["G"]],["SKILL",["H"]],["AIR",["F","G","H"]],
            ["MOB",["W"]],["PARRY",["Q"]],["MOD",["Alt"]],["FIST",["E"]],["EXTRA",["T","Y","J"]]
        ],["CHAIN 7/8/9 · OLD C/V","AIR USES SAME ATTACK KEYS"])
        draw_control_panel(828.,128.,"P2 · PLAYER",[
            ["MOVE",["←","→"]],["RUN",["Ctrl"]],["JUMP",["Enter"]],["BLOCK",["↓"]],
            ["LIGHT",["K"]],["HEAVY",["L"]],["SKILL",["O"]],["AIR",["K","L","O"]],
            ["MOB",["↑"]],["PARRY",["U"]],["MOD",["'"]],["FIST",["M"]],["EXTRA",["I","P",";"]]
        ],["CHAIN NUM1-3 · OLD ,/","AIR USES SAME ATTACK KEYS"])

func draw_keycap(x:float,y:float,key:String,width:float)->void:
    var rect:=Rect2(x,y,width,14.)
    draw_rect(rect,Color("#243747"))
    draw_rect(rect,Color("#60798a"),false,1.)
    draw_string(ThemeDB.fallback_font,Vector2(x+3.,y+10.5),key,HORIZONTAL_ALIGNMENT_CENTER,width-6.,9,Color("#f0f5f8"))

func draw_control_panel(x:float,y:float,heading:String,rows:Array,footer:Array)->void:
    var panel:=Rect2(x,y,124.,270.)
    draw_rect(panel,Color("#101b25",.94))
    draw_rect(panel,Color("#536a78"),false,1.)
    draw_string(ThemeDB.fallback_font,Vector2(x+7.,y+15.),heading,HORIZONTAL_ALIGNMENT_LEFT,-1.,10,Color("#e8f0f4"))
    draw_line(Vector2(x+6.,y+20.),Vector2(x+118.,y+20.),Color("#536a78"),1.)
    var row_y:float=y+25.
    for row in rows:
        draw_control_row(x,row_y,str(row[0]),row[1])
        row_y+=16.
    draw_line(Vector2(x+6.,row_y+1.),Vector2(x+118.,row_y+1.),Color("#536a78"),1.)
    for i in footer.size():
        draw_string(ThemeDB.fallback_font,Vector2(x+6.,row_y+13.+float(i)*13.),str(footer[i]),HORIZONTAL_ALIGNMENT_LEFT,-1.,8,Color("#a9bdc8"))

func draw_control_row(x:float,y:float,label:String,keys:Array)->void:
    var label_color:Color=Color("#9db2bf") if label!="AIR" else Color("#80c8e5")
    draw_string(ThemeDB.fallback_font,Vector2(x+6.,y+11.),label,HORIZONTAL_ALIGNMENT_LEFT,-1.,8,label_color)
    var cursor:float=x+56.
    for item in keys:
        var key:String=str(item)
        var width:float=maxf(17.,float(key.length())*5.5+8.)
        if cursor+width>x+119.:break
        draw_keycap(cursor,y+1.,key,width)
        cursor+=width+2.

func reset()->void:
    var saved_manual:bool=manual_ability_mode if ability_mode else false
    var saved_selection:Array=selected_ability.duplicate(true) if ability_mode else ["energy_bolt","energy_bolt"]
    var saved_vfx:bool=view.ability_vfx_enabled if ability_mode else true
    var saved_reaction:bool=view.ability_reaction_enabled if ability_mode else true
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
    manual_ability_mode=saved_manual
    selected_ability=saved_selection
    view.ability_vfx_enabled=saved_vfx
    view.ability_reaction_enabled=saved_reaction
    stage.reset()
    character_vfx_active=false
    character_vfx_reason=""
    pending=[0,0]
    pending_ability=[false,false]
    accum=0.
    last_result=""
    history=[]
    redraw()

func advance()->void:
    var a:Dictionary={"edge":pending[0],"forward":Input.is_physical_key_pressed(KEY_D),"back":Input.is_physical_key_pressed(KEY_A),"guard":Input.is_physical_key_pressed(KEY_S),"sprint":Input.is_physical_key_pressed(KEY_SHIFT),"modifier":Input.is_physical_key_pressed(KEY_ALT)}
    var b:Dictionary={"edge":pending[1],"forward":Input.is_physical_key_pressed(KEY_LEFT),"back":Input.is_physical_key_pressed(KEY_RIGHT),"guard":Input.is_physical_key_pressed(KEY_DOWN),"sprint":Input.is_physical_key_pressed(KEY_CTRL),"modifier":Input.is_physical_key_pressed(KEY_APOSTROPHE)}
    var manual_abilities:bool=ability_mode and manual_ability_mode
    if manual_abilities:
        b.guard=Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_G)
        if pending_ability[0]:
            a.action=str(selected_ability[0])
            a.edge=0
        if pending_ability[1]:
            b.action=str(selected_ability[1])
            b.edge=0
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
    pending_ability=[false,false]
    world.configure_workshop(polish.settings())
    world.configure_workshop_attacks(attack_polish.profiles)
    if not manual_abilities and kick_repeat and attack_polish.visible and not demo and not paused and world.actors[0].remaining==0 and world.actors[0].stun==0 and not world.airborne(0):
        kick_repeat_age+=1
        if kick_repeat_age>=roundi(float(attack_polish.repeat_delay.value)*60.) and int(a.get("edge",-1))==0:
            a.edge=1024 if attack_polish.index==0 else 2048
            kick_repeat_age=0
    else:kick_repeat_age=0
    history.append(Bot.observe(world))
    var obs:Dictionary=history[maxi(0,history.size()-7)]
    if not manual_abilities:
        if demo:a=Bot.command(obs,0,0,world.tick) if arsenal else OldBot.command(obs,0,0,world.tick)
        if bot_enabled or demo:b=Bot.command(obs,1,bot_style,world.tick) if arsenal else OldBot.command(obs,1,bot_style,world.tick)
    if history.size()>7:history.pop_front()
    world.step(a,b)
    view.update_presentation(world)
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
    view.character_decorate=character_vfx_enabled
    view.transparent_stage=stage.environment_enabled
    var im:Image=view.render(world)
    character_vfx_active=view.character_active
    character_vfx_reason=character_vfx_view.last_error
    if im==null:
        hud.text="Native render error"
        return
    if sprite.texture==null or Vector2i(sprite.texture.get_size())!=im.get_size():sprite.texture=ImageTexture.create_from_image(im)
    else:sprite.texture.update(im)
    if not view.enabled and stage.original_enabled:stage.set_original_enabled(false)
    elif view.enabled and original_enabled and not stage.original_enabled and stage.original_available:stage.set_original_enabled(true)
    stage.present(world,view.offset(),view.density,im.get_size(),view.floor_px)
    var data:Dictionary=diagnostic_view.hud(world)
    var a:Dictionary=data.sides[0]
    var b:Dictionary=data.sides[1]
    hud.text="COMBAT FEEL 0.10f  ·  P1 %d HP %s  ·  P2 %d HP %s  ·  ABILITIES %s  ·  FX %s"%[a.hp,a.phase,b.hp,b.phase,"ON" if arsenal else "OFF","ON" if view.enabled else "OFF"]
    if ability_mode:
        var name_a:String=str(AbilityProfiles.NAMES.get(selected_ability[0],selected_ability[0]))
        var name_b:String=str(AbilityProfiles.NAMES.get(selected_ability[1],selected_ability[1]))
        hud.text+=" · AURA 0.28 · "+("MANUAL" if manual_ability_mode else "AUTO")+" · P1 "+name_a+" · P2 "+name_b
        hud.text+=" · VFX "+("ON" if view.ability_vfx_enabled else "OFF")+" · BODY "+("ON" if view.ability_reaction_enabled else "OFF")
    if character_vfx_active:hud.text+=" · CHARACTER"+(" FX" if character_vfx_enabled else "")
    if character_vfx_active and int(character_vfx_view.sidecar.get("schema",1))==2:hud.text+=" V2"
    if diagnostics:
        hud.text+="\nDIAG · tick %d · gap %.1f · freeze %d · last %s · bot %s/%d · demo %s"%[world.tick,data.gap,data.freeze,last_result,str(bot_enabled),bot_style,str(demo)]
        hud.text+="\nP1 %s/%s %d · P2 %s/%s %d · M %s · smear %s · spatial %s"%[a.action,a.phase,a.left,b.action,b.phase,b.left,authored_source,str(view.stylized),"EXP" if spatial else "OFF"]
        hud.text+="\nF9 M jab · F10 DOWN · F11 Spatial · F12 Character FX · F5 Stage · F6 Original"
        hud.text+="\nCPU body %.2f ms · FX %.2f ms · stage %.2f ms · original %.2f ms · %s"%[view.body_us/1000.,view.fx_us/1000.,stage.environment_us/1000.,stage.original_us/1000.,"Original ready" if stage.original_available else stage.original_error]
        if knockdown:hud.text+="\nDOWN: "+world.presentation_phase(0)+" / "+world.presentation_phase(1)
        if not authored_status.is_empty():hud.text+=" · "+authored_status
        if not world.training_fallbacks.is_empty():hud.text+=" · combo fallback slots "+str(world.training_fallbacks.keys())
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
    if ability_mode:
        var ability_index:int=-1
        match e.physical_keycode:
            KEY_1:ability_index=0
            KEY_2:ability_index=1
            KEY_3:ability_index=2
            KEY_4:ability_index=3
            KEY_5:ability_index=4
            KEY_6:ability_index=5
            KEY_7:ability_index=6
        if ability_index>=0:
            selected_ability[1 if e.shift_pressed else 0]=AbilityProfiles.ACTIONS[ability_index]
            redraw()
            return
        match e.physical_keycode:
            KEY_M:
                manual_ability_mode=not manual_ability_mode
                if manual_ability_mode:
                    demo=false
                    bot_enabled=false
                pending_ability=[false,false]
                redraw()
                return
            KEY_B:
                view.ability_reaction_enabled=not view.ability_reaction_enabled
                redraw()
                return
            KEY_V:
                view.ability_vfx_enabled=not view.ability_vfx_enabled
                redraw()
                return
            KEY_G:
                if manual_ability_mode and paused:advance();redraw()
                if manual_ability_mode:return
            KEY_SPACE:
                if manual_ability_mode:
                    pending_ability[0]=true
                    if paused:advance();redraw()
                    return
            KEY_ENTER:
                if manual_ability_mode:
                    pending_ability[1]=true
                    if paused:advance();redraw()
                    return
            KEY_W:
                if manual_ability_mode:
                    pending[0]=int(pending[0])|256
                    if paused:advance();redraw()
                    return
            KEY_UP:
                if manual_ability_mode:
                    pending[1]=int(pending[1])|256
                    if paused:advance();redraw()
                    return
    match e.physical_keycode:
        KEY_F1:diagnostics=not diagnostics;redraw()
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
        KEY_F5:stage_enabled=not stage_enabled;stage.set_environment_enabled(stage_enabled);redraw()
        KEY_F6:original_enabled=not original_enabled;stage.set_original_enabled(original_enabled and view.enabled);redraw()
        KEY_F7:
            # Explicit preview selection; no gameplay reset or command.
            var path:String="res://lab/character_vfx/profiles/control_fx.json" if int(character_vfx_view.sidecar.get("schema",1))==2 else "res://lab/character_vfx/profiles/modern_demo_fx.json"
            if character_vfx_view.configure_sidecar(CharacterFxProfile.load_profile(path)):
                redraw()
            else:
                hud.text="Character VFX profile rejected: "+path
        KEY_F8:paused=not paused;redraw()
        KEY_F9:toggle_authoring()
        KEY_F10:knockdown=not knockdown;reset()
        KEY_F11:spatial=not spatial;reset()
        KEY_F12:character_vfx_enabled=not character_vfx_enabled;character_vfx_view.reset();redraw()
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
