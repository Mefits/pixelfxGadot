extends "res://lab/unified_motion/workshop_world.gd"
## Bounded planar/spatial actions. Existing match resolver owns damage.
const SpatialKick=preload("res://lab/unified_motion/spatial_kick_clip.gd")
const SpatialChoreo=preload("res://lab/unified_motion/choreography_clip.gd")
const SpatialIdle=preload("res://lab/spatial_lab/spatial_idle_013.gd")
const SpatialEntry=preload("res://lab/spatial_lab/spatial_motion_entry.gd")
const SpatialTraining=preload("res://lab/training_control.gd")
const SpatialBridge=preload("res://lab/unified_motion/spatial_workshop_bridge.gd")
const SpatialFK=preload("res://lab/spatial_lab/spatial_fk.gd")
const SpatialBody=preload("res://lab/spatial_lab/spatial_body.gd")
const SpatialMeshCache=preload("res://lab/unified_motion/spatial_parts_cache.gd")
const SPATIAL_ACTIONS=["spatial_g20","spatial_hook"]
var spatial_clips:Dictionary={}
var spatial_slots:Array=[{},{}]
var spatial_enabled:bool=false
var bridge_cache:Array=[{},{}]
## Derived, bounded single-entry memo per fighter. Not serialized; identical
## seed+clip rebuilds exactly the same samples if the memo is cold.
var bridge_memo:Array=[{},{}]
var bridge_preflight:Array=[{},{}]
var bridge_reject:Array=["",""]
const INTERRUPT_BLEND:int=8
var bridge_rigs:Array=[SpatialFK.new(),SpatialFK.new()]
var bridge_bodies:Array=[SpatialBody.new(),SpatialBody.new()]

func _init(gap:float=52.,stop_enabled:bool=true,policy:int=2,abilities:bool=true,variant:int=1,document:Dictionary={},knockdown:bool=true,jump_settings:Dictionary={},profiles:Array=[{},{}],workshop:bool=true,spatial:bool=false):
    super(gap,stop_enabled,policy,abilities,variant,document,knockdown,jump_settings,profiles,workshop)
    spatial_enabled=spatial
    if not spatial:return
    var art:Dictionary=SpatialTraining.new().walker.pose
    var kick=SpatialKick.new()
    var hook=SpatialChoreo.new()
    var idle=SpatialIdle.new()
    idle.mode=3
    idle.setup(art)
    idle.idle(16)
    var prior:Dictionary=SpatialEntry.sample(idle.rig,art)
    idle.idle(17)
    var now:Dictionary=SpatialEntry.sample(idle.rig,art)
    if not kick.bake(art) or not hook.bake(SpatialChoreo.Player.Asset.read(SpatialChoreo.HOOK),now,prior):
        spatial_enabled=false
        push_error("Spatial source rejected")
        return
    spatial_clips={"spatial_g20":kick,"spatial_hook":hook}
    for id in SPATIAL_ACTIONS:
        var clip=spatial_clips[id]
        # Kernel owns the action clock. Its planar track is a placeholder;
        # the only marker is emitted by the existing Kernel and resolver.
        var b:Dictionary={"frames":[],"roots":[],"feet":[],"markers":{clip.marker:clip.events(clip.marker)},"loop":false}
        for f in clip.frames:
            b.frames.append(guard.duplicate(true))
            b.roots.append([0.,0.])
            b.feet.append({})
        bank[id]=b

func rule_for(action:String)->Dictionary:
    if action in SPATIAL_ACTIONS:return super.rule_for("kick") if spatial_enabled else {}
    return super.rule_for(action)

