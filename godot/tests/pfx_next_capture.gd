extends SceneTree
const Workshop=preload("res://lab/vfx_workshop.gd")
const Presets=preload("res://addons/pixelfx/composer/preset.gd")
const IDS=["flame","shell","orbit","blade","hand","stream","rift","clash"]
const FRAMES=144

func _initialize()->void:
    run.call_deferred()

func stats(samples:Array)->Dictionary:
    samples.sort()
    return {"median_ms":samples[samples.size()/2],"p95_ms":samples[ceili(samples.size()*.95)-1],"max_ms":samples.back()}

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()<1 or args.size()>2:
        push_error("Supply an output directory after --")
        quit(1)
        return
    var base:String=args[0]
    var workshop=Workshop.new()
    root.add_child(workshop)
    await process_frame
    workshop.set_process(false)
    if args.size()==2 and args[1]=="ensemble":
        await ensemble(workshop,base)
        return
    var results:Dictionary={}
    for index in IDS.size():
        workshop._select_demo(17+Presets.ABILITY_ROLES.size()+index)
        workshop.playing=false
        workshop.stage.moving=index<3
        if not Presets.valid(workshop.preset):
            push_error("Invalid preset "+IDS[index]);quit(1);return
        var folder:=base.path_join(IDS[index])
        if DirAccess.make_dir_recursive_absolute(folder)!=OK:quit(1);return
        var samples:Array=[]
        var elapsed:Array=[]
        var reference:PackedByteArray
        for frame in range(FRAMES+1):
            var f:=frame if frame<FRAMES else 51
            workshop.time=f/60.
            workshop.dirty=true
            var stamp:=Time.get_ticks_usec()
            workshop._process(0.)
            await RenderingServer.frame_post_draw
            var image:Image=workshop.picture.texture.get_image()
            elapsed.append((Time.get_ticks_usec()-stamp)/1000.)
            samples.append(workshop.renderer.render_ms)
            if workshop.stage.actor_texture==null or image==null:quit(1);return
            if f==51:
                if frame==51:reference=image.get_data()
                elif reference!=image.get_data():push_error("Replay mismatch "+IDS[index]);quit(1);return
            if frame<FRAMES and image.save_png(folder.path_join("%03d.png"%f))!=OK:quit(1);return
        if index==6:
            workshop.stage.lens.hide()
            await RenderingServer.frame_post_draw
            var without:Image=workshop.picture.texture.get_image()
            if reference==without.get_data():push_error("No optical displacement");quit(1);return
            without.save_png(folder.path_join("lens-disabled.png"))
        results[IDS[index]]={"composer":stats(samples),"frame_wait_and_readback":stats(elapsed),"replay_frame":51}
    var report:=FileAccess.open(base.path_join("metrics.json"),FileAccess.WRITE)
    report.store_string(JSON.stringify(results,"  "))
    print("PFX_NEXT_CAPTURE ",JSON.stringify(results))
    quit()

func ensemble(workshop,base:String)->void:
    var preset:=Presets.surface_demo(7)
    var aura:=Presets.surface_demo(0)
    for layer in aura.layers:layer.size*=.83;layer.end_size=layer.size
    preset.layers=aura.layers+preset.layers
    var folder:=base.path_join("ensemble")
    if DirAccess.make_dir_recursive_absolute(folder)!=OK:quit(1);return
    workshop.preset=preset
    workshop.playing=false
    workshop.stage.moving=false
    for f in FRAMES:
        workshop.time=f/60.
        workshop.dirty=true
        workshop._process(0.)
        await RenderingServer.frame_post_draw
        var im:Image=workshop.picture.texture.get_image()
        if im==null or im.save_png(folder.path_join("%03d.png"%f))!=OK:quit(1);return
    print("PFX_NEXT_ENSEMBLE 144 frames")
    quit()
