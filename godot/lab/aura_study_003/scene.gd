extends Node2D
const W=preload("res://lab/aura_study_003/world.gd")
const View=preload("view.gd")
const Trace=preload("trace.gd")
const ACTIONS=["energy_bolt","energy_blade","impact_dash","electric_breakthrough","beam_lance","vortex_orb","ground_breaker"]
const ACTION_NAMES=["Ember Bolt","Crescent Rift","Impact Rush","Electric Breakthrough","Solar Beam Lance","Vortex Comet","Faultline Breaker"]
var world
var variant:int=1
var view=View.new()
var sprite:Sprite2D
var label:Label
var t:int=0
var accumulator:float=0.
var manual_mode:bool=false
var gap:float=40.0
var selected_actions:Array=["energy_bolt","energy_bolt"]
var pending_actions:Array=["",""]
var guard_second:bool=false
func _ready()->void:
    view.vfx_enabled=true
    view.reaction_enabled=true
    sprite=Sprite2D.new()
    sprite.centered=false
    sprite.position=Vector2(0,100)
    sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    add_child(sprite)
    label=Label.new()
    label.position=Vector2(16,12)
    label.size=Vector2(920,76)
    label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    label.add_theme_font_size_override("font_size",12)
    add_child(label)
    reset()
func reset()->void:
    world=W.new(gap,variant)
    t=0
    pending_actions=["",""]
    view.reset()
func _process(dt:float)->void:
    if view.raster==null or view.native_aura==null:
        label.text="Native PixelFX required"
        return
    accumulator+=minf(dt,.1)
    while accumulator>=1./60.:
        if not manual_mode and t>=Trace.TICKS:reset()
        var c:Array
        if manual_mode:
            var left:Dictionary={}
            var right:Dictionary={}
            if not String(pending_actions[0]).is_empty():left.action=pending_actions[0]
            if not String(pending_actions[1]).is_empty():right.action=pending_actions[1]
            if guard_second:right.guard=true
            c=[left,right]
            pending_actions=["",""]
        else:
            c=Trace.commands(t,"hit")
        world.step(c[0],c[1])
        t+=1
        accumulator-=1./60.
        var im:Image=view.render(world)
        if im==null:return
        if sprite.texture==null:sprite.texture=ImageTexture.create_from_image(im)
        else:sprite.texture.update(im)
    var mode_text:String="\u0420\u0423\u0427\u041d\u041e\u0419" if manual_mode else "\u0410\u0412\u0422\u041e\u041f\u041e\u041a\u0410\u0417"
    label.text="Aura + PixelFX VFX 0.28 \u00b7 %s \u00b7 \u0434\u0438\u0441\u0442\u0430\u043d\u0446\u0438\u044f %.0f \u00b7 \u0432\u0430\u0440\u0438\u0430\u043d\u0442 %d \u00b7 tick %d\n1-7: \u0430\u0442\u0430\u043a\u0430 \u0441\u043b\u0435\u0432\u0430 \u00b7 Shift+1-7: \u0441\u043f\u0440\u0430\u0432\u0430 \u00b7 Space: \u0437\u0430\u043f\u0443\u0441\u043a \u0441\u043b\u0435\u0432\u0430 \u00b7 Enter: \u0437\u0430\u043f\u0443\u0441\u043a \u0441\u043f\u0440\u0430\u0432\u0430 \u00b7 G: guard \u0441\u043f\u0440\u0430\u0432\u0430 (%s)\nM: \u0440\u0443\u0447\u043d\u043e\u0439/\u0430\u0432\u0442\u043e \u00b7 -/=: \u0434\u0438\u0441\u0442\u0430\u043d\u0446\u0438\u044f \u00b7 0: \u0432\u0430\u0440\u0438\u0430\u043d\u0442 \u00b7 V: VFX (%s) \u00b7 B: \u0440\u0435\u0430\u043a\u0446\u0438\u044f (%s) \u00b7 R: \u0441\u0431\u0440\u043e\u0441 \u00b7 Esc: \u043c\u0435\u043d\u044e\n\u041b\u0435\u0432\u044b\u0439: %s \u00b7 \u041f\u0440\u0430\u0432\u044b\u0439: %s"%[mode_text,gap,variant,t,"ON" if guard_second else "OFF","ON" if view.vfx_enabled else "OFF","ON" if view.reaction_enabled else "OFF",_action_name(String(selected_actions[0])),_action_name(String(selected_actions[1]))]
func _action_name(id:String)->String:
    var index:int=ACTIONS.find(id)
    return ACTION_NAMES[index] if index>=0 else id
func _unhandled_input(event:InputEvent)->void:
    if not event is InputEventKey or not event.pressed or event.echo:return
    var key:int=event.physical_keycode
    if key>=KEY_1 and key<=KEY_7:
        var slot:int=1 if event.shift_pressed else 0
        selected_actions[slot]=ACTIONS[key-KEY_1]
    elif key==KEY_SPACE and manual_mode:pending_actions[0]=String(selected_actions[0])
    elif key in [KEY_ENTER,KEY_KP_ENTER] and manual_mode:pending_actions[1]=String(selected_actions[1])
    elif key==KEY_M:
        manual_mode=not manual_mode
        reset()
    elif key==KEY_G:guard_second=not guard_second
    elif key==KEY_MINUS:
        gap=maxf(18.0,gap-4.0)
        reset()
    elif key==KEY_EQUAL:
        gap=minf(120.0,gap+4.0)
        reset()
    elif key==KEY_0:
        variant=(variant+1)%3
        reset()
    elif key==KEY_R:reset()
    elif key==KEY_V:view.vfx_enabled=not view.vfx_enabled
    elif key==KEY_B:view.reaction_enabled=not view.reaction_enabled
    elif key==KEY_ESCAPE:get_tree().change_scene_to_file("res://lab/main.tscn")