func capture(slot:int,cmd:Dictionary)->void:
    var s:Dictionary=actors[slot]
    var state:Dictionary=spatial_slots[slot]
    if freeze==0 and not state.is_empty() and not state.get("recover",false) and state.get("seed",{}).has("entry_travel"):
        var path:Array=state.seed.entry_travel
        var age:int=int(state.age)+1
        if age<path.size() and float(path[age])-float(path[age-1])>approach_budget+.000001:
            # Opponent motion can invalidate a preflighted root corridor.
            # Cancel before its next frame, not by sliding planted toes or
            # forcing the existing pushbox to teleport a fighter.
            s.action=""
            s.remaining=0
            s.buffer=""
            s.interrupt=true
            interrupted(slot)
    var requested:String=str(cmd.get("action",""))
    var braking:bool=workshop_enabled and owned[slot] and walkers[slot].sprint_active and absf(walkers[slot].ground_speed)>.01
    var neutral:bool=not bool(cmd.get("forward",false)) and not bool(cmd.get("back",false)) and not bool(cmd.get("guard",false)) and not queued[slot]
    super.capture(slot,cmd)
    if not spatial_enabled:return
    var direct:bool=requested in SPATIAL_ACTIONS and moving_request(slot) and not bool(cmd.get("guard",false)) and not queued[slot]
    if s.buffer in SPATIAL_ACTIONS and not neutral and not direct:
        # No hidden auto-brake or delayed ground move after a jump/guard.
        s.buffer=""
        return
    if requested in SPATIAL_ACTIONS and braking and neutral and not airborne(slot) and s.stun==0 and s.remaining==0 and not s.interrupt:
        # The ordinary 12-tick buffer cannot span the 16-tick sprint
        # brake. Allow the real WalkControl brake to finish, then run
        # stationary preflight; the attack's own marker is not retimed.
        s.expires=tick+maxi(BUFFER,ceili(absf(walkers[slot].ground_speed)/(Walk.RUN_BRAKE/60.))+2)

func can_start(slot:int,action:String)->bool:
    if action in SPATIAL_ACTIONS:
        if not spatial_enabled or actors[slot].remaining!=0 or actors[slot].guard or actors[slot].interrupt or queued[slot] or airborne(slot) or owns_controlled_flight(slot) or uses_down_geometry(slot) or float(actors[slot].push_v)!=0.:return false
        if spatial_slots[slot].get("recover",false):return false
        var moving:bool=absf(walkers[slot].ground_speed)>=.01
        if moving and not moving_request(slot):return false
        return prepare_bridge(slot,action,moving)
    return super.can_start(slot,action)

func moving_request(slot:int)->bool:
    # First qualified direct entry: forward sprint, either fighter.
    # Backpedal/flight retain the existing rejected or brake-first paths.
    return workshop_enabled and owned[slot] and walkers[slot].sprint_active and walkers[slot].ground_speed>.01 and walkers[slot].direction==1 and inputs[slot]==1 and sprints[slot]

func moving_seed(slot:int)->Dictionary:
    var source=walkers[slot]
    var w=Walk.new({},source.profile,source.programs)
    w.snapshot_asset_signature=Snapshot.asset_signature(source)
    if not Snapshot.restore(w,Jump.new(),Snapshot.save(source,jumps[slot],true)):return {}
    w.x=(root_x(slot)-float(origins[slot]))*facing(slot)
    var origin:float=w.x
    var travel:Array=[]
    var first_pose:Dictionary={}
    for age in 18:
        w.step(0,false)
        travel.append(w.x-origin)
        if age==0:first_pose=w.pose.duplicate(true)
        if absf(w.ground_speed)<.01:
            if travel.size()<2 or float(travel[-1])>approach_budget+.000001:return {}
            return {"pose":first_pose,"previous":players[slot].final_pose.duplicate(true),"lead":source.guard_lead,"end_pose":w.pose.duplicate(true),"entry_travel":travel,"entry_speed":source.ground_speed}
    return {}

func prepare_bridge(slot:int,id:String,moving:bool=false)->bool:
    var p=players[slot]
    var seed:Dictionary={"pose":p.final_pose.duplicate(true),"previous":p.previous.duplicate(true),"lead":walkers[slot].guard_lead}
    if moving:
        seed=moving_seed(slot)
        if seed.is_empty():
            bridge_reject[slot]="incompatible moving root corridor"
            return false
    var cached:Dictionary=bridge_preflight[slot]
    if cached.get("id","")==id and cached.get("seed",{})==seed:return cached.accepted
    var memo:Dictionary=bridge_memo[slot]
    if memo.get("id","")==id and memo.get("seed",{})==seed:
        bridge_preflight[slot]=memo
        bridge_reject[slot]=""
        return true
    var bridge=SpatialBridge.new()
    var lifted:Dictionary=bridge.lifted(p.final_pose)
    var xy:float=0.
    for joint in lifted.xyz:
        var q:Vector3=lifted.xyz[joint]
        xy=maxf(xy,Vector2(q.x,q.y).distance_to(p.rig.point(joint)))
    var accepted:bool=xy<.0001 and bridge.bake(spatial_clips[id],seed)
    bridge_reject[slot]="" if accepted else ("incompatible planar profile" if xy>=.0001 else bridge.error)
    bridge_preflight[slot]={"seed":seed,"id":id,"accepted":accepted,"samples":bridge.samples,"parts":{},"max_step":bridge.max_step,"anchor_error":bridge.max_anchor_error,"bone_error":bridge.max_bone_error}
    if accepted:bridge_memo[slot]=bridge_preflight[slot]
    return accepted

