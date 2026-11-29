extends SceneTree

const Entry=preload("res://lab/unified_010/ability_entry.tscn")
const Profiles=preload("res://lab/ability_study_001/profiles.gd")
const Trace=preload("res://lab/aura_study_003/trace.gd")
const Presets=preload("res://addons/pixelfx/composer/preset.gd")
const Bindings=preload("res://addons/creature/vfx_bindings.gd")
const Catalog=preload("res://addons/creature/catalog.gd")
const FRAMES:int=180
const REPLAY_TICK:int=90

var failures:int=0
var app
var output_dir:String=""
var results:Array=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        push_error(message)

func digest(bytes:PackedByteArray)->String:
    var ctx:=HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(bytes)
    return ctx.finish().hex_encode()

func percentile(values:Array,p:float)->float:
    if values.is_empty():return 0.0
    var sorted:Array=values.duplicate()
    sorted.sort()
    var index:int=clampi(int(ceil(float(sorted.size()-1)*p)),0,sorted.size()-1)
    return float(sorted[index])

func setup_scene(gap:float)->void:
    app.gap=gap
    app.reset()
    app.set_process(false)
    app.set_physics_process(false)
    app.paused=true
    app.demo=false
    app.bot_enabled=false
    app.pending=[0,0]
    app.pending_ability=[false,false]

func find_hit_gap(action:String)->float:
    for gap in [96.0,80.0,64.0,52.0,40.0,32.0,24.0]:
        setup_scene(gap)
        var world=app.world
        for t in FRAMES:
            var pair:Array=Trace.ability_commands(t,"hit",action)
            world.step(pair[0],pair[1])
        for event in world.contacts:
            if str(event.get("attack",""))==action and str(event.get("result",""))=="hit":
                return gap
    return -1.0

