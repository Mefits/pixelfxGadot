extends SceneTree
const W=preload("res://lab/aura_study_003/world.gd")
const V=preload("res://lab/aura_study_003/view.gd")
const T=preload("res://lab/aura_study_003/trace.gd")
const ABILITY_TICKS:int=180
const P=preload("res://addons/pixelfx/composer/preset.gd")
const B=preload("res://addons/creature/vfx_bindings.gd")
const Presenter=preload("res://lab/aura_study_003/presentation.gd")
const Profiles=preload("res://lab/ability_study_001/profiles.gd")
const CreatureAbility=preload("res://addons/creature/ability.gd")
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
    return int(sorted[mini(sorted.size()-1,maxi(0,ceili(sorted.size()*.95)-1))])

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

func impact_mask(presenter,event:Dictionary,role:String="aura_hit")->Dictionary:
    var preset:Dictionary=presenter.bank.get(role,presenter.bank.aura_hit)
    var visual:Dictionary=presenter.event_visual(event,preset,2,VFX_OFFSET)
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

func find_hit_gap(action:String)->float:
    # Prefer the longest real reachable lane so the showcase demonstrates
    # projectile travel and attack trajectory instead of collapsing to melee.
    for gap in [96.0,80.0,64.0,52.0,40.0,32.0,24.0]:
        var world=W.new(gap,1)
        for t in ABILITY_TICKS:
            var pair:Array=T.ability_commands(t,"hit",action)
            world.step(pair[0],pair[1])
        for event in world.contacts:
            if String(event.get("attack",""))==action and String(event.get("result",""))=="hit":return gap
    return -1.0

