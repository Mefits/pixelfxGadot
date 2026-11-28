extends Node2D
const World=preload("res://lab/unified_010/world.gd")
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
var pending:Array=[0,0]
const CommandMap=preload("res://lab/combat_study_006/control.gd")
var paused:bool=false
var accum:float=0.
var gap:float=52.
var profile:int=2
var tempo:int=2
var arsenal:bool=true
var knockdown:bool=false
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
    sprite.position=Vector2(84,98)
    sprite.scale=Vector2(1.,1.)
    sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    add_child(sprite)
    hud=Label.new()
    hud.position=Vector2(16,7)
    hud.add_theme_font_size_override("font_size",14)
    add_child(hud)
    var hint=Label.new()
    hint.position=Vector2(16,467)
    hint.add_theme_font_size_override("font_size",14)
    hint.text="P1 A/D Space jump F/G/H Shift W Q S | T/Y/J abilities E fist\nP2 arrows Enter jump K/L/O Ctrl U | I/P/; abilities M fist | B bot | V style | N demo\n1/2 arsenal | X VFX | F8 pause | F9 M jab | F10 down | Z smear | . step | R reset | +/- gap | Esc menu"
    add_child(hint)
    reset()
    
func _draw()->void:
    draw_rect(Rect2(0,0,960,540),Color("#111923"))
    draw_rect(Rect2(83,97,794,362),Color("#40515d"),false,1.)

func reset()->void:
    world=World.new(gap,true,profile,arsenal,1,authored,knockdown)
    view.reset()
    pending=[0,0]
    accum=0.
    last_result=""
    history=[]
    redraw()

func advance()->void:
    var a:Dictionary={"edge":pending[0],"forward":Input.is_physical_key_pressed(KEY_D),"back":Input.is_physical_key_pressed(KEY_A),"guard":Input.is_physical_key_pressed(KEY_S),"modifier":Input.is_physical_key_pressed(KEY_SHIFT)}
    var b:Dictionary={"edge":pending[1],"forward":Input.is_physical_key_pressed(KEY_LEFT),"back":Input.is_physical_key_pressed(KEY_RIGHT),"guard":Input.is_physical_key_pressed(KEY_DOWN),"modifier":Input.is_physical_key_pressed(KEY_CTRL)}
    pending=[0,0]
    history.append(Bot.observe(world))
    var obs:Dictionary=history[maxi(0,history.size()-7)]
    if demo:a=Bot.command(obs,0,0,world.tick) if arsenal else OldBot.command(obs,0,0,world.tick)
    if bot_enabled or demo:b=Bot.command(obs,1,bot_style,world.tick) if arsenal else OldBot.command(obs,1,bot_style,world.tick)
    if history.size()>7:history.pop_front()
    world.step(a,b)
    view.update_motion_fx(world)
    for e in world.events:last_result="%s %s %s"%[e.attacker+1,e.attack,e.result]

func redraw()->void:
    var im:Image=view.render(world)
    if im==null:
        hud.text="Native render error"
        return
    if sprite.texture==null:sprite.texture=ImageTexture.create_from_image(im)
    else:sprite.texture.update(im)
    var data:Dictionary=diagnostic_view.hud(world)
    var a:Dictionary=data.sides[0]
    var b:Dictionary=data.sides[1]
    hud.text="UNIFIED 0.10 | %s | tick %d | gap %.1f | freeze %d\nP1 %d HP %s %s %d | P2 %d HP %s %s %d\n%s | bot %s style %d | demo %s"%[("Abilities ON" if arsenal else "Abilities OFF") + (" | FX ON" if view.enabled else " | FX OFF"),world.tick,data.gap,data.freeze,a.hp,a.action,a.phase,a.left,b.hp,b.action,b.phase,b.left,last_result,str(bot_enabled),bot_style,str(demo)]
    hud.text+=" | Jab: "+authored_source+" | Smear: "+str(view.stylized)
    if knockdown:hud.text+="\nDOWN EXP (upright hurtbox): "+world.presentation_phase(0)+" / "+world.presentation_phase(1)
    if not authored_status.is_empty():hud.text+=" | "+authored_status

func _process(dt:float)->void:
    if paused:return
    accum+=minf(dt,.1)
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
        KEY_V:bot_style=(bot_style+1)%3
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
        KEY_F8:paused=not paused
        KEY_F9:toggle_authoring()
        KEY_F10:knockdown=not knockdown;reset()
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
