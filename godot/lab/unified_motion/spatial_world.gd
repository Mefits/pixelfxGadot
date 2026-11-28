extends "res://lab/unified_motion/workshop_world.gd"
## Bounded fixed-entry spatial actions. Existing match resolver owns damage.
const SpatialKick=preload("res://lab/unified_motion/spatial_kick_clip.gd")
const SpatialChoreo=preload("res://lab/unified_motion/choreography_clip.gd")
const SpatialIdle=preload("res://lab/spatial_lab/spatial_idle_013.gd")
const SpatialEntry=preload("res://lab/spatial_lab/spatial_motion_entry.gd")
const SpatialTraining=preload("res://lab/training_control.gd")
const SpatialBridge=preload("res://lab/unified_motion/spatial_workshop_bridge.gd")
const SpatialFK=preload("res://lab/spatial_lab/spatial_fk.gd")
const SpatialBody=preload("res://lab/spatial_lab/spatial_body.gd")
const SPATIAL_ACTIONS=["spatial_g20","spatial_hook"]
var spatial_clips:Dictionary={}
var spatial_slots:Array=[{},{}]
var spatial_enabled:bool=false
var bridge_cache:Array=[{},{}]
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

func can_start(slot:int,action:String)->bool:
    if action in SPATIAL_ACTIONS:
        return spatial_enabled and actors[slot].remaining==0 and not airborne(slot) and not owns_controlled_flight(slot) and not uses_down_geometry(slot) and absf(walkers[slot].ground_speed)<.01 and float(actors[slot].push_v)==0.
    return super.can_start(slot,action)

func can_cancel(slot:int)->bool:
    if actors[slot].action in SPATIAL_ACTIONS or actors[slot].buffer in SPATIAL_ACTIONS:return false
    return super.can_cancel(slot)

func started(slot:int,previous_action:String,next:String,cancelled:bool,old_remaining:int)->void:
    super.started(slot,previous_action,next,cancelled,old_remaining)
    if next in SPATIAL_ACTIONS:
        var p=players[slot]
        var seed:Dictionary={"pose":p.final_pose.duplicate(true),"previous":p.previous.duplicate(true),"lead":walkers[slot].guard_lead}
        var bridge=SpatialBridge.new()
        var lifted:Dictionary=bridge.lifted(seed.pose)
        var xy:float=0.
        for id in lifted.xyz:
            var q:Vector3=lifted.xyz[id]
            xy=maxf(xy,Vector2(q.x,q.y).distance_to(p.rig.point(id)))
        var accepted:bool=xy<.0001 and bridge.bake(spatial_clips[next],seed)
        spatial_slots[slot]={"id":next,"age":0,"seed":seed if accepted else {},"bridge":accepted}
        bridge_cache[slot]={"seed":seed,"id":next,"samples":bridge.samples,"parts":{},"max_step":bridge.max_step,"anchor_error":bridge.max_anchor_error,"bone_error":bridge.max_bone_error} if accepted else {}

func motion_command(slot:int,action:String,command:Dictionary)->Dictionary:
    if not spatial_slots[slot].is_empty() and not action in SPATIAL_ACTIONS:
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
            spatial_slots[i].age=players[i].age-1
            var s:Dictionary=spatial_slots[i]
            if s.get("bridge",false) and s.age==spatial_clips[s.id].frames.size()-1:
                # Exact aligned legacy endpoint. Hand ownership back to
                # the original Walk controller without resetting to idle.
                var w=walkers[i]
                w.x=(root_x(i)-float(origins[i]))*facing(i)
                w.pose=s.seed.pose.duplicate(true)
                w.previous_pose=w.pose.duplicate(true)
                w.rig.evaluate(w.pose)
                w.paths=SpatialTraining.Punch.pose_intent(w.pose,w.rig).paths
                w.capture_transition()
                w.direction=0
                owned[i]=true
                publish_pose(i)

func spatial_active(slot:int)->bool:
    return spatial_enabled and not spatial_slots[slot].is_empty()

func spatial_parts(slot:int)->Array:
    if not spatial_active(slot):return []
    var s:Dictionary=spatial_slots[slot]
    if s.get("bridge",false) and bridge_cache[slot].samples.has(s.age):
        var cache:Dictionary=bridge_cache[slot].parts
        if not cache.has(s.age):
            var q:Dictionary=bridge_cache[slot].samples[s.age]
            SpatialEntry.write_exact(bridge_rigs[slot],q)
            cache[s.age]=bridge_bodies[slot].make(bridge_rigs[slot],q.pose)
        # Caller may recolor the top-level primitive dictionaries.
        return cache[s.age].duplicate(true)
    return spatial_clips[s.id].parts(s.age)

func spatial_sample(slot:int)->Dictionary:
    var s:Dictionary=spatial_slots[slot]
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
    super.interrupted(slot)
    spatial_slots[slot]={}
    bridge_cache[slot]={}

func save()->PackedByteArray:
    return var_to_bytes([112,super.save(),spatial_enabled,spatial_slots])

func restore(bytes:PackedByteArray)->void:
    var s:Array=bytes_to_var(bytes)
    assert(s[0]==112 and s[2]==spatial_enabled)
    super.restore(s[1])
    spatial_slots=s[3]
    for i in 2:
        var state:Dictionary=spatial_slots[i]
        if state.get("bridge",false):
            if bridge_cache[i].get("id","")!=state.id or bridge_cache[i].get("seed",{})!=state.seed:
                var bridge=SpatialBridge.new()
                assert(bridge.bake(spatial_clips[state.id],state.seed))
                bridge_cache[i]={"seed":state.seed,"id":state.id,"samples":bridge.samples,"parts":{},"max_step":bridge.max_step,"anchor_error":bridge.max_anchor_error,"bone_error":bridge.max_bone_error}
        else:bridge_cache[i]={}
