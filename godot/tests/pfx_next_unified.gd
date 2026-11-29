extends SceneTree
const P=preload("res://addons/pixelfx/composer/preset.gd")
const Profiles=preload("res://lab/character_vfx/profile.gd")
const View=preload("res://lab/unified_010/view.gd")
const World=preload("res://lab/unified_motion/spatial_world.gd")

func _initialize()->void:
    run.call_deferred()

func run()->void:
    var view=View.new()
    view.extended=true
    view.character_enabled=true
    view.character_decorate=true
    view.character_ready=view.character_view.setup()
    var enabled=World.new(96.)
    var control=World.new(96.)
    var samples:Array=[]
    for i in P.SURFACE_NAMES.size():
        var profile:=Profiles.surface_profile(i)
        if not view.character_view.configure_sidecar(profile):
            push_error("Rejected "+str(i)+": "+Profiles.problem(profile));quit(1);return
        for tick in 24:
            var command:Dictionary={"forward":true} if tick<8 else {}
            enabled.step(command,{})
            control.step(command,{})
            var start:=Time.get_ticks_usec()
            var frame:Image=view.render(enabled)
            samples.append((Time.get_ticks_usec()-start)/1000.)
            if frame==null or control.save()!=enabled.save():
                push_error("Unified diverged "+str(i));quit(1);return
    samples.sort()
    print("PFX_NEXT_UNIFIED snapshots=",samples.size()," median/p95/p99/max ms=", [samples[96],samples[182],samples[190],samples.back()])
    quit()
