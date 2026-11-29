extends RefCounted
## Presentation-only Aura adapter. It reads Unified cast/contact events and
## real character sockets; it never writes to the authoritative combat world.
## Impact Landing supplies pose choreography only; Unified owns all physics.
const Aura=preload("res://lab/aura_study_001/aura.gd")
const Body=preload("res://lab/body_ankle_069.gd")
const Impact=preload("res://lab/impact_landing_095.gd")
const P=preload("res://addons/pixelfx/composer/preset.gd")
const R=preload("res://addons/pixelfx/composer/renderer.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const PAINT=preload("res://addons/pixelfx/native/painter.gd")
const Composite=preload("res://addons/pixelfx/native/image_composite.gd")
const BINDINGS=preload("res://addons/creature/vfx_bindings.gd")
const Profiles=preload("res://lab/ability_study_001/profiles.gd")
const REACTION_RATE:float=1.8
const RECOVERY_DURATION:int=30
const DOWN_HOLD_TICKS:int=8
const ABILITY_ANCHORS=["origin","hand","target","shoulder_near","elbow_near","shoulder_far","elbow_far"]

var renderer=R.new()
var painter
var compositor
var art_width:int=Aura.WIDTH
var art_height:int=Aura.HEIGHT
var scale:int=3
var floor_y:float=100.0
var bank_signature:int=0
var reaction_enabled:bool=true
var composite_us:int=0
var native_compositor_used:bool=false
var verify_compositor:bool=false
var last_composite_parity:bool=false
var pixel_fx_draw_us:int=0
var bank:Dictionary={}
var casts:Array=[{},{}]
var reactions:Array=[{},{}]
var active_events:Dictionary={}
var ability_tracks:Dictionary={}
var last_event_count:int=0
var last_contact_count:int=0
var last_tick:int=-1
var accelerated:bool=false
var update_us:int=0
var vfx_us:int=0
var active_casts:int=0
var vfx_event_count:int=0
var active_layers:int=0
var particles:int=0
var trail_segments:int=0
var organic_segments:int=0
var field_segments:int=0
var ability_update_us:int=0
var ability_vfx_us:int=0
var ability_tracks_rendered:int=0
var ability_phase_cache:Dictionary={}

func _init()->void:
    painter=PAINT.new(Aura.WIDTH,Aura.HEIGHT)
    accelerated=renderer.enable_acceleration(true)
    if ClassDB.class_exists("PixelFXRaster"):
        var candidate=ClassDB.instantiate("PixelFXRaster")
        if candidate!=null and candidate.has_method("add_light_scaled"):compositor=candidate
    _load_bank()

func _load_bank()->void:
    var saved:Dictionary=BINDINGS.load_bank()
    bank.clear()
    for role in P.AURA_ROLES:
        var fallback:Dictionary=P.aura_demo(role)
        var chosen:Dictionary=saved.get(role,fallback)
        bank[role]=chosen.duplicate(true) if P.valid(chosen) else fallback
    for role in P.ABILITY_ROLES:
        var is_impact:bool=String(role).begins_with("ability_hit_")
        var visual:String=String(role).trim_prefix("ability_hit_") if is_impact else String(role).trim_prefix("ability_")
        var fallback:Dictionary=P.ability_demo(visual,is_impact)
        var chosen:Dictionary=saved.get(role,fallback)
        bank[role]=chosen.duplicate(true) if P.valid(chosen) else fallback
    bank_signature=hash(var_to_bytes(bank))

func configure_canvas(width:int,height:int,pixel_scale:int,new_floor_y:float)->void:
    var next_width=maxi(1,width)
    var next_height=maxi(1,height)
    if next_width!=art_width or next_height!=art_height:
        art_width=next_width
        art_height=next_height
        painter=PAINT.new(art_width,art_height)
    scale=clampi(pixel_scale,1,4)
    floor_y=new_floor_y

func reset()->void:
    _load_bank()
    casts=[{},{}]
    reactions=[{},{}]
    active_events={}
    ability_tracks.clear()
    last_event_count=0
    last_contact_count=0
    last_tick=-1
    update_us=0
    vfx_us=0
    composite_us=0
    active_casts=0
    vfx_event_count=0
    active_layers=0
    particles=0
    trail_segments=0
    organic_segments=0
    field_segments=0
    ability_update_us=0
    ability_vfx_us=0
    ability_tracks_rendered=0
    reaction_enabled=true
    native_compositor_used=false
    verify_compositor=false
    last_composite_parity=false
    painter.clear()

func _cast_elapsed(world,state:Dictionary)->int:
    return maxi(0,int(world.tick)-int(state.start_tick)-(int(world.frozen_ticks)-int(state.start_frozen)))

func _cast_preset(source:Dictionary,state:Dictionary,slot:int,salt:int)->Dictionary:
    var preset:Dictionary=source.duplicate(true)
    preset.seed=RNG.hash32([int(source.seed),int(state.get("seed",0)),slot,salt])&0x7fffffff
    return preset

func _phase_ticks(action:String)->Dictionary:
    var ticks:Dictionary=ability_phase_cache.get(action,{})
    if ticks.is_empty():
        ticks=Profiles.phase_ticks(action)
        ability_phase_cache[action]=ticks
    return ticks

func _update_casts(world)->void:
    for slot in 2:
        var cast:Dictionary=world.casts[slot]
        var state:Dictionary=casts[slot]
        if not cast.is_empty():
            var cast_id:int=int(cast.get("id",-1))
            if state.is_empty() or int(state.get("id",-2))!=cast_id:
                var age:int=maxi(0,int(world.players[slot].age))
                var start_tick:int=int(world.tick)-age
                var seed:int=RNG.hash32([int(bank.aura_charge.seed),cast_id,slot,start_tick])&0x7fffffff
                var seed_state:Dictionary={"seed":seed}
                var charge_preset:Dictionary=_cast_preset(bank.aura_charge,seed_state,slot,0)
                var cast_preset:Dictionary=_cast_preset(bank.aura_cast,seed_state,slot,1)
                var initial:Dictionary=cast.get("geometry",{})
                var first:Vector2=Vector2(initial.get("center",world.point(slot,"hand_far")))
                var initial_samples:=PackedVector2Array()
                initial_samples.resize(age+1)
                for k in range(age+1):initial_samples[k]=first
                state={"id":cast_id,"seed":seed,"start_tick":start_tick,"start_frozen":int(world.frozen_ticks),"samples":initial_samples,"last_age":-1,"active":true,"ability":bool(cast.get("ability",false)),"attack":String(cast.get("attack","")),"charge_preset":charge_preset,"cast_preset":cast_preset,"retired_cast_preset":{},"retire_until":-1.0}
            var elapsed:int=_cast_elapsed(world,state)
            var geometry:Dictionary=cast.get("geometry",{})
            var center:Vector2=Vector2(geometry.get("center",world.point(slot,"hand_far")))
            var samples:PackedVector2Array=state.samples
            if samples.size()<=elapsed:
                var old_size:int=samples.size()
                var last:Vector2=center if old_size==0 else samples[old_size-1]
                samples.resize(elapsed+1)
                for k in range(old_size,elapsed+1):samples[k]=last
            samples[elapsed]=center
            state.samples=samples
            state.last_age=elapsed
            state.active=true
            state.ability=bool(cast.get("ability",false))
            state.attack=String(cast.get("attack",""))
            casts[slot]=state
        elif not state.is_empty() and bool(state.get("active",false)):
            state.active=false
            state.last_age=_cast_elapsed(world,state)
            if not bool(state.get("ability",false)):
                var retired:Dictionary=state.cast_preset.duplicate(true)
                for layer in retired.layers:
                    if layer.type!="trail":
                        layer.enabled=false
                    else:
                        var remaining:float=float(state.last_age)/60.0-float(layer.start)
                        if remaining<.05:layer.enabled=false
                        else:layer.duration=minf(float(layer.duration),remaining)
                state.retired_cast_preset=retired
                state.retire_until=_ability_preset_lifetime(retired)
            else:
                state.retired_cast_preset={}
                state.retire_until=0.0
            casts[slot]=state
        state=casts[slot]
        if not state.is_empty() and not bool(state.active):
            var age_seconds:float=float(_cast_elapsed(world,state))/60.0
            if age_seconds>=float(state.get("retire_until",0.0))+.04:casts[slot]={}

func _visual_tick(world)->int:
    return int(world.tick)-int(world.frozen_ticks)

func _ability_anchor(world,entity:Dictionary,name:String)->Vector2:
    var owner:int=int(entity.owner)
    var profile:Dictionary=Profiles.DATA[entity.attack]
    if name=="origin":return Vector2(entity.get("origin",entity.get("p",world.tip(owner,profile.motion.anchor))))
    if name=="target":return world.center(1-owner)
    if name=="hand":
        if String(profile.interaction.kind) in ["projectile","wave"] and bool(entity.get("detached",false)):
            return Vector2(entity.get("p",world.tip(owner,profile.motion.anchor)))
        return world.tip(owner,profile.motion.anchor)
    if name in ["shoulder_near","elbow_near","shoulder_far","elbow_far"]:return world.point(owner,name)
    return world.tip(owner,profile.motion.anchor)

func _ability_track_preset(source:Dictionary,owner:int,entity_id:int,start_tick:int)->Dictionary:
    var preset:Dictionary=source.duplicate(true)
    var seed:int=RNG.hash32([int(source.get("seed",0)),entity_id,owner,start_tick])&0x7fffffff
    preset.seed=seed
    if owner==1:
        for layer in preset.layers:
            var directional:bool=false
            if String(layer.type)=="slash":directional=true
            elif layer.type in P.FIELD_TYPES and not bool(layer.field.get("aim",false)):directional=true
            elif layer.type in P.ORGANIC_TYPES and not bool(layer.organic.get("aim",false)):directional=true
            elif layer.type in ["lightning","sparks","droplets"] and float(layer.spread)<359.999:directional=true
            if directional:layer.angle=wrapf(180.0-float(layer.angle),-180.0,180.0)
    return preset

func _truncate_ability_preset(source:Dictionary,cutoff:float)->Dictionary:
    var preset:Dictionary=source.duplicate(true)
    for layer in preset.layers:
        if not bool(layer.enabled):continue
        var remaining:float=cutoff-float(layer.start)
        if remaining<.05:
            layer.enabled=false
        else:
            # Trails and continuous emitters stop birthing here; their own
            # life remains intact so only the legitimate tail can dissipate.
            layer.duration=minf(float(layer.duration),remaining)
    return preset

func _ability_preset_lifetime(preset:Dictionary)->float:
    var lifetime:float=0.0
    for layer in preset.layers:
        if not bool(layer.enabled):continue
        lifetime=maxf(lifetime,float(layer.start)+P.layer_duration(layer))
    return lifetime

func _update_ability_tracks(world)->void:
    var started:int=Time.get_ticks_usec()
    var now:int=_visual_tick(world)
    var live:Dictionary={}
    for entity in world.entities:
        var attack:String=String(entity.attack)
        if not Profiles.has_action(attack):continue
        var id:String=str(entity.id)
        var state:Dictionary=ability_tracks.get(id,{})
        if state.is_empty():
            var initial:Vector2=Vector2(entity.get("origin",entity.p))
            var start_tick:int=now-int(entity.age)
            var role:String="ability_"+String(Profiles.DATA[attack].visual)
            var source:Dictionary=bank[role] if bank.has(role) else P.ability_demo(String(Profiles.DATA[attack].visual))
            var seeded_preset:Dictionary=_ability_track_preset(source,int(entity.owner),int(entity.id),start_tick)
            var histories:Dictionary={}
            for anchor in ABILITY_ANCHORS:
                var initial_anchor:Vector2=_ability_anchor(world,entity,anchor)
                var samples:=PackedVector2Array()
                samples.resize(int(entity.age)+1)
                for index in samples.size():samples[index]=initial_anchor
                histories[anchor]=samples
            state={"id":id,"entity_id":int(entity.id),"attack":attack,"visual":String(Profiles.DATA[attack].visual),"role":role,"owner":int(entity.owner),"start_tick":start_tick,"last_age":-1,"active":true,"detached":bool(entity.detached),"origin":initial,"target":world.center(1-int(entity.owner)),"anchor_samples":histories,"seed":int(seeded_preset.seed),"preset":seeded_preset,"retired_preset":{},"retire_until":-1.0}
        var elapsed:int=maxi(0,now-int(state.start_tick))
        var histories:Dictionary=state.anchor_samples
        for anchor in ABILITY_ANCHORS:
            var value:Vector2=_ability_anchor(world,entity,anchor)
            var samples:PackedVector2Array=histories.get(anchor,PackedVector2Array())
            if samples.size()<=elapsed:
                var old_size:int=samples.size()
                var last:Vector2=value if old_size==0 else samples[old_size-1]
                samples.resize(elapsed+1)
                for index in range(old_size,elapsed+1):samples[index]=last
            samples[elapsed]=value
            histories[anchor]=samples
        state.anchor_samples=histories
        state.last_age=maxi(int(state.last_age),elapsed)
        state.active=true
        state.detached=bool(entity.detached)
        state.target=world.center(1-int(entity.owner))
        ability_tracks[id]=state
        live[id]=true
    var ids:Array=ability_tracks.keys()
    for id in ids:
        if live.has(id):continue
        var state:Dictionary=ability_tracks[id]
        if bool(state.get("active",false)):
            # Freeze the last sampled simulation age at retirement. Do not
            # let an ended entity keep emitting simply because wall time moves.
            state.last_age=maxi(int(state.last_age),maxi(0,now-int(state.start_tick)))
            state.active=false
            var source:Dictionary=state.get("preset",{})
            var cutoff:float=float(state.last_age)/60.0
            var retired:Dictionary=_truncate_ability_preset(source,cutoff)
            state.retired_preset=retired
            state.retire_until=_ability_preset_lifetime(retired)
        var elapsed:float=float(maxi(0,now-int(state.start_tick)))/60.0
        if elapsed>=float(state.get("retire_until",0.0)):ability_tracks.erase(id)
        else:ability_tracks[id]=state
    ability_update_us=Time.get_ticks_usec()-started

func _sample_history(samples:PackedVector2Array,time:float,offset:Vector2)->Vector2:
    if samples.is_empty():return offset
    var f:float=clampf(time*60.0,0.0,float(samples.size()-1))
    var lo:int=floori(f)
    var hi:int=mini(lo+1,samples.size()-1)
    return samples[lo].lerp(samples[hi],f-float(lo))+offset

func _sample_ability_anchor(state:Dictionary,name:String,time:float,offset:Vector2)->Vector2:
    var histories:Dictionary=state.anchor_samples
    var samples:PackedVector2Array=histories.get(name,histories.get("hand",PackedVector2Array()))
    return _sample_history(samples,time,offset)

func _event_role(result:String)->String:
    match result:
        "hit":return "aura_hit"
        "block","parry":return "aura_block"
        "miss","evade":return "aura_miss"
    return ""

func _ability_event_role(event:Dictionary)->String:
    var result:String=String(event.get("result",""))
    if result=="hit":return "ability_hit_"+String(Profiles.DATA[event.attack].visual)
    return _event_role(result)

func _start_reaction(world,event:Dictionary,event_id:String)->void:
    var target:int=int(event.get("target",-1))
    if target<0 or target>1:return
    if world.has_method("uses_down_geometry") and world.uses_down_geometry(target):return
    if world.has_method("spatial_active") and world.spatial_active(target):return
    var base_pose:Dictionary=world.players[target].final_pose.duplicate(true)
    var severity:int=Impact.Severity.HEAVY
    if Profiles.has_action(String(event.get("attack",""))):severity=clampi(int(Profiles.DATA[event.attack].impact.get("severity",Impact.Severity.MEDIUM)),Impact.Severity.LIGHT,Impact.Severity.HEAVY)
    var animator=Impact.new(Body.make_rig(),base_pose,severity)
    var animator_id:int=int(event.get("tick",0))*64+target*8+int(event.get("attacker",0))*4+int(event.get("entity",0))
    if not animator.strike(animator_id,"BODY",-1.0,1.0,severity):return
    reactions[target]={"id":event_id,"event_tick":int(event.get("tick",0)),"frozen_at":int(world.frozen_ticks),"anim_id":animator_id,"severity":severity,"base_pose":base_pose,"pose":base_pose.duplicate(true),"phase":"LAUNCH","last_age":0,"anim_steps":0,"down_started_age":-1,"recovery_started":false,"recovery_start_age":-1,"recovery_pose":{},"animator":animator,"visual_rig":Body.make_rig()}

func _ingest_events(world,reaction_enabled:bool)->void:
    var fist_events:Array=world.fist_events
    var contacts:Array=world.contacts
    if last_event_count>fist_events.size() or last_contact_count>contacts.size():
        last_event_count=0
        last_contact_count=0
        active_events.clear()
        ability_tracks.clear()
        reactions=[{},{}]
    for index in range(last_event_count,fist_events.size()):
        var event:Dictionary=fist_events[index]
        var event_id:String=String(event.get("id",str(index)))
        var role:String=_event_role(String(event.get("result","")))
        if not role.is_empty():
            active_events[event_id]={"event":event.duplicate(true),"role":role,"frozen_at":int(world.frozen_ticks)}
        # Standalone Aura still owns its reaction choreography. Unified Combat
        # already owns fist knockdowns; only ability hits use Impact Landing.
        var unified_fist_reactions:bool=world.has_method("owns_fist_reactions") and world.owns_fist_reactions()
        if reaction_enabled and not unified_fist_reactions and String(event.get("result",""))=="hit":
            _start_reaction(world,event,event_id)
    for index in range(last_contact_count,contacts.size()):
        var event:Dictionary=contacts[index]
        var attack:String=String(event.get("attack",""))
        if not Profiles.has_action(attack):continue
        var event_id:String=String(event.get("id","ability:%d"%index))
        var role:String=_ability_event_role(event)
        if not role.is_empty():
            active_events[event_id]={"event":event.duplicate(true),"role":role,"visual":String(Profiles.DATA[attack].visual),"frozen_at":int(world.frozen_ticks)}
        if reaction_enabled and String(event.get("result",""))=="hit":_start_reaction(world,event,event_id)
    last_event_count=fist_events.size()
    last_contact_count=contacts.size()

func _event_age(world,state:Dictionary)->int:
    var event:Dictionary=state.event
    return maxi(0,int(world.tick)-int(event.get("tick",0))-1-(int(world.frozen_ticks)-int(state.frozen_at)))

func _rebuild_reaction(state:Dictionary,age:int)->Dictionary:
    var base_pose:Dictionary=state.base_pose.duplicate(true)
    var severity:int=int(state.get("severity",Impact.Severity.HEAVY))
    var down_started_age:int=int(state.get("down_started_age",-1))
    var animator=Impact.new(Body.make_rig(),base_pose,severity)
    animator.strike(int(state.anim_id),"BODY",-1.0,1.0,severity)
    var pose:Dictionary=base_pose.duplicate(true)
    var phase:String="LAUNCH"
    var steps:int=floori(float(age)*REACTION_RATE)
    for _step in range(steps):
        var sample:Dictionary=animator.step()
        pose=sample.pose.duplicate(true)
        phase=String(sample.get("phase",animator.state))
    state.animator=animator
    state.pose=pose
    state.phase=phase
    state.last_age=age
    state.anim_steps=steps
    if phase!="DOWN" or down_started_age>age:down_started_age=-1
    state.down_started_age=down_started_age
    state.visual_rig=Body.make_rig()
    if age<int(state.get("recovery_start_age",-1)):
        state.recovery_started=false
        state.recovery_start_age=-1
        state.recovery_pose={}
    return state

func _advance_reactions(world,reaction_enabled:bool)->void:
    if not reaction_enabled:return
    for slot in 2:
        var state:Dictionary=reactions[slot]
        if state.is_empty():continue
        if (world.has_method("uses_down_geometry") and world.uses_down_geometry(slot)) or (world.has_method("spatial_active") and world.spatial_active(slot)):
            reactions[slot]={}
            continue
        var age:int=maxi(0,int(world.tick)-int(state.event_tick)-1-(int(world.frozen_ticks)-int(state.frozen_at)))
        var last_age:int=int(state.last_age)
        if bool(state.get("recovery_started",false)):
            var recovery_age:int=age-int(state.recovery_start_age)
            state.last_age=age
            state.phase="RECOVER"
            if recovery_age>=RECOVERY_DURATION:
                reactions[slot]={}
                continue
            reactions[slot]=state
            continue
        var target_steps:int=floori(float(age)*REACTION_RATE)
        if age<last_age:
            state=_rebuild_reaction(state,age)
        elif target_steps>int(state.anim_steps) and String(state.phase) not in ["DOWN","GUARD"]:
            var pose:Dictionary=state.pose
            var phase:String=String(state.phase)
            for _step in range(int(state.anim_steps),target_steps):
                var sample:Dictionary=state.animator.step()
                pose=sample.pose.duplicate(true)
                phase=String(sample.get("phase",state.animator.state))
            state.pose=pose
            state.phase=phase
            state.last_age=age
            state.anim_steps=target_steps
        else:
            state.last_age=age
        var actor:Dictionary=world.actors[slot]
        var grounded:bool=not world.airborne(slot) and absf(float(actor.y))<.001 and absf(float(actor.vy))<.001
        var stable:bool=grounded and int(actor.stun)==0 and absf(float(actor.push_v))<=.22
        if String(state.phase)=="DOWN" and grounded and int(state.get("down_started_age",-1))<0:
            state.down_started_age=age
        var down_ready:bool=String(state.phase)=="DOWN" and int(state.get("down_started_age",-1))>=0 and age-int(state.down_started_age)>=DOWN_HOLD_TICKS
        if stable and (String(state.phase)=="GUARD" or down_ready):
            state.recovery_started=true
            state.recovery_start_age=age
            state.recovery_pose=state.pose.duplicate(true)
            state.phase="RECOVER"
        reactions[slot]=state

func _expire_events(world)->void:
    var ids:Array=active_events.keys()
    for event_id in ids:
        var state:Dictionary=active_events[event_id]
        var role:String=String(state.role)
        if not bank.has(role):
            active_events.erase(event_id)
            continue
        if float(_event_age(world,state))/60.0>=P.duration(bank[role]):active_events.erase(event_id)

func update(world,reaction_enabled:bool=true)->void:
    if int(world.tick)<last_tick:reset()
    self.reaction_enabled=reaction_enabled
    if not reaction_enabled:reactions=[{},{}]
    if int(world.tick)==last_tick:return
    var started:int=Time.get_ticks_usec()
    _update_casts(world)
    _ingest_events(world,reaction_enabled)
    _update_ability_tracks(world)
    _advance_reactions(world,reaction_enabled)
    _expire_events(world)
    last_tick=int(world.tick)
    update_us=Time.get_ticks_usec()-started

func reaction_for(world,slot:int,current_pose:Dictionary)->Dictionary:
    if slot<0 or slot>1 or not reaction_enabled:return {}
    if world.has_method("uses_down_geometry") and world.uses_down_geometry(slot):return {}
    if world.has_method("spatial_active") and world.spatial_active(slot):return {}
    var state:Dictionary=reactions[slot]
    if state.is_empty():return {}
    var age:int=int(state.last_age)
    if bool(state.get("recovery_started",false)):
        var recovery_age:int=age-int(state.recovery_start_age)
        if recovery_age>=RECOVERY_DURATION:return {}
        var recovered:Dictionary=state.recovery_pose.duplicate(true)
        if current_pose.has("root"):recovered.root=current_pose.root.duplicate(true)
        for key in recovered.angles:
            if not current_pose.angles.has(key):continue
            var first:float=0.
            var last:float=24.
            if key.begins_with("shoulder_") or key.begins_with("elbow_"):
                first=0.;last=12.
            elif key=="head":
                first=3.;last=20.
            elif key=="chest":
                first=5.;last=23.
            elif key=="hips":
                first=9.;last=27.
            elif key.begins_with("thigh_") or key.begins_with("knee_") or key.begins_with("foot_"):
                first=12.;last=RECOVERY_DURATION
            var blend:float=smoothstep(first,last,float(recovery_age))
            var a:float=float(recovered.angles[key])
            var b:float=float(current_pose.angles[key])
            recovered.angles[key]=a+wrapf(b-a,-180.0,180.0)*blend
        var recovery_rig=state.visual_rig
        recovery_rig.evaluate(recovered)
        return {"rig":recovery_rig,"pose":recovered,"phase":"RECOVER","age":age,"recovery_age":recovery_age}
    var pose:Dictionary=state.pose.duplicate(true)
    if current_pose.has("root"):pose.root=current_pose.root.duplicate(true)
    var rig=state.visual_rig
    rig.evaluate(pose)
    return {"rig":rig,"pose":pose,"phase":state.phase,"age":age}

func reaction_phase(slot:int)->String:
    if slot<0 or slot>1 or not reaction_enabled or reactions[slot].is_empty():return ""
    return String(reactions[slot].phase)

func _sample(state:Dictionary,time:float,offset:Vector2)->Vector2:
    var samples:PackedVector2Array=state.get("samples",PackedVector2Array())
    if samples.is_empty():return offset
    var f:float=clampf(time*60.0,0.0,float(samples.size()-1))
    var lo:int=floori(f)
    var hi:int=mini(lo+1,samples.size()-1)
    return samples[lo].lerp(samples[hi],f-float(lo))+offset

func _draw_preset(preset:Dictionary,time:float,anchors:Dictionary,provider:Callable)->void:
    renderer.render(painter,preset,time,anchors,floor_y,provider,false)
    active_layers+=renderer.active_layers
    particles+=renderer.particles
    trail_segments+=renderer.trail_segments
    organic_segments+=renderer.organic_segments
    field_segments+=renderer.field_segments

## Prepare one confirmed event without mutating its saved preset or source event.
## Simultaneous hits receive opposite, normal-aligned visual centers and narrower
## directional layers so two contacts remain legible instead of collapsing together.
func event_visual(event:Dictionary,preset:Dictionary,simultaneous_hits:int,offset:Vector2)->Dictionary:
    var seeded:Dictionary=preset.duplicate(true)
    var seed_parts:Array=[int(preset.seed),int(event.get("tick",0)),int(event.get("attacker",0)),int(event.get("target",0))]
    # Preserve the original 0.27 Aura-fist seed contract. Ability events add
    # their stable entity ID so simultaneous casts cannot share a seed.
    if event.has("entity"):seed_parts.append(int(event.entity))
    seeded.seed=RNG.hash32(seed_parts)&0x7fffffff
    var normal:Vector2=Vector2(event.get("normal",Vector2.RIGHT))
    if normal.length_squared()<.0001:normal=Vector2.RIGHT
    else:normal=normal.normalized()
    var point:Vector2=Vector2(event.get("point",Vector2.ZERO))
    var confirmed_hit:String=String(event.get("result",""))
    for layer in seeded.layers:
        if layer.type in ["sparks","slash","shockwave","tendril","beam","rift","vortex","lightning"]:
            layer.angle=wrapf(float(layer.angle)+rad_to_deg(normal.angle()),-180.0,180.0)
    if confirmed_hit=="hit" and simultaneous_hits>1:
        point+=normal*(6.5 if event.has("entity") else 5.0)
        for layer in seeded.layers:
            layer.glow*=.82
            match layer.type:
                "glow":
                    layer.size*=.82
                    layer.end_size*=.82
                "shockwave":
                    layer.size*=.78
                    layer.end_size*=.78
                    layer.field.aspect=maxf(.35,float(layer.field.aspect)*.85)
                "sparks":layer.spread=minf(float(layer.spread),150.0)
                "tendril":layer.spread=minf(float(layer.spread),70.0)
    return {"preset":seeded,"point":point+offset,"normal":normal}

func _composite(out:Image)->Image:
    native_compositor_used=false
    last_composite_parity=false
    var rgba:=Image.create_from_data(art_width,art_height,false,Image.FORMAT_RGBA8,painter.rgba_bytes())
    Composite.blend_scaled(out,rgba,scale)
    var pixels:PackedByteArray=out.get_data()
    if compositor!=null:
        var composed:PackedByteArray=compositor.add_light_scaled(pixels,painter.light,art_width,art_height,scale)
        if composed.size()==pixels.size():
            native_compositor_used=true
            if verify_compositor:
                var scalar_base:Image=Image.create_from_data(out.get_width(),out.get_height(),false,out.get_format(),pixels.duplicate())
                var scalar_image:Image=_add_light_scalar(scalar_base,pixels.duplicate())
                last_composite_parity=scalar_image.get_data()==composed
            return Image.create_from_data(out.get_width(),out.get_height(),false,Image.FORMAT_RGBA8,composed)
    var scalar_result:Image=_add_light_scalar(out,pixels)
    if verify_compositor:last_composite_parity=true
    return scalar_result

func _add_light_scalar(out:Image,pixels:PackedByteArray)->Image:
    var width:int=out.get_width()
    for index in painter.light.size():
        var value:int=painter.light[index]
        if value==0:continue
        var red:int=value&255
        var green:int=(value>>8)&255
        var blue:int=(value>>16)&255
        if red+green+blue==0:continue
        var x:int=index%art_width
        var y:int=floori(float(index)/float(art_width))
        for dy in scale:
            for dx in scale:
                var at:int=((y*scale+dy)*width+(x*scale+dx))*4
                pixels[at]=mini(255,int(pixels[at])+red)
                pixels[at+1]=mini(255,int(pixels[at+1])+green)
                pixels[at+2]=mini(255,int(pixels[at+2])+blue)
                pixels[at+3]=255
    return Image.create_from_data(out.get_width(),out.get_height(),false,Image.FORMAT_RGBA8,pixels)

func render_vfx(world,out:Image,offset:Vector2,composer_fist_enabled:bool=true)->Image:
    native_compositor_used=false
    last_composite_parity=false
    var started:int=Time.get_ticks_usec()
    pixel_fx_draw_us=0
    composite_us=0
    painter.clear()
    var previous_defer_finish:bool=renderer.batch.defer_finish
    renderer.batch.defer_finish=true
    active_casts=0
    vfx_event_count=0
    active_layers=0
    particles=0
    trail_segments=0
    organic_segments=0
    field_segments=0
    ability_vfx_us=0
    ability_tracks_rendered=0
    for slot in 2:
        var state:Dictionary=casts[slot]
        if state.is_empty():continue
        if not composer_fist_enabled and not bool(state.get("ability",false)):continue
        var elapsed:int=_cast_elapsed(world,state)
        var time:float=float(elapsed)/60.0
        var current:Vector2=_sample(state,time,offset)
        var anchors:Dictionary={"origin":current,"hand":current,"target":current}
        var provider:Callable=func(name:String,t:float)->Vector2:
            return _sample(state,t,offset)
        if bool(state.active):active_casts+=1
        var charge_preset:Dictionary=state.get("charge_preset",bank.aura_charge)
        var charge_duration:float=P.duration(charge_preset)
        if bool(state.get("ability",false)) and Profiles.has_action(String(state.get("attack",""))):
            charge_duration=minf(charge_duration,float(_phase_ticks(String(state.attack)).charge_end)/60.0)
        if bool(state.active) and time<charge_duration:_draw_preset(charge_preset,time,anchors,provider)
        var cast_preset:Dictionary=state.cast_preset if bool(state.active) else state.get("retired_cast_preset",{})
        var cast_lifetime:float=P.duration(cast_preset) if bool(state.active) else float(state.get("retire_until",0.0))
        if not bool(state.get("ability",false)) and not cast_preset.is_empty() and time<cast_lifetime:
            _draw_preset(cast_preset,time,anchors,provider)
    var ability_started:int=Time.get_ticks_usec()
    var ability_ids:Array=ability_tracks.keys()
    ability_ids.sort()
    for ability_id in ability_ids:
        var track:Dictionary=ability_tracks[ability_id]
        var elapsed:int=maxi(0,_visual_tick(world)-int(track.start_tick))
        var time:float=float(elapsed)/60.0
        var active:bool=bool(track.get("active",false))
        var preset:Dictionary=track.get("preset",{}) if active else track.get("retired_preset",{})
        if preset.is_empty():continue
        var lifetime:float=P.duration(preset) if active else float(track.get("retire_until",0.0))
        if time>=lifetime:
            if not active:ability_tracks.erase(ability_id)
            continue
        var anchors:Dictionary={}
        for anchor in ABILITY_ANCHORS:
            anchors[anchor]=_sample_ability_anchor(track,anchor,time,offset)
        var provider:Callable=func(name:String,t:float)->Vector2:
            return _sample_ability_anchor(track,name,t,offset)
        _draw_preset(preset,time,anchors,provider)
        ability_tracks_rendered+=1
        vfx_event_count+=1
    ability_vfx_us=Time.get_ticks_usec()-ability_started
    var ids:Array=active_events.keys()
    ids.sort()
    var hit_counts:Dictionary={}
    for event_id in ids:
        var hit_event:Dictionary=active_events[event_id].event
        if not composer_fist_enabled and String(hit_event.get("attack",""))=="avatar_fist":continue
        if String(hit_event.get("result",""))!="hit":continue
        var event_tick:int=int(hit_event.get("tick",0))
        hit_counts[event_tick]=int(hit_counts.get(event_tick,0))+1
    for event_id in ids:
        var state:Dictionary=active_events[event_id]
        if not composer_fist_enabled and String(state.event.get("attack",""))=="avatar_fist":continue
        var role:String=String(state.role)
        var preset:Dictionary=bank[role]
        var age:float=float(_event_age(world,state))/60.0
        if age>=P.duration(preset):continue
        var event:Dictionary=state.event
        var visual:Dictionary=event_visual(event,preset,int(hit_counts.get(int(event.get("tick",0)),0)),offset)
        var point:Vector2=visual.point
        var anchors:Dictionary={"origin":point,"hand":point,"target":point}
        _draw_preset(visual.preset,age,anchors,Callable())
        vfx_event_count+=1
    renderer.batch.flush()
    renderer.batch.defer_finish=previous_defer_finish
    pixel_fx_draw_us=Time.get_ticks_usec()-started
    if active_layers>0:
        var composite_started:int=Time.get_ticks_usec()
        out=_composite(out)
        composite_us=Time.get_ticks_usec()-composite_started
    vfx_us=Time.get_ticks_usec()-started
    return out

func save()->PackedByteArray:
    var reaction_data:Array=[]
    for state in reactions:
        if state.is_empty():
            reaction_data.append({})
        else:
            reaction_data.append({"id":state.id,"event_tick":state.event_tick,"frozen_at":state.frozen_at,"anim_id":state.anim_id,"severity":state.get("severity",Impact.Severity.HEAVY),"base_pose":state.base_pose.duplicate(true),"pose":state.pose.duplicate(true),"phase":state.phase,"last_age":state.last_age,"anim_steps":state.anim_steps,"down_started_age":state.get("down_started_age",-1),"recovery_started":state.get("recovery_started",false),"recovery_start_age":state.get("recovery_start_age",-1),"recovery_pose":state.get("recovery_pose",{}).duplicate(true),"snapshot":state.animator.snapshot()})
    return var_to_bytes({"version":4,"profile_signature":Profiles.signature(),"bank_signature":bank_signature,"reaction_enabled":reaction_enabled,"last_tick":last_tick,"last_event_count":last_event_count,"last_contact_count":last_contact_count,"casts":casts.duplicate(true),"active_events":active_events.duplicate(true),"ability_tracks":ability_tracks.duplicate(true),"reactions":reaction_data})

func restore(bytes:PackedByteArray)->bool:
    var value=bytes_to_var(bytes)
    if typeof(value)!=TYPE_DICTIONARY:return false
    var data:Dictionary=value
    if int(data.get("version",-1))!=4:return false
    if int(data.get("profile_signature",-1))!=Profiles.signature():return false
    if int(data.get("bank_signature",-1))!=bank_signature:return false
    reaction_enabled=bool(data.get("reaction_enabled",true))
    last_tick=int(data.last_tick)
    last_event_count=int(data.last_event_count)
    last_contact_count=int(data.last_contact_count)
    casts=data.casts.duplicate(true)
    active_events=data.active_events.duplicate(true)
    ability_tracks=data.ability_tracks.duplicate(true)
    reactions=[{},{}]
    for slot in 2:
        var state:Dictionary=data.reactions[slot]
        if state.is_empty():continue
        var severity:int=int(state.get("severity",Impact.Severity.HEAVY))
        var animator=Impact.new(Body.make_rig(),state.base_pose,severity)
        animator.restore(state.snapshot)
        state["animator"]=animator
        state["visual_rig"]=Body.make_rig()
        reactions[slot]=state
    return true
