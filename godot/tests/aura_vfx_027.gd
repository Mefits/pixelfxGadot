extends SceneTree
const W=preload("res://lab/aura_study_003/world.gd")
const V=preload("res://lab/aura_study_003/view.gd")
const T=preload("res://lab/aura_study_003/trace.gd")
const P=preload("res://addons/pixelfx/composer/preset.gd")
const B=preload("res://addons/creature/vfx_bindings.gd")
const Presenter=preload("res://lab/aura_study_003/presentation.gd")
var failures:Array[String]=[]
var output:String=""

func _initialize()->void:call_deferred("run")

func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):
        failures.append(label)
        push_error(label)

func p95(values:Array)->int:
    if values.is_empty():return 0
    var sorted:Array=values.duplicate()
    sorted.sort()
    return int(sorted[mini(sorted.size()-1,floori(sorted.size()*.95))])

func digest(bytes:PackedByteArray)->String:
    var ctx:=HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(bytes)
    return ctx.finish().hex_encode()

func trace(scenario:String,gap:float,vfx:bool,reaction:bool,capture:String,replay:bool=false)->Dictionary:
    var world=W.new(gap,1)
    var view=V.new()
    view.reset()
    view.vfx_enabled=vfx
    view.reaction_enabled=reaction
    var world_before:Array=[]
    var view_before:Array=[]
    var inputs:Array=[]
    var world_after:Array=[]
    var pixel_hashes:Array=[]
    var world_hashes:Array=[]
    var sim_times:Array=[]
    var render_times:Array=[]
    var body_times:Array=[]
    var aura_times:Array=[]
    var aura_native_times:Array=[]
    var aura_geometry_times:Array=[]
    var update_times:Array=[]
    var vfx_times:Array=[]
    var png_times:Array=[]
    var frame_cpu_times:Array=[]
    var world_save_times:Array=[]
    var presentation_save_times:Array=[]
    var world_restore_times:Array=[]
    var presentation_restore_times:Array=[]
    var rollback_sim:Array=[]
    var rollback_render:Array=[]
    var rollback_total:Array=[]
    var snapshot_bytes:int=0
    var presentation_snapshot_bytes:int=0
    var max_aura_casts:int=0
    var max_vfx_events:int=0
    var max_active_layers:int=0
    var max_particles:int=0
    var max_trail_segments:int=0
    var max_aura_probe_us:int=0
    var max_pixels:Array=[0,0]
    var floor_clean:bool=true
    var phases:Array=[[],[]]
    var timer_started:int=0
    for t in T.TICKS:
        var pair:Array=T.commands(t,scenario)
        if replay:
            timer_started=Time.get_ticks_usec()
            world_before.append(world.save())
            world_save_times.append(Time.get_ticks_usec()-timer_started)
            timer_started=Time.get_ticks_usec()
            view_before.append(view.save_presentation())
            presentation_save_times.append(Time.get_ticks_usec()-timer_started)
            inputs.append(pair.duplicate(true))
        timer_started=Time.get_ticks_usec()
        world.step(pair[0],pair[1])
        var sim_us:int=Time.get_ticks_usec()-timer_started
        sim_times.append(sim_us)
        timer_started=Time.get_ticks_usec()
        var after_step:PackedByteArray=world.save()
        world_save_times.append(Time.get_ticks_usec()-timer_started)
        snapshot_bytes=maxi(snapshot_bytes,after_step.size())
        if replay:world_after.append(after_step)
        timer_started=Time.get_ticks_usec()
        view.diagnostics_enabled=(scenario=="trade" and t>=T.CAST_TICK and t<=T.CAST_TICK+12)
        var image:Image=view.render(world)
        var render_us:int=Time.get_ticks_usec()-timer_started
        render_times.append(render_us)
        body_times.append(view.body_us)
        aura_times.append(view.aura_us)
        aura_native_times.append(view.native_aura_us)
        aura_geometry_times.append(view.aura_geometry_us)
        update_times.append(view.reaction_us)
        vfx_times.append(view.vfx_us)
        frame_cpu_times.append(sim_us+render_us)
        check(image!=null,"Godot image render "+scenario)
        check(after_step==world.save(),"presentation leaves authoritative world unchanged "+scenario)
        world_hashes.append(digest(after_step))
        if image==null:continue
        if replay:pixel_hashes.append(digest(image.get_data()))
        timer_started=Time.get_ticks_usec()
        var presentation_bytes:PackedByteArray=view.save_presentation()
        presentation_save_times.append(Time.get_ticks_usec()-timer_started)
        presentation_snapshot_bytes=maxi(presentation_snapshot_bytes,presentation_bytes.size())
        max_aura_casts=maxi(max_aura_casts,view.aura_render_count)
        max_vfx_events=maxi(max_vfx_events,view.vfx_event_count)
        max_active_layers=maxi(max_active_layers,view.presenter.active_layers)
        max_particles=maxi(max_particles,view.presenter.particles)
        max_trail_segments=maxi(max_trail_segments,view.presenter.trail_segments)
        if view.diagnostics_enabled:
            for slot in 2:max_pixels[slot]=maxi(max_pixels[slot],int(view.active_pixels_by_slot[slot]))
            floor_clean=floor_clean and view.floor_clean
            max_aura_probe_us=maxi(max_aura_probe_us,view.aura_probe_us)
        view.diagnostics_enabled=false
        for slot in 2:
            var phase:String=view.reaction_phase(slot)
            if not phase.is_empty() and not phases[slot].has(phase):phases[slot].append(phase)
        if not capture.is_empty():
            timer_started=Time.get_ticks_usec()
            check(image.save_png(output.path_join("%s-%03d.png"%[capture,t]))==OK,"Godot PNG write "+scenario)
            png_times.append(Time.get_ticks_usec()-timer_started)
    var replay_checks:int=0
    if replay:
        for at in [13,18,25,35,50,75]:
            timer_started=Time.get_ticks_usec()
            world.restore(world_before[at])
            world_restore_times.append(Time.get_ticks_usec()-timer_started)
            timer_started=Time.get_ticks_usec()
            view.restore_presentation(view_before[at])
            presentation_restore_times.append(Time.get_ticks_usec()-timer_started)
            for t in range(at,T.TICKS):
                timer_started=Time.get_ticks_usec()
                world.step(inputs[t][0],inputs[t][1])
                rollback_sim.append(Time.get_ticks_usec()-timer_started)
                check(world.save()==world_after[t],"rollback world snapshot parity "+scenario+" tick "+str(t))
                timer_started=Time.get_ticks_usec()
                var replay_image:Image=view.render(world)
                rollback_render.append(Time.get_ticks_usec()-timer_started)
                rollback_total.append(rollback_sim[-1]+rollback_render[-1])
                check(replay_image!=null and digest(replay_image.get_data())==pixel_hashes[t],"rollback pixel parity "+scenario+" tick "+str(t))
                replay_checks+=1
    var hit_count:int=0
    var block_count:int=0
    var miss_count:int=0
    for event in world.fist_events:
        match String(event.result):
            "hit":hit_count+=1
            "block","parry":block_count+=1
            "miss":miss_count+=1
    var result:Dictionary={
        "scenario":scenario,
        "gap":gap,
        "vfx_enabled":vfx,
        "reaction_enabled":reaction,
        "hit_events":hit_count,
        "block_events":block_count,
        "miss_events":miss_count,
        "max_aura_casts_rendered":max_aura_casts,
        "max_vfx_events_rendered":max_vfx_events,
        "max_active_layers":max_active_layers,
        "max_particles":max_particles,
        "max_trail_segments":max_trail_segments,
        "max_hand_pixels_by_slot":max_pixels,
        "floor_clean":floor_clean,
        "reaction_phases_by_slot":phases,
        "world_state_hashes":world_hashes,
        "simulation_p95_us":p95(sim_times),
        "body_raster_p95_us":p95(body_times),
        "native_aura_p95_us":p95(aura_native_times),
        "aura_geometry_p95_us":p95(aura_geometry_times),
        "aura_total_p95_us":p95(aura_times),
        "aura_diagnostic_max_us":max_aura_probe_us,
        "presentation_update_p95_us":p95(update_times),
        "pixel_fx_render_p95_us":p95(vfx_times),
        "godot_render_p95_us":p95(render_times),
        "png_write_p95_us":p95(png_times),
        "world_snapshot_save_p95_us":p95(world_save_times),
        "presentation_snapshot_save_p95_us":p95(presentation_save_times),
        "world_snapshot_restore_p95_us":p95(world_restore_times),
        "presentation_snapshot_restore_p95_us":p95(presentation_restore_times),
        "sim_plus_render_p95_us":p95(frame_cpu_times),
        "rollback_sim_p95_us":p95(rollback_sim),
        "rollback_render_p95_us":p95(rollback_render),
        "rollback_total_p95_us":p95(rollback_total),
        "world_snapshot_bytes_max":snapshot_bytes,
        "presentation_snapshot_bytes_max":presentation_snapshot_bytes,
        "rollback_pixel_checks":replay_checks
    }
    return result