func run_scenario(action:String,scenario:String,gap:float,capture:bool,other_action:String="",mirror:bool=false,replay:bool=false)->Dictionary:
    setup_scene(gap)
    var world=app.world
    var view=app.view
    view.ability_vfx_enabled=true
    view.ability_reaction_enabled=true
    var sim_times:Array=[]
    var render_times:Array=[]
    var frame_times:Array=[]
    var max_frame_us:int=0
    var hit_count:int=0
    var block_count:int=0
    var parry_count:int=0
    var miss_count:int=0
    var max_events:int=0
    var max_tracks:int=0
    var max_layers:int=0
    var max_particles:int=0
    var max_trails:int=0
    var max_entities:int=0
    var max_airborne:float=0.0
    var max_arc_height:float=0.0
    var max_wave_travel:float=0.0
    var projectile_released:bool=false
    var beam_active:bool=false
    var blade_active:bool=false
    var wave_grounded:bool=false
    var reaction_seen:bool=false
    var reaction_phases:Array=[[],[]]
    var airborne_samples:Array=[0,0]
    var airborne_seen:Array=[false,false]
    var landed_by_slot:Array=[false,false]
    var landing_x:Array=[0.0,0.0]
    var post_landing_slide:Array=[0.0,0.0]
    var movement_seen:bool=false
    var parity_checked:bool=false
    var parity_ok:bool=false
    var world_snapshot:PackedByteArray
    var view_snapshot:PackedByteArray
    var tail_inputs:Array=[]
    var tail_world_after:Array=[]
    var tail_pixel_hashes:Array=[]
    var frame_dir:String=output_dir.path_join(action+"-"+scenario)
    if capture:DirAccess.make_dir_recursive_absolute(frame_dir)
    var interaction:Dictionary=Profiles.DATA[action].interaction
    for t in FRAMES:
        var pair:Array=Trace.ability_commands(t,scenario,action,other_action,mirror)
        if replay and t==REPLAY_TICK:
            world_snapshot=world.save()
            view_snapshot=view.save_presentation()
        if replay and t>=REPLAY_TICK:
            tail_inputs.append(pair.duplicate(true))
        var started:int=Time.get_ticks_usec()
        world.step(pair[0],pair[1])
        var sim_us:int=Time.get_ticks_usec()-started
        for event in world.contacts:
            if int(event.get("tick",-2))!=world.tick-1:continue
            if str(event.get("attack",""))!=action and str(event.get("attack",""))!=other_action:continue
            if action=="beam_lance" and event.has("beam_base") and event.has("beam_end"):
                var beam_base:Vector2=event.beam_base
                var beam_end:Vector2=event.beam_end
                var contact_point:Vector2=event.point
                var segment:Vector2=beam_end-beam_base
                beam_active=beam_active or (is_equal_approx(segment.length(),float(interaction.length)) and is_zero_approx(segment.y) and contact_point.distance_to(Geometry2D.get_closest_point_to_segment(contact_point,beam_base,beam_end))<.001)
            match str(event.get("result","")):
                "hit":hit_count+=1
                "block":block_count+=1
                "parry":parry_count+=1
                "miss":miss_count+=1
        var verify_native_parity:bool=action=="energy_bolt" and scenario=="hit" and hit_count>0 and not parity_checked
        view.presenter.verify_compositor=verify_native_parity
        sim_times.append(sim_us)
        var after_step:PackedByteArray=world.save()
        started=Time.get_ticks_usec()
        var image:Image=view.render(world)
        var render_us:int=Time.get_ticks_usec()-started
        render_times.append(render_us)
        frame_times.append(sim_us+render_us)
        max_frame_us=maxi(max_frame_us,sim_us+render_us)
        check(image!=null and not image.is_empty(),"Unified Aura image renders: "+action+"/"+scenario)
        if image!=null:
            check(image.get_size()==Vector2i(792,420),"Unified Aura output keeps the 792x420 extended canvas")
            check(after_step==world.save(),"Aura presentation does not mutate the authoritative world: "+action)
            if replay and t>=REPLAY_TICK:
                tail_world_after.append(after_step)
                tail_pixel_hashes.append(digest(image.get_data()))
            if capture:
                var save_error:Error=image.save_png(frame_dir.path_join("frame_%03d.png"%t))
                check(save_error==OK,"Capture frame "+action+" "+str(t))
        max_events=maxi(max_events,view.presenter.active_events.size())
        max_tracks=maxi(max_tracks,view.presenter.ability_tracks.size())
        max_layers=maxi(max_layers,int(view.presenter.active_layers))
        max_particles=maxi(max_particles,int(view.presenter.particles))
        max_trails=maxi(max_trails,int(view.presenter.trail_segments))
        max_entities=maxi(max_entities,world.entities.size())
        for entity in world.entities:
            if str(entity.get("attack",""))!=action:continue
            var entity_position:Vector2=entity.get("p",Vector2.ZERO)
            var entity_origin:Vector2=entity.get("origin",Vector2.ZERO)
            if interaction.kind=="projectile" and bool(entity.get("detached",false)):
                projectile_released=true
                max_arc_height=maxf(max_arc_height,entity_origin.y-entity_position.y)
            elif interaction.kind=="wave" and bool(entity.get("detached",false)):
                wave_grounded=wave_grounded or is_zero_approx(entity_position.y)
                max_wave_travel=maxf(max_wave_travel,float(entity.get("travel",0.0)))
            elif interaction.kind=="beam":
                beam_active=beam_active or (int(entity.get("age",0))>=int(interaction.first) and int(entity.get("age",0))<=int(interaction.last))
            elif interaction.kind=="blade":
                blade_active=blade_active or (int(entity.get("age",0))>=int(interaction.first) and int(entity.get("age",0))<=int(interaction.last))
        for slot in 2:
            var phase:String=view.reaction_phase(slot)
            if not phase.is_empty():
                reaction_seen=true
                if not reaction_phases[slot].has(phase):reaction_phases[slot].append(phase)
            var airborne:bool=world.airborne(slot)
            if airborne:
                airborne_samples[slot]+=1
                airborne_seen[slot]=true
                if slot==1:
                    max_airborne=maxf(max_airborne,-float(world.actors[slot].y))
            elif airborne_seen[slot] and not landed_by_slot[slot]:
                landed_by_slot[slot]=true
                landing_x[slot]=world.root_x(slot)
            if landed_by_slot[slot] and not airborne:
                post_landing_slide[slot]=maxf(post_landing_slide[slot],absf(world.root_x(slot)-landing_x[slot]))
        for movement in world.ability_movement:
            if str(movement[2])==action and float(movement[3])>0.1:movement_seen=true
        if action=="impact_dash":
            for movement in world.full_dash_travel:
                if int(movement[1])==0 and float(movement[2])>0.1:movement_seen=true
        if verify_native_parity:
            if image!=null:
                check(view.presenter.compositor!=null and view.presenter.compositor.has_method("add_light_scaled"),"Native light compositor is available")
                check(view.presenter.native_compositor_used,"Native light compositor is exercised by the integrated frame")
                parity_ok=view.presenter.last_composite_parity
                check(parity_ok,"Native and scalar Aura/Ability compositor outputs match byte-for-byte")
            view.presenter.verify_compositor=false
            parity_checked=true
        if replay and t>=REPLAY_TICK:
            # State and pixel hashes are retained for deterministic presentation replay.
            pass
    var replay_ok:bool=true
    if replay:
        check(not world_snapshot.is_empty() and not view_snapshot.is_empty(),"World and presentation snapshots captured")
        world.restore(world_snapshot)
        var restored:bool=view.restore_presentation(view_snapshot)
        check(restored,"Aura presentation snapshot accepts matching profile/bank signatures")
        for i in tail_inputs.size():
            var pair:Array=tail_inputs[i]
            world.step(pair[0],pair[1])
            var replay_state:PackedByteArray=world.save()
            var replay_image:Image=view.render(world)
            var same_state:bool=replay_state==tail_world_after[i]
            var same_pixels:bool=replay_image!=null and digest(replay_image.get_data())==tail_pixel_hashes[i]
            replay_ok=replay_ok and same_state and same_pixels
        check(replay_ok,"Aura and ability VFX restore/replay is deterministic")
    var trade_events:Array=[]
    if scenario=="trade":
        for event in world.contacts:
            if str(event.get("result",""))=="hit" and (str(event.get("attack",""))==action or str(event.get("attack",""))==other_action):
                trade_events.append(event)
    var trade_same_tick:bool=false
    var trade_ids_distinct:bool=false
    var trade_normals_present:bool=false
    var trade_normal_dot:float=1.0
    var trade_center_distance:float=0.0
    if trade_events.size()>=2:
        var event_a:Dictionary=trade_events[0]
        var event_b:Dictionary=trade_events[1]
        var normal_a:Vector2=event_a.get("normal",Vector2.ZERO)
        var normal_b:Vector2=event_b.get("normal",Vector2.ZERO)
        normal_a=normal_a.normalized()
        normal_b=normal_b.normalized()
        var point_a:Vector2=event_a.get("point",Vector2.ZERO)
        var point_b:Vector2=event_b.get("point",Vector2.ZERO)
        trade_same_tick=int(event_a.get("tick",-1))==int(event_b.get("tick",-2))
        trade_ids_distinct=str(event_a.get("id",""))!=str(event_b.get("id","")) and int(event_a.get("entity",-1))!=int(event_b.get("entity",-2))
        trade_normals_present=bool(event_a.get("normal_present",false)) and bool(event_b.get("normal_present",false))
        trade_normal_dot=normal_a.dot(normal_b)
        trade_center_distance=point_a.distance_to(point_b)
    var result:Dictionary={
        "action":action,"scenario":scenario,"gap":gap,"frames":FRAMES,"captured":capture,
        "hits":hit_count,"blocks":block_count,"parries":parry_count,"misses":miss_count,
        "p95_sim_ms":percentile(sim_times,.95)/1000.0,
        "p95_render_ms":percentile(render_times,.95)/1000.0,
        "p95_frame_ms":percentile(frame_times,.95)/1000.0,
        "max_frame_ms":float(max_frame_us)/1000.0,
        "max_vfx_events":max_events,"max_ability_tracks":max_tracks,
        "max_active_layers":max_layers,"max_particles":max_particles,"max_trail_segments":max_trails,
        "max_entities":max_entities,"max_airborne_height":max_airborne,"max_projectile_arc":max_arc_height,
        "max_wave_travel":max_wave_travel,"projectile_released":projectile_released,
        "beam_active":beam_active,"blade_active":blade_active,"wave_grounded":wave_grounded,
        "reaction_seen":reaction_seen,"movement_seen":movement_seen,"native_scalar_parity":parity_ok,
        "replay_ok":replay_ok,"reaction_phases_by_slot":reaction_phases,
        "airborne_samples_by_slot":airborne_samples,"landed_by_slot":landed_by_slot,
        "post_landing_slide_by_slot":post_landing_slide,"trade_same_tick":trade_same_tick,
        "trade_ids_distinct":trade_ids_distinct,"trade_normals_present":trade_normals_present,
        "trade_normal_dot":trade_normal_dot,"trade_center_distance":trade_center_distance
    }
    return result

