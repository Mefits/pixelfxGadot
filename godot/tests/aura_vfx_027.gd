extends SceneTree
const W=preload("res://lab/aura_study_003/world.gd")
const V=preload("res://lab/aura_study_003/view.gd")
const T=preload("res://lab/aura_study_003/trace.gd")
const P=preload("res://addons/pixelfx/composer/preset.gd")
const B=preload("res://addons/creature/vfx_bindings.gd")
const Presenter=preload("res://lab/aura_study_003/presentation.gd")
const Aura=preload("res://lab/aura_study_001/aura.gd")
const PAINT=preload("res://addons/pixelfx/native/painter.gd")
const VFX_OFFSET=Vector2(132.0,100.0)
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

func compositor_parity()->bool:
    var native_presenter=Presenter.new()
    var scalar_presenter=Presenter.new()
    if native_presenter.compositor==null:
        check(false,"Native PixelFX light compositor is registered")
        return false
    var light:=PackedInt32Array()
    light.resize(Aura.WIDTH*Aura.HEIGHT)
    light.fill(0)
    light[0]=-16777216|(0x20<<16)|(0x55<<8)|0x99
    light[1]=-16777216|0x000000ff
    light[2]=-16777216
    light[3]=0x7f000000
    light[4]=-1
    native_presenter.painter.color.fill(0)
    scalar_presenter.painter.color.fill(0)
    native_presenter.painter.light=light.duplicate()
    scalar_presenter.painter.light=light.duplicate()
    var native_image:=Image.create(Aura.WIDTH*3,Aura.HEIGHT*3,false,Image.FORMAT_RGBA8)
    var scalar_image:=Image.create(Aura.WIDTH*3,Aura.HEIGHT*3,false,Image.FORMAT_RGBA8)
    native_image.fill(Color(.2,.4,.6,.5))
    scalar_image.fill(Color(.2,.4,.6,.5))
    scalar_presenter.compositor=null
    var native_result:Image=native_presenter._composite(native_image)
    var scalar_result:Image=scalar_presenter._composite(scalar_image)
    var parity:bool=native_result.get_data()==scalar_result.get_data()
    check(parity,"Native and scalar light compositing are byte-identical")
    var frame:=native_image.get_data()
    var bad_scale:PackedByteArray=native_presenter.compositor.add_light_scaled(frame,light,Aura.WIDTH,Aura.HEIGHT,5)
    var bad_frame:PackedByteArray=native_presenter.compositor.add_light_scaled(PackedByteArray(),light,Aura.WIDTH,Aura.HEIGHT,3)
    check(bad_scale.is_empty() and bad_frame.is_empty(),"Native light compositor rejects invalid dimensions and buffers")
    return parity

func impact_mask(presenter,event:Dictionary)->Dictionary:
    var visual:Dictionary=presenter.event_visual(event,presenter.bank.aura_hit,2,VFX_OFFSET)
    var paint=PAINT.new(Aura.WIDTH,Aura.HEIGHT)
    var anchors:Dictionary={"origin":visual.point,"hand":visual.point,"target":visual.point}
    presenter.renderer.render(paint,visual.preset,0.0,anchors,Presenter.FLOOR_Y,Callable(),false)
    var mask:=PackedByteArray()
    mask.resize(Aura.WIDTH*Aura.HEIGHT)
    var pixels:int=0
    for i in mask.size():
        if paint.color[i]!=0 or paint.light[i]!=0:
            mask[i]=1
            pixels+=1
    return {"mask":mask,"point":visual.point,"normal":visual.normal,"seed":int(visual.preset.seed),"pixels":pixels}

func mask_overlap(a:PackedByteArray,b:PackedByteArray)->float:
    var count_a:int=0
    var count_b:int=0
    var intersection:int=0
    for i in mini(a.size(),b.size()):
        if a[i]!=0:count_a+=1
        if b[i]!=0:count_b+=1
        if a[i]!=0 and b[i]!=0:intersection+=1
    var denominator:int=mini(count_a,count_b)
    return float(intersection)/float(denominator) if denominator>0 else 1.0

