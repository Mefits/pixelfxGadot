extends SceneTree

const Entry=preload("res://lab/unified_010/ability_entry.tscn")
const Profiles=preload("res://lab/ability_study_001/profiles.gd")
const Trace=preload("res://lab/aura_study_003/trace.gd")
const Presets=preload("res://addons/pixelfx/composer/preset.gd")
const Bindings=preload("res://addons/creature/vfx_bindings.gd")
const Catalog=preload("res://addons/creature/catalog.gd")
const Composite=preload("res://addons/pixelfx/native/image_composite.gd")
const Painter=preload("res://addons/pixelfx/native/painter.gd")
const Renderer=preload("res://addons/pixelfx/composer/renderer.gd")
const FRAMES:int=180
const REPLAY_TICK:int=Trace.CAST_TICK
const CombatBase=preload("res://lab/combat_study_001/world.gd")
const Air=preload("res://lab/combat_study_004/air.gd")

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

func check_presentation_fastpaths()->void:
    for scale in [1,2,3]:
        for transparent in [false,true]:
            var base:=Image.create(36*scale,24*scale,false,Image.FORMAT_RGBA8)
            if not transparent:base.fill(Color("#24313d"))
            base.fill_rect(Rect2i(2,3,10,12),Color(.5,.2,.3,.6))
            var overlay:=Image.create(36,24,false,Image.FORMAT_RGBA8)
            overlay.fill_rect(Rect2i(0,8,5,7),Color(.9,.2,.4,.35))
            overlay.fill_rect(Rect2i(32,20,4,4),Color(.3,.8,.5,.9))
            var reference:Image=base.duplicate()
            var candidate:Image=base.duplicate()
            var full:Image=overlay.duplicate()
            full.resize(reference.get_width(),reference.get_height(),Image.INTERPOLATE_NEAREST)
            reference.blend_rect(full,Rect2i(Vector2i.ZERO,reference.get_size()),Vector2i.ZERO)
            Composite.blend_scaled(candidate,overlay,scale)
            check(candidate.get_data()==reference.get_data(),"Cropped RGBA composite parity scale "+str(scale)+" transparent "+str(transparent))
    var opaque:=Image.create(12,8,false,Image.FORMAT_RGBA8)
    opaque.fill(Color("#38516b"))
    var opaque_before:PackedByteArray=opaque.get_data()
    var opaque_reference:Image=opaque.duplicate()
    opaque_reference.resize(24,16,Image.INTERPOLATE_NEAREST)
    var opaque_out:=Image.create(24,16,false,Image.FORMAT_RGBA8)
    opaque_out.fill(Color(0,0,0,0))
    Composite.blend_scaled(opaque_out,opaque,2)
    check(opaque_out.get_data()==opaque_reference.get_data(),"Fully opaque composite keeps nearest-neighbour output")
    check(opaque.get_size()==Vector2i(12,8) and opaque.get_data()==opaque_before,"Scaled composite never resizes the caller's source image")
    var mismatch:=Image.create(9,7,false,Image.FORMAT_RGBA8)
    mismatch.fill_rect(Rect2i(2,1,5,4),Color("#d08040"))
    var mismatch_before:PackedByteArray=mismatch.get_data()
    var mismatch_reference:=Image.create(13,11,false,Image.FORMAT_RGBA8)
    mismatch_reference.fill(Color("#18232e"))
    var mismatch_scaled:Image=mismatch.duplicate()
    mismatch_scaled.resize(13,11,Image.INTERPOLATE_NEAREST)
    mismatch_reference.blend_rect(mismatch_scaled,Rect2i(Vector2i.ZERO,mismatch_reference.get_size()),Vector2i.ZERO)
    var mismatch_out:=Image.create(13,11,false,Image.FORMAT_RGBA8)
    mismatch_out.fill(Color("#18232e"))
    Composite.blend_scaled(mismatch_out,mismatch,1)
    check(mismatch_out.get_data()==mismatch_reference.get_data(),"Mismatched-size composite preserves nearest-neighbour fallback")
    check(mismatch.get_size()==Vector2i(9,7) and mismatch.get_data()==mismatch_before,"Fallback composite never mutates the caller's source image")
    var subscale_out:=Image.create(9,7,false,Image.FORMAT_RGBA8)
    subscale_out.fill(Color("#18232e"))
    var subscale_reference:Image=subscale_out.duplicate()
    subscale_reference.blend_rect(mismatch,Rect2i(Vector2i.ZERO,mismatch.get_size()),Vector2i.ZERO)
    Composite.blend_scaled(subscale_out,mismatch,0)
    check(subscale_out.get_data()==subscale_reference.get_data(),"Subscale composite preserves the legacy resize fallback")
    check(mismatch.get_size()==Vector2i(9,7) and mismatch.get_data()==mismatch_before,"Subscale fallback also leaves the source image unchanged")
    for mirrored in [false,true]:
        var original=Painter.new(48,48)
        var optimized=Painter.new(48,48)
        original.place(24,20,mirrored,.27)
        optimized.place(24,20,mirrored,.27)
        var points:Array=[[-7.2,-2.1],[2.1,-6.2],[7.4,0.2],[2.3,5.9],[-1.8,2.6]]
        original.poly(points,func(_x:float,_y:float)->int:return 0xffaaccee,func(_x:float,_y:float)->float:return .73)
        optimized.poly(points,0xffaaccee,.73)
        check(original.color==optimized.color,"Solid polygon equals callback reference")
    var r=Renderer.new()
    check(r.enable_acceleration(true),"Native batch available for ordered Composer test")
    # Exercise every demo preset so deferred/direct layer barriers are covered
    # for Lightning, streams, trails, organic fields, and all Aura/ability roles.
    for which in range(31):
        var preset:Dictionary=Presets.demo(which)
        var immediate=Painter.new(120,100)
        var deferred=Painter.new(120,100)
        var provider:Callable=func(_name:String,t:float)->Vector2:return Vector2(50+t*12,50-t*8)
        for time in [.13,.32,.61]:
            r.render(immediate,preset,time,{},95.,provider,false)
        r.batch.defer_finish=true
        for time in [.13,.32,.61]:
            r.render(deferred,preset,time,{},95.,provider,false)
        r.batch.flush()
        r.batch.defer_finish=false
        check(immediate.color==deferred.color and immediate.light==deferred.light,"Ordered deferred Composer parity preset "+str(which))
    var clear_immediate:=Painter.new(120,100)
    var clear_deferred:=Painter.new(120,100)
    var stream_preset:Dictionary=Presets.demo(4)
    var lightning_preset:Dictionary=Presets.demo(0)
    r.render(clear_immediate,stream_preset,.32,{},95.,Callable(),false)
    r.render(clear_immediate,lightning_preset,.32,{},95.,Callable(),true)
    r.batch.defer_finish=true
    r.render(clear_deferred,stream_preset,.32,{},95.,Callable(),false)
    r.render(clear_deferred,lightning_preset,.32,{},95.,Callable(),true)
    r.batch.flush()
    r.batch.defer_finish=false
    check(clear_immediate.color==clear_deferred.color and clear_immediate.light==clear_deferred.light,"Deferred Composer flushes prior layers before clear and direct Lightning")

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