func trace(scenario:String,gap:float,vfx:bool,reaction:bool,capture:String,replay:bool=false,scalar_compositor:bool=false,action:String="",other_action:String="",replay_points:Array=[],mirror:bool=false)->Dictionary:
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
    var diagnostic_render_times:Array=[]
    var body_times:Array=[]
    var aura_times:Array=[]
    var aura_native_times:Array=[]
    var aura_geometry_times:Array=[]
    var aura_geometry_update_times:Array=[]
    var ability_contact_times:Array=[]
    var update_times:Array=[]
    var ability_update_times:Array=[]
    var vfx_times:Array=[]
    var vfx_total_times:Array=[]
    var ability_vfx_times:Array=[]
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
    var max_diagnostic_render_us:int=0
    var max_aura_light_peak:int=0
    var max_ability_entities:int=0
    var max_ability_tracks_rendered:int=0
    var max_pixels:Array=[0,0]
    var floor_clean:bool=true
    var phases:Array=[[],[]]
    var previous_reaction_phase:Array=["",""]
    var recovery_started_tick:Array=[-1,-1]
    var recovery_completed_tick:Array=[-1,-1]
    var ability_track_observations:Array=[{},{}]
    var charge_seed_observations:Array=[-1,-1]
    var cast_seed_observations:Array=[-1,-1]
    var grounded_down_samples:Array=[0,0]
    var grounded_down_floor_gap_max:Array=[0,0]
    var inactive_cast_trail_frames:Array=[0,0]
    var airborne_samples:Array=[0,0]
    var max_airborne_height:Array=[0.0,0.0]
    var was_airborne:Array=[false,false]
    var landed_x:Array=[null,null]
    var slide_distance:Array=[0.0,0.0]
    var timer_started:int=0
    for t in ABILITY_TICKS:
        var pair:Array=T.commands(t,scenario) if action.is_empty() else T.ability_commands(t,scenario,action,other_action,mirror)
        if replay:
            timer_started=Time.get_ticks_usec()
            world_before.append(world.save())
            world_save_times.append(Time.get_ticks_usec()-timer_started)
            timer_started=Time.get_ticks_usec()
            view_before.append(view.save_presentation())
            presentation_save_times.append(Time.get_ticks_usec()-timer_started)
            inputs.append(pair.duplicate(true))
        var prior_fist_events:int=world.fist_events.size()
        var prior_ability_contacts:int=world.contacts.size()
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
        # Expensive per-pixel Aura probes are correctness instrumentation, not
        # gameplay rendering. Sample one cast frame and each resolved event;
        # keep them out of the P95 frame-budget population.
        view.diagnostics_enabled=t==T.CAST_TICK+4 or world.fist_events.size()>prior_fist_events or world.contacts.size()>prior_ability_contacts
        var image:Image=view.render(world)
        var render_us:int=Time.get_ticks_usec()-timer_started
        if view.diagnostics_enabled:
            diagnostic_render_times.append(render_us)
            max_diagnostic_render_us=maxi(max_diagnostic_render_us,render_us)
        else:
            render_times.append(render_us)
            frame_cpu_times.append(sim_us+render_us)
        body_times.append(view.body_us)
        aura_times.append(view.aura_us)
        aura_native_times.append(view.native_aura_us)
        aura_geometry_times.append(view.aura_geometry_us)
        aura_geometry_update_times.append(world.aura_geometry_update_us)
        ability_contact_times.append(world.ability_contact_us)
        update_times.append(view.reaction_us)
        ability_update_times.append(view.ability_update_us)
        vfx_times.append(view.pixel_fx_draw_us)
        vfx_total_times.append(view.vfx_us)
        ability_vfx_times.append(view.ability_vfx_us)
        composite_times.append(view.composite_us)
        if view.composite_us>0:composite_active_times.append(view.composite_us)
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
        max_ability_entities=maxi(max_ability_entities,world.entities.size())
        max_ability_tracks_rendered=maxi(max_ability_tracks_rendered,view.ability_tracks_rendered)
        if view.diagnostics_enabled:
            for slot in 2:max_pixels[slot]=maxi(max_pixels[slot],int(view.active_pixels_by_slot[slot]))
            floor_clean=floor_clean and view.floor_clean
            max_aura_probe_us=maxi(max_aura_probe_us,view.aura_probe_us)
            max_aura_light_peak=maxi(max_aura_light_peak,view.aura_light_peak)
        view.diagnostics_enabled=false
        for slot in 2:
            if world.airborne(slot):
                airborne_samples[slot]+=1
                max_airborne_height[slot]=maxf(max_airborne_height[slot],-float(world.actors[slot].y))
                was_airborne[slot]=true
            elif was_airborne[slot] and landed_x[slot]==null:
                landed_x[slot]=float(world.actors[slot].x)
            elif landed_x[slot]!=null:
                slide_distance[slot]=maxf(slide_distance[slot],absf(float(world.actors[slot].x)-float(landed_x[slot])))
            var phase:String=view.reaction_phase(slot)
            if not phase.is_empty() and not phases[slot].has(phase):phases[slot].append(phase)
            if phase=="RECOVER" and recovery_started_tick[slot]<0:recovery_started_tick[slot]=t
            if previous_reaction_phase[slot]=="RECOVER" and phase.is_empty() and recovery_completed_tick[slot]<0:recovery_completed_tick[slot]=t
            previous_reaction_phase[slot]=phase
            if phase=="DOWN" and int(view.reaction_floor_gap[slot])>=0:
                grounded_down_samples[slot]+=1
                grounded_down_floor_gap_max[slot]=maxi(grounded_down_floor_gap_max[slot],int(view.reaction_floor_gap[slot]))
            var visual_cast:Dictionary=view.presenter.casts[slot]
            if not visual_cast.is_empty():
                var charge_preset:Dictionary=visual_cast.get("charge_preset",{})
                var cast_preset:Dictionary=visual_cast.get("cast_preset",{})
                if not charge_preset.is_empty():charge_seed_observations[slot]=int(charge_preset.get("seed",-1))
                if not cast_preset.is_empty():cast_seed_observations[slot]=int(cast_preset.get("seed",-1))
            if world.casts[slot].is_empty() and not visual_cast.is_empty() and not bool(visual_cast.active) and view.presenter.trail_segments>0:
                inactive_cast_trail_frames[slot]+=1
        for track in view.presenter.ability_tracks.values():
            var track_owner:int=int(track.owner)
            if track_owner<0 or track_owner>1:continue
            var hand_samples:PackedVector2Array=track.anchor_samples.get("hand",PackedVector2Array())
            if hand_samples.is_empty():continue
            var first:Vector2=hand_samples[0]
            var last:Vector2=hand_samples[hand_samples.size()-1]
            ability_track_observations[track_owner]={"seed":int(track.seed),"entity_id":int(track.entity_id),"start":[first.x,first.y],"end":[last.x,last.y],"samples":hand_samples.size()}
        if not capture.is_empty():
            timer_started=Time.get_ticks_usec()
            check(image.save_png(output.path_join("%s-%03d.png"%[capture,t]))==OK,"Godot PNG write "+scenario)
            png_times.append(Time.get_ticks_usec()-timer_started)
    var replay_checks:int=0
    if replay:
        var checkpoints:Array=replay_points if not replay_points.is_empty() else [13,50,90,150]
        for at in checkpoints:
            timer_started=Time.get_ticks_usec()
            world.restore(world_before[at])
            world_restore_times.append(Time.get_ticks_usec()-timer_started)
            timer_started=Time.get_ticks_usec()
            view.restore_presentation(view_before[at])
            presentation_restore_times.append(Time.get_ticks_usec()-timer_started)
            for t in range(at,ABILITY_TICKS):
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
    var ability_events:Array=[]
    var ability_hits:int=0
    var ability_blocks:int=0
    var ability_misses:int=0
    for event in world.contacts:
        var attack:String=String(event.get("attack",""))
        if not Profiles.has_action(attack):continue
        if not action.is_empty() and attack!=action and attack!=other_action:continue
        match String(event.get("result","")):
            "hit":ability_hits+=1
            "block","parry":ability_blocks+=1
            "miss","evade":ability_misses+=1
        var point:Vector2=Vector2(event.get("point",Vector2.ZERO))
        var normal:Vector2=Vector2(event.get("normal",Vector2.RIGHT))
        ability_events.append({"id":String(event.get("id","")),"tick":int(event.get("tick",0)),"attacker":int(event.get("attacker",0)),"target":int(event.get("target",0)),"attack":attack,"result":String(event.get("result","")),"entity":int(event.get("entity",-1)),"point":[point.x,point.y],"normal":[normal.x,normal.y],"normal_present":event.has("normal")})
    var remaining_cast_visuals:int=0
    for visual_cast in view.presenter.casts:
        if not visual_cast.is_empty():remaining_cast_visuals+=1
    var final_reaction_phases:Array=[]
    for slot in 2:final_reaction_phases.append(view.reaction_phase(slot))
    var result:Dictionary={
        "scenario":scenario,
        "attack":action,
        "other_attack":other_action,
        "mirror":mirror,
        "gap":gap,
        "vfx_enabled":vfx,
        "reaction_enabled":reaction,
        "compositor_mode":"scalar" if scalar_compositor else "native",
        "hit_events":hit_count,
        "block_events":block_count,
        "miss_events":miss_count,
        "ability_hit_events":ability_hits,
        "ability_block_events":ability_blocks,
        "ability_miss_events":ability_misses,
        "ability_events":ability_events,
        "ability_phase_ticks":Profiles.phase_ticks(action) if not action.is_empty() else {},
        "ability_event_tick":int(ability_events[0].tick) if not ability_events.is_empty() else -1,
        "ability_lifecycle":world.lifecycle.duplicate(true),
        "max_ability_entities":max_ability_entities,
        "max_ability_tracks_rendered":max_ability_tracks_rendered,
        "remaining_ability_entities":world.entities.size(),
        "remaining_ability_tracks":view.presenter.ability_tracks.size(),
        "max_aura_casts_rendered":max_aura_casts,
        "max_vfx_events_rendered":max_vfx_events,
        "max_active_layers":max_active_layers,
        "max_particles":max_particles,
        "max_trail_segments":max_trail_segments,
        "max_hand_pixels_by_slot":max_pixels,
        "max_aura_light_peak":max_aura_light_peak,
        "floor_clean":floor_clean,
        "reaction_phases_by_slot":phases,
        "final_reaction_phases":final_reaction_phases,
        "reaction_recovery_started_tick_by_slot":recovery_started_tick,
        "reaction_recovery_completed_tick_by_slot":recovery_completed_tick,
        "ability_track_observations_by_owner":ability_track_observations,
        "aura_charge_seeds_by_slot":charge_seed_observations,
        "aura_cast_seeds_by_slot":cast_seed_observations,
        "grounded_down_samples_by_slot":grounded_down_samples,
        "grounded_down_floor_gap_max_by_slot":grounded_down_floor_gap_max,
        "inactive_cast_trail_frames_by_slot":inactive_cast_trail_frames,
        "airborne_samples_by_slot":airborne_samples,
        "max_airborne_height_by_slot":max_airborne_height,
        "post_landing_slide_by_slot":slide_distance,
        "landed_by_slot":[absf(float(world.actors[0].y))<.001 and absf(float(world.actors[0].vy))<.001,absf(float(world.actors[1].y))<.001 and absf(float(world.actors[1].vy))<.001],
        "remaining_cast_visuals":remaining_cast_visuals,
        "impact_events":impact_events,
        "world_state_hashes":world_hashes,
        "rendered_pixel_hashes":pixel_hashes,
        "simulation_p95_us":p95(sim_times),
        "body_raster_p95_us":p95(body_times),
        "native_aura_p95_us":p95(aura_native_times),
        "aura_geometry_p95_us":p95(aura_geometry_times),
        "aura_geometry_update_p95_us":p95(aura_geometry_update_times),
        "aura_total_p95_us":p95(aura_times),
        "ability_contact_geometry_p95_us":p95(ability_contact_times),
        "aura_diagnostic_max_us":max_aura_probe_us,
        "diagnostic_render_p95_us":p95(diagnostic_render_times),
        "diagnostic_render_max_us":max_diagnostic_render_us,
        "presentation_update_p95_us":p95(update_times),
        "ability_presentation_update_p95_us":p95(ability_update_times),
        "pixel_fx_render_p95_us":p95(vfx_times),
        "pixel_fx_total_p95_us":p95(vfx_total_times),
        "ability_track_render_p95_us":p95(ability_vfx_times),
        "pixel_fx_composite_p95_us":p95(composite_times),
        "pixel_fx_composite_active_p95_us":p95(composite_active_times),
        "godot_render_p95_us":p95(render_times),
        "png_write_p95_us":p95(png_times),
        "world_snapshot_save_p95_us":p95(world_save_times),
        "presentation_snapshot_save_p95_us":p95(presentation_save_times),
        "world_snapshot_restore_p95_us":p95(world_restore_times),
        "presentation_snapshot_restore_p95_us":p95(presentation_restore_times),
        "sim_plus_render_p95_us":p95(frame_cpu_times),
        "frame_budget_ms":16.67,
        "frame_budget_pass":float(p95(frame_cpu_times))/1000.0<=16.67,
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
    check(load("res://lab/main.tscn") is PackedScene,"Workspace launcher scene loads")
    check(load("res://lab/aura_study_003/scene.tscn") is PackedScene,"Aura Ability manual stand scene loads")
    var launcher_script=load("res://lab/main.gd")
    var ability_entry_found:bool=false
    if launcher_script!=null:
        for section in launcher_script.SECTIONS:
            for item in section.items:
                if String(item[0])=="E" and String(item[3])=="aura_study_003/scene":ability_entry_found=true
    check(ability_entry_found,"Main launcher exposes Aura Ability 0.28 on E")
    check(probe.presenter.accelerated,"PixelFX native Composer acceleration enabled")
    var compositor_ok:bool=compositor_parity()
    check(probe.presenter.bank.size()==P.AURA_ROLES.size()+P.ABILITY_ROLES.size(),"Aura and ability Composer role banks loaded")
    check(Profiles.DATA.size()==7,"Seven distinct Ability archetypes are registered")
    for action in Profiles.DATA:
        var authored:Dictionary=Profiles.motion_profile(action)
        var compiled:Dictionary=Profiles.compile_clip(action)
        check(CreatureAbility.valid(authored),"Authored phase profile valid "+String(action))
        check(not compiled.is_empty() and compiled.frames.size()==int(Profiles.DATA[action].motion.length) and compiled.markers.is_empty() and not bool(compiled.loop),"Authored 60 Hz motion clip compiled with the intended length and no duplicate strike markers "+String(action))
    var electric_ticks:Dictionary=Profiles.phase_ticks("electric_breakthrough")
    check(electric_ticks=={"charge_end":29,"dash_end":56,"contact_end":64,"recovery_end":85},"Electric Breakthrough 0.26 phase timing is preserved")
    var electric_visual:Dictionary=P.ability_demo("electric")
    var electric_anchors:Array=[]
    for layer in electric_visual.layers:electric_anchors.append(String(layer.anchor))
    check(P.valid(electric_visual) and electric_anchors.has("shoulder_near") and electric_anchors.has("elbow_near"),"Electric Breakthrough 0.26 keeps shoulder/elbow accents in the Composer preset")
    # Prove that presets saved by VFX Workshop are consumed by the Aura adapter.
    var previous:Dictionary=B.load_bank()
    var custom:Dictionary=P.aura_demo("aura_hit")
    custom.seed=2799
    var custom_ability:Dictionary=P.ability_demo("bolt")
    custom_ability.seed=2899
    var custom_bank:Dictionary=previous.duplicate(true)
    custom_bank["aura_hit"]=custom
    custom_bank["ability_bolt"]=custom_ability
    check(B.save_bank(custom_bank),"Save custom Aura and Ability Composer bindings")
    var custom_probe=Presenter.new()
    check(int(custom_probe.bank.aura_hit.seed)==2799,"Aura presenter loads Workshop-bound event preset")
    check(int(custom_probe.bank.ability_bolt.seed)==2899,"Ability presenter loads Workshop-bound ability preset")
    check(B.save_bank(previous),"Restore previous VFX binding bank")

    var base:Dictionary=trace("hit",52.0,false,false,"hit-base",false)
    var integrated:Dictionary=trace("hit",52.0,true,true,"hit-integrated",true)
    var scalar_integrated:Dictionary=trace("hit",52.0,true,true,"",false,true)
    var trade:Dictionary=trace("trade",52.0,true,true,"trade",true)
    var reaction_only:Dictionary=trace("hit",52.0,false,true,"",false)
    var vfx_only:Dictionary=trace("hit",52.0,true,false,"",false)
    var block:Dictionary=trace("block",52.0,true,true,"block",false)
    var miss:Dictionary=trace("miss",T.MISS_GAP,true,true,"miss",false)

    var ability_scenarios:Dictionary={}
    var ability_gaps:Dictionary={}
    var ability_misses:Dictionary={}
    var ability_actions:Array=["energy_bolt","energy_blade","impact_dash","electric_breakthrough","beam_lance","vortex_orb","ground_breaker"]
    var slugs:Dictionary={"energy_bolt":"bolt","energy_blade":"blade","impact_dash":"dash","electric_breakthrough":"electric","beam_lance":"beam","vortex_orb":"vortex","ground_breaker":"wave"}
    for action in ability_actions:
        var gap:float=find_hit_gap(String(action))
        check(gap>0.0,"Ability geometry finds a real hit range "+String(action))
        if gap<0.0:gap=52.0
        ability_gaps[action]=gap
        var slug:String=String(slugs[action])
        var hit:Dictionary=trace("hit",gap,true,true,"ability-"+slug,true,false,String(action),"",[13,90,150])
        ability_scenarios["ability_"+slug]=hit
        check(hit.ability_hit_events==1 and hit.ability_events.size()==1,"Ability produces one confirmed contact "+String(action))
        check(hit.ability_events.size()==1 and bool(hit.ability_events[0].normal_present),"Ability contact preserves actual directional normal "+String(action))
        check(hit.max_ability_tracks_rendered>0 and hit.max_vfx_events_rendered>0,"Ability renders a live Composer trajectory and contact effect "+String(action))
        check(hit.max_aura_casts_rendered>0 and int(hit.max_hand_pixels_by_slot[0])>0,"Ability forms the true orange Aura hand on its authored hand trajectory "+String(action))
        check(hit.remaining_ability_entities==0 and hit.remaining_ability_tracks==0 and hit.remaining_cast_visuals==0,"Ability entities, orange hand casts and Composer trails clean up "+String(action))
        check(hit.reaction_phases_by_slot[1].has("RECOVER") and int(hit.reaction_recovery_completed_tick_by_slot[1])>=0 and hit.final_reaction_phases[1]=="","Ability reaction completes grounded, non-fixed recovery "+String(action))
        check(hit.rollback_pixel_checks>0 and hit.frame_budget_pass,"Ability rollback and 60 FPS frame budget "+String(action))
        var failed:Dictionary=trace("miss",180.0,true,true,"",false,false,String(action))
        ability_misses["miss_"+slug]=failed
        check(failed.ability_miss_events==1 and failed.ability_hit_events==0,"Ability miss expires without a false contact "+String(action))
        check(failed.remaining_ability_entities==0 and failed.remaining_ability_tracks==0 and failed.remaining_cast_visuals==0,"Missed ability fully cleans up "+String(action))

    var bolt_gap:float=float(ability_gaps.energy_bolt)
    var ability_scalar:Dictionary=trace("hit",bolt_gap,true,true,"",false,true,"energy_bolt")
    var ability_vfx_off:Dictionary=trace("hit",bolt_gap,false,true,"",false,false,"energy_bolt")
    var ability_reaction_off:Dictionary=trace("hit",bolt_gap,true,false,"",false,false,"energy_bolt")
    var ability_block:Dictionary=trace("block",bolt_gap,true,true,"",false,false,"energy_bolt")
    var ability_mirror:Dictionary=trace("hit",bolt_gap,true,true,"",false,false,"energy_bolt","",[],true)
    var ability_trade:Dictionary=trace("trade",52.0,true,true,"ability-trade",true,false,"electric_breakthrough","",[13,90,150])
    check(ability_scenarios.ability_bolt.world_state_hashes==ability_vfx_off.world_state_hashes and ability_scenarios.ability_bolt.world_state_hashes==ability_reaction_off.world_state_hashes,"Ability VFX and reaction can be disabled independently without changing authority")
    check(ability_scenarios.ability_bolt.rendered_pixel_hashes==ability_scalar.rendered_pixel_hashes,"Native and scalar compositing preserve full ability-scene pixel parity")
    check(ability_vfx_off.max_ability_tracks_rendered==0 and ability_vfx_off.ability_hit_events==1,"Ability hit remains authoritative with decorative VFX disabled")
    check(ability_reaction_off.reaction_phases_by_slot[1].is_empty() and ability_reaction_off.ability_hit_events==1,"Ability VFX remains visible without reaction presentation")
    check(ability_block.ability_block_events==1 and ability_block.ability_hit_events==0 and ability_block.reaction_phases_by_slot[1].is_empty(),"Ability block does not become a hit or knockdown")
    check(ability_mirror.ability_hit_events==1 and int(ability_mirror.ability_events[0].attacker)==1,"Ability geometry and presentation work for mirrored fighter slot")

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
    var ability_mask_a:Dictionary={"seed":0,"pixels":0}
    var ability_mask_b:Dictionary={"seed":0,"pixels":0}
    var ability_mask_overlap:float=1.0
    var ability_center_separation:float=0.0
    var ability_normal_dot:float=1.0
    var ability_trade_same_tick:bool=false
    var ability_trade_ids_distinct:bool=false
    var ability_trade_normals_present:bool=false
    if ability_trade.ability_events.size()>=2:
        var event_a:Dictionary=ability_trade.ability_events[0].duplicate(true)
        var event_b:Dictionary=ability_trade.ability_events[1].duplicate(true)
        event_a.point=Vector2(float(event_a.point[0]),float(event_a.point[1]))
        event_b.point=Vector2(float(event_b.point[0]),float(event_b.point[1]))
        event_a.normal=Vector2(float(event_a.normal[0]),float(event_a.normal[1]))
        event_b.normal=Vector2(float(event_b.normal[0]),float(event_b.normal[1]))
        ability_mask_a=impact_mask(visual_probe,event_a,"ability_hit_electric")
        ability_mask_b=impact_mask(visual_probe,event_b,"ability_hit_electric")
        var ability_a:PackedByteArray=ability_mask_a.mask
        var ability_b:PackedByteArray=ability_mask_b.mask
        var ability_point_a:Vector2=ability_mask_a.point
        var ability_point_b:Vector2=ability_mask_b.point
        var ability_normal_a:Vector2=ability_mask_a.normal
        var ability_normal_b:Vector2=ability_mask_b.normal
        ability_mask_overlap=mask_overlap(ability_a,ability_b)
        ability_center_separation=ability_point_a.distance_to(ability_point_b)
        ability_normal_dot=ability_normal_a.dot(ability_normal_b)
        ability_trade_same_tick=int(event_a.tick)==int(event_b.tick)
        ability_trade_ids_distinct=String(event_a.id)!=String(event_b.id) and int(event_a.entity)!=int(event_b.entity)
        ability_trade_normals_present=bool(event_a.normal_present) and bool(event_b.normal_present)
    var track_a:Dictionary=ability_trade.ability_track_observations_by_owner[0]
    var track_b:Dictionary=ability_trade.ability_track_observations_by_owner[1]
    var track_start_a:Vector2=Vector2.ZERO
    var track_start_b:Vector2=Vector2.ZERO
    var track_end_a:Vector2=Vector2.ZERO
    var track_end_b:Vector2=Vector2.ZERO
    if not track_a.is_empty():
        var start_a:Array=track_a.get("start",[])
        var end_a:Array=track_a.get("end",[])
        if start_a.size()==2 and end_a.size()==2:
            track_start_a=Vector2(float(start_a[0]),float(start_a[1]))
            track_end_a=Vector2(float(end_a[0]),float(end_a[1]))
    if not track_b.is_empty():
        var start_b:Array=track_b.get("start",[])
        var end_b:Array=track_b.get("end",[])
        if start_b.size()==2 and end_b.size()==2:
            track_start_b=Vector2(float(start_b[0]),float(start_b[1]))
            track_end_b=Vector2(float(end_b[0]),float(end_b[1]))
    var track_direction_a:Vector2=(track_end_a-track_start_a).normalized()
    var track_direction_b:Vector2=(track_end_b-track_start_b).normalized()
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
    check(int(trade.aura_charge_seeds_by_slot[0])>=0 and int(trade.aura_charge_seeds_by_slot[1])>=0 and int(trade.aura_charge_seeds_by_slot[0])!=int(trade.aura_charge_seeds_by_slot[1]) and int(trade.aura_cast_seeds_by_slot[0])>=0 and int(trade.aura_cast_seeds_by_slot[1])>=0 and int(trade.aura_cast_seeds_by_slot[0])!=int(trade.aura_cast_seeds_by_slot[1]),"Both simultaneous Aura charges and casts use independent deterministic seeds")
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
    check(ability_trade.ability_hit_events==2 and ability_trade.ability_events.size()==2,"Two simultaneous Electric Breakthrough contacts resolve independently")
    check(ability_trade.max_hand_pixels_by_slot[0]>0 and ability_trade.max_hand_pixels_by_slot[1]>0,"Both fighters form independent orange Aura hands during Electric Breakthrough")
    check(ability_trade.max_aura_light_peak>0 and ability_trade.max_aura_light_peak<=48,"Both Ability Aura hands retain orange silhouette contrast without a white glow washout")
    check(ability_trade_ids_distinct,"Simultaneous ability events retain independent IDs and entities")
    check(ability_trade_normals_present and ability_trade_same_tick,"Simultaneous abilities preserve opposite contact normals on the same tick")
    check(not track_a.is_empty() and not track_b.is_empty() and int(track_a.get("seed",-1))!=int(track_b.get("seed",-1)) and int(track_a.get("entity_id",-1))!=int(track_b.get("entity_id",-1)),"Simultaneous ability casts own independent deterministic Composer seeds and entities")
    check(int(ability_trade.aura_charge_seeds_by_slot[0])>=0 and int(ability_trade.aura_charge_seeds_by_slot[1])>=0 and int(ability_trade.aura_charge_seeds_by_slot[0])!=int(ability_trade.aura_charge_seeds_by_slot[1]),"Both orange Aura charge presentations own independent deterministic seeds")
    check(track_start_a.distance_to(track_start_b)>=8.0 and track_direction_a.x*track_direction_b.x<-.25,"Simultaneous ability trails preserve independent hand origins and opposite travel directions")
    check(ability_center_separation>=12.0 and ability_normal_dot<=-.9 and int(ability_mask_a.seed)!=int(ability_mask_b.seed) and int(ability_mask_a.pixels)>0 and int(ability_mask_b.pixels)>0 and ability_mask_overlap<.55,"Simultaneous ability impact masks remain spatially and visually independent")
    check(ability_trade.reaction_phases_by_slot[0].has("DOWN") and ability_trade.reaction_phases_by_slot[1].has("DOWN") and ability_trade.grounded_down_samples_by_slot[0]>0 and ability_trade.grounded_down_samples_by_slot[1]>0 and ability_trade.grounded_down_floor_gap_max_by_slot[0]==0 and ability_trade.grounded_down_floor_gap_max_by_slot[1]==0 and ability_trade.reaction_phases_by_slot[0].has("RECOVER") and ability_trade.reaction_phases_by_slot[1].has("RECOVER") and int(ability_trade.reaction_recovery_completed_tick_by_slot[0])>=0 and int(ability_trade.reaction_recovery_completed_tick_by_slot[1])>=0 and ability_trade.final_reaction_phases[0]=="" and ability_trade.final_reaction_phases[1]=="","Both ability targets complete grounded fall and full recovery")
    check(ability_scenarios.ability_electric.airborne_samples_by_slot[1]>0 and ability_scenarios.ability_electric.landed_by_slot[1] and ability_scenarios.ability_electric.reaction_phases_by_slot[1].has("DOWN") and ability_scenarios.ability_electric.grounded_down_samples_by_slot[1]>0 and ability_scenarios.ability_electric.grounded_down_floor_gap_max_by_slot[1]==0 and float(ability_scenarios.ability_electric.post_landing_slide_by_slot[1])>=1.0 and ability_scenarios.ability_wave.airborne_samples_by_slot[1]>0 and ability_scenarios.ability_wave.landed_by_slot[1] and ability_scenarios.ability_wave.reaction_phases_by_slot[1].has("DOWN") and ability_scenarios.ability_wave.grounded_down_samples_by_slot[1]>0 and ability_scenarios.ability_wave.grounded_down_floor_gap_max_by_slot[1]==0 and float(ability_scenarios.ability_wave.post_landing_slide_by_slot[1])>=1.0,"Heavy electric and ground-breaker hits launch, reach grounded DOWN, slide and recover using one decaying push impulse")
    check(ability_trade.airborne_samples_by_slot[0]>0 and ability_trade.airborne_samples_by_slot[1]>0 and ability_trade.landed_by_slot[0] and ability_trade.landed_by_slot[1] and float(ability_trade.post_landing_slide_by_slot[0])>=1.0 and float(ability_trade.post_landing_slide_by_slot[1])>=1.0,"Simultaneous heavy hits independently launch, land and slide both fighters")
    check(ability_trade.remaining_ability_entities==0 and ability_trade.remaining_ability_tracks==0 and ability_trade.remaining_cast_visuals==0,"Simultaneous ability casts and trails clean up independently")
    check(ability_trade.rollback_pixel_checks>0 and ability_trade.frame_budget_pass and ability_trade.max_ability_tracks_rendered>=2 and ability_trade.max_vfx_events_rendered>=2,"Ability trade rollback, two independent impact effects and 60 FPS frame budget")

    var metrics:Dictionary={
        "milestone":"Aura + PixelFX VFX 0.28",
        "base_aura":"0.03",
        "vfx_workshop_base":"0.26",
        "frame_budget_ms":16.67,
        "native_composer_accelerated":probe.presenter.accelerated,
        "native_light_compositor_available":probe.presenter.compositor!=null,
        "native_scalar_compositor_parity":compositor_ok,
        "custom_workshop_binding_loaded":int(custom_probe.bank.aura_hit.seed)==2799 and int(custom_probe.bank.ability_bolt.seed)==2899,
        "trade_impact_visual_separation":{"center_distance":trade_center_separation,"normal_dot":trade_normal_dot,"mask_overlap_ratio":trade_mask_overlap,"mask_pixels":[int(trade_mask_a.get("pixels",0)),int(trade_mask_b.get("pixels",0))]},
        "ability_trade_visual_separation":{"center_distance":ability_center_separation,"normal_dot":ability_normal_dot,"mask_overlap_ratio":ability_mask_overlap,"mask_pixels":[int(ability_mask_a.get("pixels",0)),int(ability_mask_b.get("pixels",0))],"same_contact_tick":ability_trade_same_tick},
        "compositor_performance_comparison":{"native_active_p95_us":integrated.pixel_fx_composite_active_p95_us,"scalar_active_p95_us":scalar_integrated.pixel_fx_composite_active_p95_us,"native_draw_p95_us":integrated.pixel_fx_render_p95_us,"scalar_draw_p95_us":scalar_integrated.pixel_fx_render_p95_us,"native_total_p95_us":integrated.pixel_fx_total_p95_us,"scalar_total_p95_us":scalar_integrated.pixel_fx_total_p95_us},
        "ability_native_scalar_parity":{"native":ability_scenarios.ability_bolt.rendered_pixel_hashes,"scalar":ability_scalar.rendered_pixel_hashes},
        "ability_gaps":ability_gaps,
        "ability_archetypes":ability_scenarios,
        "ability_misses":ability_misses,
        "ability_controls":{"vfx_off":ability_vfx_off,"reaction_off":ability_reaction_off,"block":ability_block,"mirrored":ability_mirror},
        "scenarios":{"hit_base":base,"hit_integrated":integrated,"hit_scalar_compositor":scalar_integrated,"trade":trade,"reaction_only":reaction_only,"vfx_only":vfx_only,"block":block,"miss":miss,"ability_bolt":ability_scenarios.ability_bolt,"ability_blade":ability_scenarios.ability_blade,"ability_dash":ability_scenarios.ability_dash,"ability_electric":ability_scenarios.ability_electric,"ability_beam":ability_scenarios.ability_beam,"ability_vortex":ability_scenarios.ability_vortex,"ability_wave":ability_scenarios.ability_wave,"ability_trade":ability_trade},
        "failures":failures
    }
    var file:=FileAccess.open(output.path_join("metrics.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(metrics,"  "))
    file.close()
    print("AURA_VFX_028 ",JSON.stringify({"failures":failures,"trade":trade,"ability_trade":ability_trade,"ability_archetypes":ability_scenarios}))
    quit(0 if failures.is_empty() else 1)
