extends Node2D
const View=preload("view.gd")
const FxProfile=preload("profile.gd")
const World=preload("res://lab/aura_study_003/world.gd")
const Trace=preload("res://lab/aura_study_003/trace.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Neutral=preload("res://lab/body_weighted_057.gd")
const Idle=preload("res://lab/spatial_lab/spatial_idle_013.gd")
const Training=preload("res://lab/training_control.gd")
var view=View.new()
var rig=FK.new()
var idle=Idle.new()
var world
var surface_index:int=-1
var mode:int=0
var timing:int=1
var t:int=0
var paused:bool=false
var sprite:Sprite2D
var hud:Label
var ready_ok:bool=false
var previous_window_size:Vector2i
func _ready()->void:
    previous_window_size=get_window().size
    get_window().size=Vector2i(950,500)
    sprite=Sprite2D.new()
    sprite.centered=false
    sprite.position=Vector2(79,95)
    sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    add_child(sprite)
    hud=Label.new()
    hud.position=Vector2(18,10)
    add_child(hud)
    ready_ok=view.setup()
    if not ready_ok:
        hud.text="Native PixelFXBodyRaster + PixelFXAuraRaster required"
        return
    reset()
func reset()->void:
    t=0
    view.reset()
    world=World.new(52.,timing)
    idle.mode=3
    idle.setup(Training.new().walker.pose)
func _physics_process(_dt:float)->void:
    if not ready_ok or paused:return
    var image:Image
    if mode==0:
        idle.idle(t%120)
        rig.evaluate_spatial(idle.pose,roundi(float(t%180)*FK.TURN/180.))
        image=view.render(view.bridge.prepare(rig,idle.pose,view.player_profile),t)
    else:
        var pair:Array=Trace.commands(t,"hit")
        world.step(pair[0],pair[1])
        image=view.render_world(world)
    if image==null:
        hud.text="Render failed: "+view.last_error
        paused=true
        return
    if sprite.texture==null:sprite.texture=ImageTexture.create_from_image(image)
    else:sprite.texture.update(image)
    hud.text="Character VFX | %s | %s | tick %d | CPU %.2f ms\nM legacy/modern   N PFX Next   T turn/duel   1-3 timing   Q/W/E first 3 bindings   F wings   A fist\nR reset   Space pause | HP %s | active particles %d"%["modern" if int(view.sidecar.schema)==2 else "legacy","turn" if mode==0 else ["sharp","balanced","heavy"][timing],t,view.render_us/1000.,str(world.actors[1].hp),view.particles]
    t+=1
    if mode==1 and t>=Trace.TICKS:reset()
func _unhandled_key_input(e:InputEvent)->void:
    if not e is InputEventKey or not e.pressed or e.echo:return
    if e.physical_keycode==KEY_ESCAPE or e.keycode==KEY_ESCAPE:
        get_viewport().set_input_as_handled()
        get_window().size=previous_window_size
        get_tree().change_scene_to_file("res://lab/main.tscn")
        return
    if not ready_ok:return
    match e.physical_keycode:
        KEY_N:
            surface_index=(surface_index+1)%8
            if view.configure_sidecar(FxProfile.surface_profile(surface_index)):reset()
        KEY_M:
            var path:String="res://lab/character_vfx/profiles/control_fx.json" if int(view.sidecar.schema)==2 else "res://lab/character_vfx/profiles/modern_demo_fx.json"
            if view.configure_sidecar(FxProfile.load_profile(path)):
                reset()
            else:
                hud.text="Character VFX profile rejected: "+path
        KEY_T:mode=1-mode;reset()
        KEY_1,KEY_2,KEY_3:timing=e.physical_keycode-KEY_1;mode=1;reset()
        KEY_Q,KEY_W,KEY_E:
            var i:int=0 if e.physical_keycode==KEY_Q else (1 if e.physical_keycode==KEY_W else 2)
            if i<view.sidecar.ambient.size():
                view.sidecar.ambient[i].enabled=not view.sidecar.ambient[i].enabled
        KEY_F:view.wings_on=not view.wings_on
        KEY_A:view.ability_on=not view.ability_on
        KEY_R:reset()
        KEY_SPACE:paused=not paused