# Probe the actual event's directional preset independently on the same
# art canvas and camera transform that the integrated renderer used at contact.
func impact_mask(presenter,event:Dictionary,canvas:Dictionary)->Dictionary:
    var role:String=presenter._ability_event_role(event)
    var visual:Dictionary=presenter.event_visual(event,presenter.bank[role],2,canvas.offset)
    var paint=Painter.new(int(canvas.width),int(canvas.height))
    var anchors:Dictionary={"origin":visual.point,"hand":visual.point,"target":visual.point}
    presenter.renderer.render(paint,visual.preset,0.0,anchors,float(canvas.floor_y),Callable(),false)
    var mask:=PackedByteArray()
    mask.resize(int(canvas.width)*int(canvas.height))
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

# Impact Rush uses Combat009's authoritative travel ledger, not the
# standalone prototype's separate World. No rendering or timing here.
func check_rush_spacing(gap:float,both:bool)->Dictionary:
    setup_scene(gap)
    var world=app.world
    var initial_gap:float=world.root_x(1)-world.root_x(0)
    var min_gap:float=initial_gap
    for t in FRAMES:
        var pair:Array=Trace.ability_commands(t,"trade" if both else "hit","impact_dash")
        world.step(pair[0],pair[1])
        min_gap=minf(min_gap,world.root_x(1)-world.root_x(0))
    var travel:Array=[-1.0,-1.0]
    for row in world.full_dash_travel:
        travel[int(row[1])]=float(row[2])
    var hits:int=0
    var outcomes:int=0
    for event in world.contacts:
        if str(event.get("attack",""))!="impact_dash":continue
        outcomes+=1
        if str(event.get("result",""))=="hit":hits+=1
    # Combat004 reserves Air.GAP (26), which is stricter than the physical pushbox (14).
    var free_lane:float=maxf(0.0,initial_gap-Air.GAP)
    var budget:float=minf(float(Profiles.DATA.impact_dash.movement.distance),free_lane*(0.5 if both else 1.0))
    check(min_gap>=CombatBase.PUSH_GAP-.001,"Impact Rush preserves authoritative pushbox")
    check(float(travel[0])>=0.0 and float(travel[0])<=budget+.001,"Impact Rush respects authored/free-lane travel budget")
    if budget>.001:check(float(travel[0])>0.0,"Impact Rush actually consumes available lane")
    if both:
        check(float(travel[1])>=0.0 and float(travel[1])<=budget+.001,"Simultaneous Impact Rush shares free lane")
        check(outcomes==2,"Both simultaneous Impact Rush casts resolve")
    else:
        check(outcomes==1,"Close Impact Rush resolves exactly once")
        if budget>.001:check(hits==1,"Close Impact Rush with available movement hits")
    return {"both":both,"initial_gap":initial_gap,"min_gap":min_gap,"travel":travel,"per_slot_budget":budget,"hits":hits,"outcomes":outcomes}