func _run()->void:
    root.size=Vector2i(960,540)
    var configured:String=OS.get_environment("AURA_028_OUTPUT")
    if configured.is_empty():
        var args:PackedStringArray=OS.get_cmdline_user_args()
        configured=args[0] if not args.is_empty() else ProjectSettings.globalize_path("user://unified_aura_028")
    output_dir=configured
    DirAccess.make_dir_recursive_absolute(output_dir)
    app=Entry.instantiate()
    root.add_child(app)
    await process_frame
    app.set_process(false)
    app.set_physics_process(false)
    app.view.extended=false
    setup_scene(96.0)
    var standard_image:Image=app.view.render(app.world)
    check(app.view.density==3 and app.view.presenter.scale==3 and app.view.presenter.painter.width==264 and standard_image!=null and standard_image.get_size()==Vector2i(792,360),"Aura compositor follows the standard 3x Character canvas")
    app.view.extended=true
    setup_scene(96.0)
    var extended_image:Image=app.view.render(app.world)
    check(app.view.density==2 and app.view.presenter.scale==2 and app.view.presenter.painter.width==396 and extended_image!=null and extended_image.get_size()==Vector2i(792,420),"Aura compositor follows the extended 2x Character canvas")
    setup_scene(420.0)
    var wide_image:Image=app.view.render(app.world)
    check(app.view.density==1 and app.view.presenter.scale==1 and app.view.presenter.painter.width==792 and wide_image!=null and wide_image.get_size()==Vector2i(792,420),"Aura compositor follows the wide 1x Character camera")
    setup_scene(96.0)
    check(app.ability_mode,"Aura 0.28 entry uses the Unified Combat scene")
    check(app.view.composer_fist_enabled and app.stage.composer_fist_enabled,"Aura entry routes fist presentation to the Composer")
    check(Profiles.ACTIONS.size()==7 and Profiles.DATA.size()==7,"Seven authored combat abilities registered")
    check(Presets.AURA_ROLES.size()==5 and Presets.ABILITY_ROLES.size()==14,"Aura and ability role banks complete")
    check(Bindings.ROLES.size()>=19,"VFX bindings expose Aura and ability roles")
    for role in Presets.AURA_ROLES:
        check(Bindings.ROLES.has(role) and app.view.presenter.bank.has(role),"Aura role bound: "+role)
    for role in Presets.ABILITY_ROLES:
        check(Bindings.ROLES.has(role) and app.view.presenter.bank.has(role),"Ability role bound: "+role)
    var combat_entries:int=0
    for entry in Catalog.builtins():
        if str(entry.id).begins_with("combat_"):combat_entries+=1
    check(combat_entries==7,"VFX Workshop catalogue exposes all seven combat profiles")
    for i in 31:check(Presets.valid(Presets.demo(i)),"VFX demo preset valid: "+str(i))
    check(app.view.presenter.compositor!=null and app.view.presenter.accelerated,"Native PixelFX renderer and compositor enabled")

    var total_frame_p95:float=0.0
    for action in Profiles.ACTIONS:
        var gap:float=find_hit_gap(action)
        check(gap>0.0,"Reachable hit lane for "+action)
        if gap<=0.0:continue
        var replay:bool=action=="energy_bolt"
        var result:Dictionary=run_scenario(action,"hit",gap,true,"",false,replay)
        results.append(result)
        check(int(result.hits)>0,"Unified resolver confirms hit for "+action)
        check(int(result.max_vfx_events)>0 and int(result.max_ability_tracks)>0,"Aura/ability VFX tracks render for "+action)
        total_frame_p95=maxf(total_frame_p95,float(result.p95_frame_ms))
        if action in ["impact_dash","electric_breakthrough"]:
            check(bool(result.movement_seen),"Authored movement budget is consumed for "+action)
        if action=="energy_bolt" or action=="vortex_orb":
            check(bool(result.projectile_released),"Projectile release is visible for "+action)
        if action=="vortex_orb":
            check(float(result.max_projectile_arc)>0.5,"Vortex Comet follows an upward arc")
        if action=="ground_breaker":
            check(bool(result.wave_grounded) and float(result.max_wave_travel)>0.0,"Faultline Breaker travels along the ground")
            check(bool(result.reaction_seen) and result.reaction_phases_by_slot[1].has("DOWN"),"Faultline Breaker drives Impact Landing presentation")
            check(int(result.airborne_samples_by_slot[1])>0 and bool(result.landed_by_slot[1]) and float(result.post_landing_slide_by_slot[1])>=1.0,"Faultline Breaker launches, lands and slides the target")
        if action=="electric_breakthrough":
            check(bool(result.reaction_seen) and result.reaction_phases_by_slot[1].has("DOWN"),"Electric Breakthrough drives Impact Landing presentation")
            check(int(result.airborne_samples_by_slot[1])>0 and bool(result.landed_by_slot[1]) and float(result.post_landing_slide_by_slot[1])>=1.0,"Electric Breakthrough launches, lands and slides the target")
        if action=="beam_lance":check(bool(result.beam_active),"Solar Beam Lance uses a live segment")
        if action=="energy_blade":check(bool(result.blade_active),"Crescent Rift uses a swept blade")

    var bolt_gap:float=find_hit_gap("energy_bolt")
    var block_result:Dictionary=run_scenario("energy_bolt","block",bolt_gap,false)
    results.append(block_result)
    check(int(block_result.blocks)>0 and int(block_result.hits)==0,"Guard resolves the ability as a block")
    var miss_result:Dictionary=run_scenario("vortex_orb","miss",160.0,false)
    results.append(miss_result)
    check(int(miss_result.misses)>0 and int(miss_result.hits)==0,"Out-of-range projectile resolves as a miss")
    var trade_result:Dictionary=run_scenario("electric_breakthrough","trade",52.0,true,"electric_breakthrough",true)
    results.append(trade_result)
    check(int(trade_result.hits)==2 and bool(trade_result.trade_same_tick),"Simultaneous Electric Breakthrough abilities resolve on the same tick")
    check(bool(trade_result.trade_ids_distinct) and bool(trade_result.trade_normals_present) and float(trade_result.trade_normal_dot)<=-.9,"Simultaneous ability contacts preserve distinct entities and opposite contact normals")
    check(float(trade_result.trade_center_distance)>=8.0,"Simultaneous ability contact points remain spatially distinct")
    check(int(trade_result.airborne_samples_by_slot[0])>0 and int(trade_result.airborne_samples_by_slot[1])>0 and bool(trade_result.landed_by_slot[0]) and bool(trade_result.landed_by_slot[1]),"Both simultaneous heavy hits launch and land independently")
    check(trade_result.reaction_phases_by_slot[0].has("DOWN") and trade_result.reaction_phases_by_slot[1].has("DOWN") and trade_result.reaction_phases_by_slot[0].has("RECOVER") and trade_result.reaction_phases_by_slot[1].has("RECOVER"),"Both simultaneous Impact Landing reactions reach DOWN and RECOVER")
    check(float(trade_result.post_landing_slide_by_slot[0])>=1.0 and float(trade_result.post_landing_slide_by_slot[1])>=1.0,"Both simultaneous heavy reactions preserve post-landing slide")
    for result in results:total_frame_p95=maxf(total_frame_p95,float(result.p95_frame_ms))
    check(total_frame_p95<=16.667,"Aura + ability 95th-percentile simulation/render budget stays within 60 FPS")

    var manifest:Dictionary={"frames_per_scenario":FRAMES,"scenarios":[]}
    for result in results:
        if bool(result.get("captured",false)):manifest.scenarios.append(str(result.action)+"-"+str(result.scenario))
    var manifest_file:=FileAccess.open(output_dir.path_join("manifest.json"),FileAccess.WRITE)
    check(manifest_file!=null,"Write integrated Aura media manifest")
    if manifest_file!=null:
        manifest_file.store_string(JSON.stringify(manifest,"  "))
        manifest_file.close()
    var metrics:Dictionary={"candidate":"Unified Aura + Ability 0.28","frames_per_scenario":FRAMES,"actions":Profiles.ACTIONS,"results":results,"p95_frame_ms_max":total_frame_p95,"failures":failures}
    var file:=FileAccess.open(output_dir.path_join("metrics.json"),FileAccess.WRITE)
    check(file!=null,"Write integrated Aura metrics")
    if file!=null:
        metrics.failures=failures
        file.store_string(JSON.stringify(metrics,"  "))
        file.close()
    print("Unified Aura 0.28 metrics: ",JSON.stringify(metrics))
    print("Unified Aura 0.28 failures: ",failures)
    app.queue_free()
    quit(0 if failures==0 else 1)