func can_cancel(slot:int)->bool:
    if actors[slot].action in SPATIAL_ACTIONS or actors[slot].buffer in SPATIAL_ACTIONS:return false
    return super.can_cancel(slot)

func started(slot:int,previous_action:String,next:String,cancelled:bool,old_remaining:int)->void:
    super.started(slot,previous_action,next,cancelled,old_remaining)
    if next in SPATIAL_ACTIONS:
        assert(bridge_preflight[slot].get("accepted",false))
        bridge_cache[slot]=bridge_preflight[slot]
        bridge_preflight[slot]={}
        spatial_slots[slot]={"id":next,"age":0,"seed":bridge_cache[slot].seed,"bridge":true}

func motion_command(slot:int,action:String,command:Dictionary)->Dictionary:
    if not spatial_slots[slot].is_empty() and not spatial_slots[slot].get("recover",false) and not action in SPATIAL_ACTIONS:
        spatial_slots[slot]={}
        bridge_cache[slot]={}
    command=super.motion_command(slot,action,command)
    if action in SPATIAL_ACTIONS:
        command.speed=0.
        command.travel_limit=0.
        eligible[slot]=false
        retreat_steps[slot]=0.
    return command

func advance_positions()->void:
    super.advance_positions()
    for i in 2:
        if not spatial_slots[i].is_empty():
            if spatial_slots[i].get("recover",false):
                advance_spatial_recovery(i)
                continue
            spatial_slots[i].age=players[i].age-1
            var s:Dictionary=spatial_slots[i]
            var travel:Array=s.seed.get("entry_travel",[])
            if s.age<travel.size():
                var delta:float=float(travel[s.age])-(0. if s.age==0 else float(travel[s.age-1]))
                actors[i].x=float(actors[i].x)+delta*facing(i)
            if s.get("bridge",false) and s.age==spatial_clips[s.id].frames.size()-1:
                # Exact aligned legacy endpoint. Hand ownership back to
                # the original Walk controller without resetting to idle.
                var w=walkers[i]
                w.x=(root_x(i)-float(origins[i]))*facing(i)
                w.pose=s.seed.get("end_pose",s.seed.pose).duplicate(true)
                w.previous_pose=w.pose.duplicate(true)
                w.rig.evaluate(w.pose)
                w.paths=SpatialTraining.Punch.pose_intent(w.pose,w.rig).paths
                w.capture_transition()
                w.direction=0
                owned[i]=true
                publish_pose(i)

func spatial_active(slot:int)->bool:
    return spatial_enabled and not spatial_slots[slot].is_empty() and not uses_down_geometry(slot)

func spatial_parts(slot:int)->Array:
    if not spatial_active(slot):return []
    var s:Dictionary=spatial_slots[slot]
    if s.get("recover",false):
        var sample:Dictionary=s.recover_sample
        SpatialEntry.write_exact(bridge_rigs[slot],sample)
        return bridge_bodies[slot].make(bridge_rigs[slot],sample.pose)
    if s.get("bridge",false) and bridge_cache[slot].samples.has(s.age):
        var cache:Dictionary=bridge_cache[slot].parts
        if not cache.has(s.age):
            var q:Dictionary=bridge_cache[slot].samples[s.age]
            SpatialEntry.write_exact(bridge_rigs[slot],q)
            cache[s.age]=bridge_bodies[slot].make(bridge_rigs[slot],q.pose)
            SpatialMeshCache.freeze(cache[s.age])
        # View now copies only changed material headers. The derived mesh
        # itself is immutable, including nested coordinates.
        return cache[s.age]
    return spatial_clips[s.id].parts(s.age)