func run_scenario(action:String,scenario:String,gap:float,capture:bool,other_action:String="",mirror:bool=false,replay:bool=false)->Dictionary:
    setup_scene(gap)
    var world=app.world
    var view=app.view
    view.ability_vfx_enabled=true
    view.ability_reaction_enabled=true
    var sim_times:Array=[]
    var render_times:Array=[]
    var frame_times:Array=[]
    var profile:Dictionary={"body":[],"bridge":[],"make_parts":[],"smoke":[],"aura":[],"composer_draw":[],"composite":[]}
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
    var parity_checks:int=0
    var parity_ok:bool=false
    var replay_checks:int=0
    var snapshots:Dictionary={}
    var replay_ticks:Array=[REPLAY_TICK,REPLAY_TICK+1]
    # Retain the previous late restore coverage for the original two cases.
    if (action=="energy_bolt" and scenario=="hit") or scenario=="trade":replay_ticks.append(90)
    var trade_canvas:Dictionary={}
    var tail_inputs:Array=[]
    var tail_world_after:Array=[]
    var tail_pixel_hashes:Array=[]
    var frame_dir:String=output_dir.path_join(action+"-"+scenario)
    if capture:DirAccess.make_dir_recursive_absolute(frame_dir)
    var interaction:Dictionary=Profiles.DATA[action].interaction
    for t in FRAMES:
        var pair:Array=Trace.ability_commands(t,scenario,action,other_action,mirror)
        if replay and replay_ticks.has(t):
            snapshots[t]={"world":world.save(),"view":view.save_presentation()}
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
        # The measured pass always uses the normal accelerated renderer.
        view.presenter.verify_compositor=false
        sim_times.append(sim_us)
        var after_step:PackedByteArray=world.save()
        started=Time.get_ticks_usec()
        var image:Image=view.render(world)
        var render_us:int=Time.get_ticks_usec()-started
        render_times.append(render_us)
        frame_times.append(sim_us+render_us)
        if t>=30:
            profile.body.append(view.body_us)
            profile.bridge.append(view.character_view.bridge_us)
            profile.make_parts.append(view.character_view.bridge.make_parts_us)
            profile.smoke.append(view.character_view.smoke_us)
            profile.aura.append(view.aura_us)
            profile.composer_draw.append(view.presenter.pixel_fx_draw_us)
            profile.composite.append(view.presenter.composite_us)
        max_frame_us=maxi(max_frame_us,sim_us+render_us)
        check(image!=null and not image.is_empty(),"Unified Aura image renders: "+action+"/"+scenario)
        if image!=null:
            check(image.get_size()==Vector2i(792,420),"Unified Aura output keeps the 792x420 extended canvas")
            check(after_step==world.save(),"Aura presentation does not mutate the authoritative world: "+action)
            if scenario=="trade" and hit_count==2 and trade_canvas.is_empty():
                trade_canvas={"width":view.presenter.art_width,"height":view.presenter.art_height,"floor_y":view.presenter.floor_y,"offset":view.offset()}
            if capture:
                var save_error:Error=image.save_png(frame_dir.path_join("frame_%03d.png"%t))
                check(save_error==OK,"Capture frame "+action+" "+str(t))
        if replay and t>=REPLAY_TICK:
            tail_world_after.append(after_step)
            tail_pixel_hashes.append(digest(image.get_data()) if image!=null else "")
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
    var replay_ok:bool=false
    if replay:
        replay_ok=snapshots.size()==replay_ticks.size() and tail_inputs.size()==FRAMES-REPLAY_TICK and tail_world_after.size()==tail_inputs.size() and tail_pixel_hashes.size()==tail_inputs.size()
        check(replay_ok,"Complete replay inputs, snapshots and reference frames: "+action+"/"+scenario)
        parity_ok=true
        if replay_ok:
            for at in replay_ticks:
                var snapshot:Dictionary=snapshots[at]
                if snapshot.world.is_empty() or snapshot.view.is_empty():
                    replay_ok=false
                    continue
                world.restore(snapshot.world)
                var restored:bool=view.restore_presentation(snapshot.view)
                check(restored,"Restore Aura snapshot: "+action+"/"+scenario+" tick "+str(at))
                if not restored:
                    replay_ok=false
                    continue
                # Verify native/scalar light on every active frame of the first
                # replay only. All expensive scalar work is outside timing.
                for i in range(int(at)-REPLAY_TICK,tail_inputs.size()):
                    var pair:Array=tail_inputs[i]
                    world.step(pair[0],pair[1])
                    var replay_state:PackedByteArray=world.save()
                    view.presenter.verify_compositor=at==REPLAY_TICK
                    var replay_image:Image=view.render(world)
                    var same_state:bool=replay_state==tail_world_after[i] and world.save()==replay_state
                    var same_pixels:bool=replay_image!=null and not str(tail_pixel_hashes[i]).is_empty() and digest(replay_image.get_data())==tail_pixel_hashes[i]
                    replay_ok=replay_ok and same_state and same_pixels
                    replay_checks+=1
                    if at==REPLAY_TICK and view.presenter.active_layers>0:
                        var native_used:bool=view.presenter.native_compositor_used
                        if native_used:parity_checks+=1
                        parity_ok=parity_ok and native_used and view.presenter.last_composite_parity
                    view.presenter.verify_compositor=false
        var expected_replay_checks:int=0
        for at in replay_ticks:expected_replay_checks+=FRAMES-int(at)
        replay_ok=replay_ok and replay_checks==expected_replay_checks and replay_checks>0
        parity_ok=parity_ok and parity_checks>0
        check(replay_ok,"Aura state and pixel replay: "+action+"/"+scenario)
        check(parity_ok,"Active native/scalar light parity: "+action+"/"+scenario)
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
    var trade_masks_checked:bool=false
    var trade_masks_ok:bool=false
    var trade_mask_overlap:float=1.0
    var trade_mask_pixels:Array=[0,0]
    var trade_mask_seeds:Array=[0,0]
    var trade_visual_center_distance:float=0.0
    var trade_visual_normal_dot:float=1.0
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
        if trade_same_tick and not trade_canvas.is_empty():
            var mask_a:Dictionary=impact_mask(view.presenter,event_a,trade_canvas)
            var mask_b:Dictionary=impact_mask(view.presenter,event_b,trade_canvas)
            trade_masks_checked=true
            trade_mask_overlap=mask_overlap(mask_a.mask,mask_b.mask)
            trade_mask_pixels=[mask_a.pixels,mask_b.pixels]
            trade_mask_seeds=[mask_a.seed,mask_b.seed]
            var visual_a:Vector2=mask_a.point
            var visual_b:Vector2=mask_b.point
            var visual_normal_a:Vector2=mask_a.normal
            var visual_normal_b:Vector2=mask_b.normal
            trade_visual_center_distance=visual_a.distance_to(visual_b)
            trade_visual_normal_dot=visual_normal_a.dot(visual_normal_b)
            trade_masks_ok=trade_visual_center_distance>=12.0 and trade_visual_normal_dot<=-.9 and mask_a.seed!=mask_b.seed and int(mask_a.pixels)>0 and int(mask_b.pixels)>0 and trade_mask_overlap<.55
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
        "reaction_seen":reaction_seen,"movement_seen":movement_seen,
        "native_scalar_parity_executed":parity_checks>0,"native_scalar_parity_checks":parity_checks,"native_scalar_parity":parity_ok,
        "replay_executed":replay_checks>0,"replay_checks":replay_checks,"replay_ticks":replay_ticks if replay else [],"replay_ok":replay_ok,"reaction_phases_by_slot":reaction_phases,
        "airborne_samples_by_slot":airborne_samples,"landed_by_slot":landed_by_slot,
        "post_landing_slide_by_slot":post_landing_slide,"trade_same_tick":trade_same_tick,
        "trade_ids_distinct":trade_ids_distinct,"trade_normals_present":trade_normals_present,
        "trade_normal_dot":trade_normal_dot,"trade_center_distance":trade_center_distance,
        "trade_masks_checked":trade_masks_checked,"trade_masks_ok":trade_masks_ok,"trade_mask_overlap":trade_mask_overlap,
        "trade_mask_pixels":trade_mask_pixels,"trade_mask_seeds":trade_mask_seeds,
        "trade_visual_center_distance":trade_visual_center_distance,"trade_visual_normal_dot":trade_visual_normal_dot
    }
    var timing:Dictionary={}
    for key in profile:
        timing[key+"_p50_ms"]=percentile(profile[key],.5)/1000.
        timing[key+"_p95_ms"]=percentile(profile[key],.95)/1000.
    result["profile"]=timing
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
    check_presentation_fastpaths()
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
        var result:Dictionary=run_scenario(action,"hit",gap,true,"",false,true)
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
    var block_result:Dictionary=run_scenario("energy_bolt","block",bolt_gap,false,"",false,true)
    results.append(block_result)
    check(int(block_result.blocks)>0 and int(block_result.hits)==0,"Guard resolves the ability as a block")
    var miss_result:Dictionary=run_scenario("vortex_orb","miss",160.0,false,"",false,true)
    results.append(miss_result)
    check(int(miss_result.misses)>0 and int(miss_result.hits)==0,"Out-of-range projectile resolves as a miss")
    var trade_result:Dictionary=run_scenario("electric_breakthrough","trade",52.0,true,"electric_breakthrough",true,true)
    results.append(trade_result)
    check(int(trade_result.hits)==2 and bool(trade_result.trade_same_tick),"Simultaneous Electric Breakthrough abilities resolve on the same tick")
    check(bool(trade_result.trade_ids_distinct) and bool(trade_result.trade_normals_present) and float(trade_result.trade_normal_dot)<=-.9,"Simultaneous ability contacts preserve distinct entities and opposite contact normals")
    check(float(trade_result.trade_center_distance)>=8.0,"Simultaneous ability contact points remain spatially distinct")
    check(int(trade_result.airborne_samples_by_slot[0])>0 and int(trade_result.airborne_samples_by_slot[1])>0 and bool(trade_result.landed_by_slot[0]) and bool(trade_result.landed_by_slot[1]),"Both simultaneous heavy hits launch and land independently")
    check(trade_result.reaction_phases_by_slot[0].has("DOWN") and trade_result.reaction_phases_by_slot[1].has("DOWN") and trade_result.reaction_phases_by_slot[0].has("RECOVER") and trade_result.reaction_phases_by_slot[1].has("RECOVER"),"Both simultaneous Impact Landing reactions reach DOWN and RECOVER")
    check(float(trade_result.post_landing_slide_by_slot[0])>=1.0 and float(trade_result.post_landing_slide_by_slot[1])>=1.0,"Both simultaneous heavy reactions preserve post-landing slide")
    check(bool(trade_result.trade_masks_checked) and bool(trade_result.trade_masks_ok),"Simultaneous Electric Breakthrough impacts have independent directional raster masks")
    check(results.size()==Profiles.ACTIONS.size()+3,"All seven abilities plus block, miss and trade exercised")
    for result in results:
        check(bool(result.replay_executed) and bool(result.replay_ok),"Actual replay verified: "+str(result.action)+"/"+str(result.scenario))
        check(bool(result.native_scalar_parity_executed) and bool(result.native_scalar_parity),"Actual native/scalar parity verified: "+str(result.action)+"/"+str(result.scenario))
        total_frame_p95=maxf(total_frame_p95,float(result.p95_frame_ms))
    check(total_frame_p95<=16.667,"Aura + ability 95th-percentile simulation/render budget stays within 60 FPS")

    var rush_gap:float=find_hit_gap("impact_dash")
    var rush_spacing:Array=[check_rush_spacing(Air.GAP,false),check_rush_spacing(Air.GAP+6.0,false),check_rush_spacing(maxf(rush_gap,Air.GAP+6.0),true)] if rush_gap>0.0 else []
    check(rush_spacing.size()==3,"Close and simultaneous Impact Rush spacing probes executed")
    var manifest:Dictionary={"frames_per_scenario":FRAMES,"scenarios":[]}
    for result in results:
        if bool(result.get("captured",false)):manifest.scenarios.append(str(result.action)+"-"+str(result.scenario))
    var manifest_file:=FileAccess.open(output_dir.path_join("manifest.json"),FileAccess.WRITE)
    check(manifest_file!=null,"Write integrated Aura media manifest")
    if manifest_file!=null:
        manifest_file.store_string(JSON.stringify(manifest,"  "))
        manifest_file.close()
    var metrics:Dictionary={"candidate":"Unified Aura + Ability 0.28","frames_per_scenario":FRAMES,"actions":Profiles.ACTIONS,"results":results,"p95_frame_ms_max":total_frame_p95,"rush_spacing":rush_spacing,"failures":failures}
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