func trace(scenario:String,gap:float,vfx:bool,reaction:bool,capture:String,replay:bool=false,scalar_compositor:bool=false)->Dictionary:
    var world=W.new(gap,1)
    var view=V.new()
    view.reset()
    if scalar_compositor:view.presenter.compositor=null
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
    var composite_times:Array=[]
    var composite_active_times:Array=[]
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
    var max_aura_light_peak:int=0
    var max_pixels:Array=[0,0]
    var floor_clean:bool=true
    var phases:Array=[[],[]]
    var grounded_down_samples:Array=[0,0]
    var grounded_down_floor_gap_max:Array=[0,0]
    var inactive_cast_trail_frames:Array=[0,0]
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
        composite_times.append(view.composite_us)
        if view.composite_us>0:composite_active_times.append(view.composite_us)
        frame_cpu_times.append(sim_us+render_us)
        check(image!=null,"Godot image render "+scenario)
        check(after_step==world.save(),"presentation leaves authoritative world unchanged "+scenario)
        world_hashes.append(digest(after_step))
        if image==null:continue
        if replay or scalar_compositor:pixel_hashes.append(digest(image.get_data()))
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
            max_aura_light_peak=maxi(max_aura_light_peak,view.aura_light_peak)
        view.diagnostics_enabled=false
        for slot in 2:
            var phase:String=view.reaction_phase(slot)
            if not phase.is_empty() and not phases[slot].has(phase):phases[slot].append(phase)
            if phase=="DOWN" and int(view.reaction_floor_gap[slot])>=0:
                grounded_down_samples[slot]+=1
                grounded_down_floor_gap_max[slot]=maxi(grounded_down_floor_gap_max[slot],int(view.reaction_floor_gap[slot]))
            var visual_cast:Dictionary=view.presenter.casts[slot]
            if world.casts[slot].is_empty() and not visual_cast.is_empty() and not bool(visual_cast.active) and view.presenter.trail_segments>0:
                inactive_cast_trail_frames[slot]+=1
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
    var impact_events:Array=[]
    for event in world.fist_events:
        match String(event.result):
            "hit":hit_count+=1
            "block","parry":block_count+=1
            "miss":miss_count+=1
        if String(event.result)=="hit":
            var event_point:Vector2=Vector2(event.get("point",Vector2.ZERO))
            var event_normal:Vector2=Vector2(event.get("normal",Vector2.RIGHT))
            impact_events.append({"id":String(event.get("id","")),"tick":int(event.get("tick",0)),"attacker":int(event.get("attacker",0)),"target":int(event.get("target",0)),"result":"hit","point":[event_point.x,event_point.y],"normal":[event_normal.x,event_normal.y],"normal_present":event.has("normal")})
    var remaining_cast_visuals:int=0
    for visual_cast in view.presenter.casts:
        if not visual_cast.is_empty():remaining_cast_visuals+=1
    var result:Dictionary={
        "scenario":scenario,
        "gap":gap,
        "vfx_enabled":vfx,
        "reaction_enabled":reaction,
        "compositor_mode":"scalar" if scalar_compositor else "native",
        "hit_events":hit_count,
        "block_events":block_count,
        "miss_events":miss_count,
        "max_aura_casts_rendered":max_aura_casts,
        "max_vfx_events_rendered":max_vfx_events,
        "max_active_layers":max_active_layers,
        "max_particles":max_particles,
        "max_trail_segments":max_trail_segments,
        "max_hand_pixels_by_slot":max_pixels,
        "max_aura_light_peak":max_aura_light_peak,
        "floor_clean":floor_clean,
        "reaction_phases_by_slot":phases,
        "grounded_down_samples_by_slot":grounded_down_samples,
        "grounded_down_floor_gap_max_by_slot":grounded_down_floor_gap_max,
        "inactive_cast_trail_frames_by_slot":inactive_cast_trail_frames,
        "remaining_cast_visuals":remaining_cast_visuals,
        "impact_events":impact_events,
        "world_state_hashes":world_hashes,
        "rendered_pixel_hashes":pixel_hashes,
        "simulation_p95_us":p95(sim_times),
        "body_raster_p95_us":p95(body_times),
        "native_aura_p95_us":p95(aura_native_times),
        "aura_geometry_p95_us":p95(aura_geometry_times),
        "aura_total_p95_us":p95(aura_times),
        "aura_diagnostic_max_us":max_aura_probe_us,
        "presentation_update_p95_us":p95(update_times),
        "pixel_fx_render_p95_us":p95(vfx_times),
        "pixel_fx_composite_p95_us":p95(composite_times),
        "pixel_fx_composite_active_p95_us":p95(composite_active_times),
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
    var compositor_ok:bool=compositor_parity()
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
    var scalar_integrated:Dictionary=trace("hit",52.0,true,true,"",false,true)
    var trade:Dictionary=trace("trade",52.0,true,true,"trade",true)
    var reaction_only:Dictionary=trace("hit",52.0,false,true,"",false)
    var vfx_only:Dictionary=trace("hit",52.0,true,false,"",false)
    var block:Dictionary=trace("block",52.0,true,true,"block",false)
    var miss:Dictionary=trace("miss",T.MISS_GAP,true,true,"miss",false)
    var visual_probe=Presenter.new()
    var trade_mask_a:Dictionary={"seed":0,"pixels":0}
    var trade_mask_b:Dictionary={"seed":0,"pixels":0}
    var trade_mask_overlap:float=1.0
    var trade_center_separation:float=0.0
    var trade_normal_dot:float=1.0
    if trade.impact_events.size()>=2:
        var event_a:Dictionary=trade.impact_events[0].duplicate(true)
        var event_b:Dictionary=trade.impact_events[1].duplicate(true)
        event_a.point=Vector2(float(event_a.point[0]),float(event_a.point[1]))
        event_b.point=Vector2(float(event_b.point[0]),float(event_b.point[1]))
        event_a.normal=Vector2(float(event_a.normal[0]),float(event_a.normal[1]))
        event_b.normal=Vector2(float(event_b.normal[0]),float(event_b.normal[1]))
        trade_mask_a=impact_mask(visual_probe,event_a)
        trade_mask_b=impact_mask(visual_probe,event_b)
        var mask_a:PackedByteArray=trade_mask_a.mask
        var mask_b:PackedByteArray=trade_mask_b.mask
        var center_a:Vector2=trade_mask_a.point
        var center_b:Vector2=trade_mask_b.point
        var normal_a:Vector2=trade_mask_a.normal
        var normal_b:Vector2=trade_mask_b.normal
        trade_mask_overlap=mask_overlap(mask_a,mask_b)
        trade_center_separation=center_a.distance_to(center_b)
        trade_normal_dot=normal_a.dot(normal_b)
    check(base.hit_events==1 and base.max_vfx_events_rendered==0,"Original Aura control remains available")
    check(base.world_state_hashes==integrated.world_state_hashes and base.world_state_hashes==reaction_only.world_state_hashes and base.world_state_hashes==vfx_only.world_state_hashes,"VFX and reaction toggles do not change Aura simulation")
    check(integrated.world_state_hashes==scalar_integrated.world_state_hashes,"Native and scalar compositor controls preserve identical combat simulation")
    check(integrated.rendered_pixel_hashes==scalar_integrated.rendered_pixel_hashes,"Native and scalar compositor produce identical full-scene pixels")
    check(integrated.hit_events==1 and integrated.max_vfx_events_rendered>0,"Confirmed hit drives Aura impact VFX")
    check(integrated.reaction_phases_by_slot[1].has("DOWN") and integrated.grounded_down_samples_by_slot[1]>0 and integrated.grounded_down_floor_gap_max_by_slot[1]==0,"Full-body DOWN silhouette reaches the floor after authoritative landing")
    check(reaction_only.max_vfx_events_rendered==0 and reaction_only.reaction_phases_by_slot[1].has("DOWN"),"Full-body reaction works with decorative VFX disabled")
    check(vfx_only.max_vfx_events_rendered>0 and vfx_only.reaction_phases_by_slot[1].is_empty(),"Decorative VFX works with reaction presentation disabled")
    check(integrated.inactive_cast_trail_frames_by_slot[0]>0 and integrated.remaining_cast_visuals==0,"Completed cast retains only its motion trail, then fully expires")
    check(trade.hit_events==2 and trade.max_aura_casts_rendered==2,"Simultaneous casts render both Aura hands")
    check(trade.max_hand_pixels_by_slot[0]>0 and trade.max_hand_pixels_by_slot[1]>0,"Both fighters have visible native energy hands")
    check(trade.max_aura_light_peak>0 and trade.max_aura_light_peak<=48,"Aura additive glow remains visible without washing out orange hand contrast")
    check(trade.floor_clean,"Aura raster stays above the floor")
    check(trade.max_vfx_events_rendered>=2 and trade.impact_events.size()==2 and trade.impact_events[0].id!=trade.impact_events[1].id and bool(trade.impact_events[0].normal_present) and bool(trade.impact_events[1].normal_present),"Both simultaneous confirmed contacts preserve distinct event IDs and actual contact normals")
    check(trade_center_separation>=8.0 and trade_normal_dot<=-.9 and int(trade_mask_a.seed)!=int(trade_mask_b.seed) and int(trade_mask_a.pixels)>0 and int(trade_mask_b.pixels)>0 and trade_mask_overlap<.75,"Simultaneous impact masks are spatially separated and directionally independent")
    check(trade.reaction_phases_by_slot[0].has("DOWN") and trade.reaction_phases_by_slot[1].has("DOWN") and trade.grounded_down_samples_by_slot[0]>0 and trade.grounded_down_samples_by_slot[1]>0 and trade.grounded_down_floor_gap_max_by_slot[0]==0 and trade.grounded_down_floor_gap_max_by_slot[1]==0,"Both simultaneous reactions independently reach grounded DOWN silhouettes")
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
        "native_light_compositor_available":probe.presenter.compositor!=null,
        "native_scalar_compositor_parity":compositor_ok,
        "custom_workshop_binding_loaded":int(custom_probe.bank.aura_hit.seed)==2799,
        "trade_impact_visual_separation":{"center_distance":trade_center_separation,"normal_dot":trade_normal_dot,"mask_overlap_ratio":trade_mask_overlap,"mask_pixels":[int(trade_mask_a.get("pixels",0)),int(trade_mask_b.get("pixels",0))]},
        "compositor_performance_comparison":{"native_active_p95_us":integrated.pixel_fx_composite_active_p95_us,"scalar_active_p95_us":scalar_integrated.pixel_fx_composite_active_p95_us,"native_vfx_p95_us":integrated.pixel_fx_render_p95_us,"scalar_vfx_p95_us":scalar_integrated.pixel_fx_render_p95_us},
        "scenarios":{"hit_base":base,"hit_integrated":integrated,"hit_scalar_compositor":scalar_integrated,"trade":trade,"reaction_only":reaction_only,"vfx_only":vfx_only,"block":block,"miss":miss},
        "failures":failures
    }
    var file:=FileAccess.open(output.path_join("metrics.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(metrics,"  "))
    file.close()
    print("AURA_VFX_027 ",JSON.stringify({"failures":failures,"trade":trade,"hit_integrated":integrated}))
    quit(0 if failures.is_empty() else 1)