func spatial_sample(slot:int)->Dictionary:
    var s:Dictionary=spatial_slots[slot]
    if s.get("recover",false):return s.recover_sample
    if s.get("bridge",false) and bridge_cache[slot].samples.has(s.age):return bridge_cache[slot].samples[s.age]
    return spatial_clips[s.id].frames[clampi(s.age,0,spatial_clips[s.id].frames.size()-1)]

func spatial_project(slot:int,id:String)->Vector2:
    var s:Dictionary=spatial_slots[slot]
    var q:Vector3=spatial_sample(slot).xyz[id]
    var p:=Vector2(q.x,q.y)
    return Vector2(root_x(slot)+p.x*facing(slot),float(actors[slot].y)+p.y)

func point(slot:int,id:String)->Vector2:
    if spatial_active(slot):return spatial_project(slot,id)
    return super.point(slot,id)

func tip(slot:int,id:String)->Vector2:
    if spatial_active(slot):return spatial_project(slot,id)
    return super.tip(slot,id)

func interrupted(slot:int)->void:
    var state:Dictionary=spatial_slots[slot]
    var recovery:Dictionary={}
    if spatial_active(slot):
        var current:Dictionary=spatial_sample(slot).duplicate(true)
        # Preserve the last actually resolved silhouette during hitstop.
        var prior:Dictionary=current
        if state.get("recover",false):prior=state.recover_prior
        elif state.age>0:
            var old:int=state.age-1
            prior=bridge_cache[slot].samples.get(old,spatial_clips[state.id].frames[old])
        recovery={"id":state.id,"age":state.age,"bridge":false,"recover":true,"recover_age":0,"recover_seed":current,"recover_prior":prior.duplicate(true),"recover_sample":current,"recover_error":""}
    super.interrupted(slot)
    spatial_slots[slot]=recovery
    bridge_cache[slot]={}
    bridge_preflight[slot]={}

func advance_spatial_recovery(slot:int)->void:
    var s:Dictionary=spatial_slots[slot]
    if uses_down_geometry(slot):
        # A qualified knockdown pose owns its own geometry; never layer a
        # different spatial hurtbox over the prone reaction.
        spatial_slots[slot]={}
        return
    s.recover_age+=1
    if s.recover_age>=INTERRUPT_BLEND:
        spatial_slots[slot]={}
        return
    var bridge=SpatialBridge.new()
    var yaw:int=roundi(float(s.recover_seed.yaw)/SpatialFK.TURN)*SpatialFK.TURN
    var target:Dictionary=bridge.lifted(players[slot].final_pose,yaw)
    var e=SpatialEntry.new(s.recover_seed,s.recover_prior)
    var sample:Dictionary=bridge.transition(e,target,s.recover_age,INTERRUPT_BLEND,"far",not airborne(slot))
    if sample.is_empty():
        # Still preserve fixed bone lengths. This free recovery has no
        # qualified planted-contact guarantee; report it explicitly.
        s.recover_error=bridge.error
        sample=bridge.transition(e,target,s.recover_age,INTERRUPT_BLEND,"far",false)
    s.recover_sample=sample

func save()->PackedByteArray:
    return var_to_bytes([112,super.save(),spatial_enabled,spatial_slots])

func restore(bytes:PackedByteArray)->void:
    var s:Array=bytes_to_var(bytes)
    assert(s[0]==112 and s[2]==spatial_enabled)
    super.restore(s[1])
    spatial_slots=s[3]
    bridge_preflight=[{},{}]
    for i in 2:
        var state:Dictionary=spatial_slots[i]
        if state.get("bridge",false):
            if bridge_cache[i].get("id","")!=state.id or bridge_cache[i].get("seed",{})!=state.seed:
                if bridge_memo[i].get("id","")==state.id and bridge_memo[i].get("seed",{})==state.seed:
                    bridge_cache[i]=bridge_memo[i]
                else:
                    var bridge=SpatialBridge.new()
                    assert(bridge.bake(spatial_clips[state.id],state.seed))
                    bridge_cache[i]={"seed":state.seed,"id":state.id,"accepted":true,"samples":bridge.samples,"parts":{},"max_step":bridge.max_step,"anchor_error":bridge.max_anchor_error,"bone_error":bridge.max_bone_error}
                    bridge_memo[i]=bridge_cache[i]
        else:bridge_cache[i]={}