func run()->void:
    var args:=OS.get_cmdline_user_args()
    var probe=V.new()
    if args.size()!=1 or probe.raster==null or probe.native_aura==null:
        push_error("Native PixelFX body/aura extension and one output directory are required")
        quit(2)
        return
    output=args[0]
    DirAccess.make_dir_recursive_absolute(output)
    check(probe.presenter.accelerated,"PixelFX native Composer acceleration enabled")
    check(probe.presenter.bank.size()==P.AURA_ROLES.size(),"Aura Composer fallback bank loaded")
    # Prove that presets saved by VFX Workshop are consumed by the Aura adapter.
    var previous:Dictionary=B.load_bank()
    var custom:Dictionary=P.aura_demo("aura_hit")
    custom.seed=2799
    check(B.save_bank({"aura_hit":custom}),"Save custom Aura event binding")
    var custom_probe=Presenter.new()
    check(int(custom_probe.bank.aura_hit.seed)==2799,"Aura presenter loads Workshop-bound event preset")
    check(B.save_bank(previous),"Restore previous VFX binding bank")

    var base:Dictionary=trace("hit",52.0,false,false,"hit-base",false)
    var integrated:Dictionary=trace("hit",52.0,true,true,"hit-integrated",true)
    var trade:Dictionary=trace("trade",52.0,true,true,"trade",true)
    var block:Dictionary=trace("block",52.0,true,true,"block",false)
    var miss:Dictionary=trace("miss",T.MISS_GAP,true,true,"miss",false)
    check(base.hit_events==1 and base.max_vfx_events_rendered==0,"Original Aura control remains available")
    check(base.world_state_hashes==integrated.world_state_hashes,"VFX and reaction toggles do not change Aura simulation")
    check(integrated.hit_events==1 and integrated.max_vfx_events_rendered>0,"Confirmed hit drives Aura impact VFX")
    check(integrated.reaction_phases_by_slot[1].has("DOWN"),"Full-body hit reaction reaches grounded DOWN pose")
    check(trade.hit_events==2 and trade.max_aura_casts_rendered==2,"Simultaneous casts render both Aura hands")
    check(trade.max_hand_pixels_by_slot[0]>0 and trade.max_hand_pixels_by_slot[1]>0,"Both fighters have visible native energy hands")
    check(trade.floor_clean,"Aura raster stays above the floor")
    check(trade.max_vfx_events_rendered>=2,"Simultaneous confirmed contacts render two independent impact effects")
    check(trade.reaction_phases_by_slot[0].has("DOWN") and trade.reaction_phases_by_slot[1].has("DOWN"),"Both fighters receive independent full-body reactions")
    check(block.block_events==1 and block.hit_events==0 and block.max_vfx_events_rendered>0,"Blocked contact uses guarded-contact VFX without hit reaction")
    check(block.reaction_phases_by_slot[1].is_empty(),"Block does not trigger knockdown presentation")
    check(miss.miss_events==1 and miss.hit_events==0 and miss.max_vfx_events_rendered>0,"Miss produces only dissipating VFX")
    check(miss.reaction_phases_by_slot[1].is_empty(),"Miss does not trigger knockdown presentation")
    check(integrated.rollback_pixel_checks>0 and trade.rollback_pixel_checks>0,"Rollback presentation snapshots were replayed")

    var metrics:Dictionary={
        "milestone":"Aura + PixelFX VFX 0.27",
        "base_aura":"0.03",
        "vfx_workshop_base":"0.26",
        "frame_budget_ms":16.67,
        "native_composer_accelerated":probe.presenter.accelerated,
        "custom_workshop_binding_loaded":int(custom_probe.bank.aura_hit.seed)==2799,
        "scenarios":{"hit_base":base,"hit_integrated":integrated,"trade":trade,"block":block,"miss":miss},
        "failures":failures
    }
    var file:=FileAccess.open(output.path_join("metrics.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(metrics,"  "))
    file.close()
    print("AURA_VFX_027 ",JSON.stringify({"failures":failures,"trade":trade,"hit_integrated":integrated}))
    quit(0 if failures.is_empty() else 1)
