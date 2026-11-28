extends "res://lab/unified_010/world.gd"
## 0.10b: the original T WalkControl and JumpControl own neutral input
## and controlled flight. Combat still owns x/y, pushbox, hits and stun.
## The adapter publishes their actual solved local pose to the existing rig
## BEFORE the inherited collector runs. No second movement or contact engine.
const Walk=preload("res://lab/walk_control.gd")
const Jump=preload("res://lab/jump_control.gd")
const Snapshot=preload("res://lab/unified_motion/workshop_snapshot.gd")
const Profile=preload("res://lab/fighter_profile.gd")
var walkers:Array=[]
var jumps:Array=[]
var origins:Array=[]
var owned:Array=[true,true]
var eligible:Array=[false,false]
var inputs:Array=[0,0]
var sprints:Array=[false,false]
var queued:Array=[false,false]
var held_jump:Array=[false,false]
var settings:Dictionary=Jump.DEFAULTS.duplicate(true)
var workshop_enabled:bool=true

func _init(gap:float=52.,stop_enabled:bool=true,policy:int=2,abilities:bool=true,variant:int=1,document:Dictionary={},knockdown:bool=true,jump_settings:Dictionary={},profiles:Array=[{},{}],workshop:bool=true):
    super(gap,stop_enabled,policy,abilities,variant,document,knockdown)
    workshop_enabled=workshop
    configure_workshop(jump_settings)
    for i in 2:
        var w=Walk.new({},profiles[i])
        w.travel_limit=165.
        w.step(0) # same initial tick as Training.new()
        walkers.append(w)
        jumps.append(Jump.new())
        origins.append(root_x(i))
        if workshop_enabled:publish_pose(i)

func configure_workshop(value:Dictionary)->void:
    var validated=Jump.new()
    validated.configure(value)
    settings={"height_scale":validated.height_scale,"flight_seconds":float(validated.flight_ticks)/60.,"power_scale":validated.power_scale,"tuck_scale":validated.tuck_scale,"second_height_scale":validated.second_height_scale,"second_speed_scale":validated.second_speed_scale,"second_power_scale":validated.second_power_scale}

func owns_controlled_flight(slot:int)->bool:
    return workshop_enabled and jumps.size()==2 and jumps[slot].state!=0

func can_start(slot:int,action:String)->bool:
    if owns_controlled_flight(slot):return false
    return super.can_start(slot,action)

func step(left:Dictionary,right:Dictionary)->void:
    if not workshop_enabled:
        super.step(left,right)
        return
    var commands:Array=[left.duplicate(true),right.duplicate(true)]
    eligible=[false,false]
    for i in 2:
        var c:Dictionary=commands[i]
        inputs[i]=int(bool(c.get("forward",false)))-int(bool(c.get("back",false)))
        sprints[i]=bool(c.get("sprint",c.get("modifier",false)))
        var raw:int=int(c.get("edge",0))
        var named:bool=bool(c.get("jump",false))
        var edge:bool=(named and not held_jump[i]) or (raw&256)!=0
        held_jump[i]=named
        if named or (raw&256)!=0:
            c.erase("jump")
            c.erase("action")
            c.edge=0
        var s:Dictionary=actors[i]
        var j=jumps[i]
        if edge and not bool(c.get("guard",false)) and s.stun==0 and s.remaining==0 and not s.interrupt and (not airborne(i) or j.can_second()):
            queued[i]=true
    super.step(commands[0],commands[1])

func motion_command(slot:int,action:String,command:Dictionary)->Dictionary:
    command=super.motion_command(slot,action,command)
    if not workshop_enabled:return command
    var s:Dictionary=actors[slot]
    var free:bool=action.is_empty() and s.remaining==0 and s.stun==0 and not command.has("action") and float(s.push_v)==0. and not uses_down_geometry(slot) and (not airborne(slot) or owns_controlled_flight(slot))
    eligible[slot]=free
    if not free:
        if owned[slot]:
            walkers[slot].suspend_motion()
            owned[slot]=false
        queued[slot]=false
        return command
    var w=walkers[slot]
    var j=jumps[slot]
    # Rebase the T controller to the actual last combat pose after action/
    # reaction. This never teleports actor x; only the controller's local
    # support coordinates are synchronized to the one arena position.
    w.x=(root_x(slot)-float(origins[slot]))*facing(slot)
    if not owned[slot]:
        var p=players[slot]
        w.pose=p.final_pose.duplicate(true)
        w.previous_pose=p.previous.duplicate(true)
        w.paths=p.paths.duplicate(true)
        w.rig.evaluate(w.pose)
        w.suspend_motion()
        w.direction=0
        w.capture_transition()
        owned[slot]=true
    if queued[slot]:
        queued[slot]=false
        if not s.guard:
            if j.state==0:
                j.configure(settings)
                if j.start(w,inputs[slot]):
                    jump_log.append([tick,slot,"first",root_x(slot),j.launch_vx*facing(slot)/60.])
            elif j.try_second(w,inputs[slot]):
                jump_log.append([tick,slot,"second",root_x(slot),j.vx*facing(slot)/60.])
    # Neutral Hybrid gait and old retreat must NOT move this fighter.
    command.speed=0.
    command.travel_limit=0.
    retreat_steps[slot]=0.
    return command

func advance_positions()->void:
    super.advance_positions()
    if not workshop_enabled:return
    for i in 2:
        if not eligible[i]:continue
        var w=walkers[i]
        var j=jumps[i]
        var s:Dictionary=actors[i]
        var old_x:float=w.x
        var old_y:float=s.y
        var was_air:bool=j.state==2 and j.altitude>0.
        var command:int=0 if s.guard else inputs[i]
        if j.state!=0:j.step(w,command)
        else:w.step(command,sprints[i] and not s.guard)
        s.x=float(s.x)+(w.x-old_x)*facing(i)
        s.y=-j.altitude
        s.vy=float(s.y)-old_y if j.state==2 else 0.
        if was_air and j.state==0:
            landings.append([tick,i])
        publish_pose(i)

func publish_pose(slot:int)->void:
    var w=walkers[slot]
    var p=players[slot]
    p.previous=w.previous_pose.duplicate(true) if not w.previous_pose.is_empty() else w.pose.duplicate(true)
    p.pose=w.pose.duplicate(true)
    p.final_pose=w.pose.duplicate(true)
    p.paths=w.paths.duplicate(true)
    p.rig.evaluate(p.final_pose)
    p.anchors=p.world_anchors()
    p.style=clampf((absf(w.ground_speed)/60.-1.)/.85,0.,1.) if w.sprint_active and w.direction>0 else 0.

func interrupted(slot:int)->void:
    super.interrupted(slot)
    if not workshop_enabled or jumps.size()!=2:return
    # Existing Combat y/vy retain the last exact controlled-flight
    # position and velocity. Subsequent impulse and gravity are Combat's.
    jumps[slot]=Jump.new()
    walkers[slot].suspend_motion()
    owned[slot]=false
    queued[slot]=false

func save()->PackedByteArray:
    var motion:Array=[]
    for i in 2:motion.append(Snapshot.save(walkers[i],jumps[i]))
    return var_to_bytes([111,super.save(),workshop_enabled,settings,origins,owned,queued,held_jump,motion])

func restore(bytes:PackedByteArray)->void:
    var s:Array=bytes_to_var(bytes)
    assert(s[0]==111 and s[2]==workshop_enabled)
    super.restore(s[1])
    settings=s[3]
    origins=s[4]
    owned=s[5]
    queued=s[6]
    held_jump=s[7]
    for i in 2:
        assert(Snapshot.restore(walkers[i],jumps[i],s[8][i]))
