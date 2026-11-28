extends "res://lab/unified_motion/authored_world.gd"
const Toe=preload("res://lab/support_adaptation_077.gd")
const KnockdownPose=preload("res://lab/unified_motion/knockdown_pose.gd")
const LowLeg=preload("res://lab/leg_constraints_082.gd")
const LowAction:String="ground_strike"
const LowMarker:int=12
const LowLength:int=26
const LowRule:Dictionary={"damage":8,"hitstun":20,"blockstun":8,"freeze":3}
const FALL_TICKS:int=10
const DOWN_TICKS:int=18
const RECOVERY_TICKS:int=12
const RELAUNCH_BLEND_TICKS:int=12
const TOTAL_TICKS:int=DOWN_TICKS+RECOVERY_TICKS
var knockdown_enabled:bool=false
var down_state:Array=[{},{}]
var knockdown_log:Array=[]
var pose_adapter=KnockdownPose.new()
var contact_rigs:Array=[Body.make_rig(),Body.make_rig()]

func _init(gap:float=30.,stop_enabled:bool=true,profile:int=2,enabled:bool=true,document:Dictionary={},knockdown:bool=false):
    super(gap,stop_enabled,profile,enabled,document)
    knockdown_enabled=knockdown
    for i in 2:down_state[i]={"pending":false,"age":-1,"entry":{}}
    if knockdown_enabled:install_low_action()

# A fixed authored crouching palm/uppercut, not a target-seeking hitbox.
# The ordinary kernel still owns action age, transitions, FK/IK and marker.
# Only explicit opt-in knockdown worlds expose this named research move.
func low_document()->Dictionary:
    var start:Dictionary=players[0].final_pose.duplicate(true)
    var low:Dictionary=start.duplicate(true)
    low.angles.hips=85.
    low.angles.chest=45.
    low.angles.head=-65.
    low.angles.shoulder_turn=45.
    low.angles.pelvis_turn=45.
    low.angles.shoulder_near=-28.
    low.angles.elbow_near=-16.
    low.angles.shoulder_far=12.
    low.angles.elbow_far=-65.
    for side in LowLeg.SIDES:
        low.angles["thigh_"+side]=-65.
        LowLeg.put(low,side,105.,0.)
    var keys:Array=[]
    var mask:Array=Asset.CHANNELS+Asset.LEG_CHANNELS
    for item in [[0,start,0.],[8,low,6.],[LowMarker,low,6.],[18,low,4.],[LowLength,start,0.]]:
        var angles:Dictionary={}
        for channel in mask:angles[channel]=float(item[1].angles[channel])
        keys.append({"t":float(item[0])/60.,"angles":angles,"root":[float(item[2])*.25,float(item[2])]})
    return {"version":2,"id":LowAction,"name":"Ground palm","kind":"action","duration":float(LowLength)/60.,"fps":60,"easing":"smooth","loop":false,"keys":keys,"events":[{"t":float(LowMarker)/60.,"kind":"strike","anchor":"hand_near"}],"goals":[{"joint":"hand_near","xy":[43.,-6.],"clock":"action","center":float(LowMarker)/LowLength,"width":.23,"weight":1.,"priority":2}]}

func install_low_action()->void:
    var doc:Dictionary=low_document()
    assert(Asset.problem(doc)=="")
    var asset:Dictionary=Asset.build(doc,60)
    bank[LowAction]=asset.bank[LowAction]
    for p in players:
        if p.art.is_empty():p.art={"programs":{},"signature":""}
        p.art.programs[LowAction]=asset.goals.duplicate(true)

func rule_for(action:String)->Dictionary:
    if action==LowAction:return LowRule if knockdown_enabled else {}
    return super.rule_for(action)

func can_start(slot:int,action:String)->bool:
    if action==LowAction:return knockdown_enabled and not airborne(slot) and not uses_down_geometry(slot) and actors[slot].remaining==0
    return super.can_start(slot,action)

func can_cancel(slot:int)->bool:
    if actors[slot].action==LowAction or actors[slot].buffer==LowAction:return false
    return super.can_cancel(slot)

func motion_command(slot:int,action:String,command:Dictionary)->Dictionary:
    command=super.motion_command(slot,action,command)
    if action==LowAction:
        command.speed=0.
        command.travel_limit=0.
    return command

func after_resolve(ev:Dictionary)->void:
    super.after_resolve(ev)
    if not knockdown_enabled or ev.result!="hit":return
    var i:int=ev.target
    if ev.attack=="slam":
        begin_knockdown(i,"slam")
    elif ev.attack==LowAction and uses_down_geometry(i) and not airborne(i):
        # A successful low re-hit lifts using the same existing launch
        # parameters and world gravity. Never create damage or a new marker.
        var s:Dictionary=actors[i]
        s.vy=Skills.EXTRA.launch.vy
        s.push_v=maxf(float(s.push_v),float(Skills.EXTRA.launch.push))
        s.juggled=false
        # At the hit marker the target is still lying. Keep the exact
        # contacted silhouette through hitstop, then blend to the live
        # airborne reaction instead of instantly standing it up.
        down_state[i]={"pending":false,"age":-1,"entry":presentation_pose(i),"relaunch":true,"air_age":0}
        knockdown_log.append([tick,i,"ground_relaunch"])
    elif airborne(i) and not down_state[i].get("relaunch",false):
        down_state[i]={"pending":false,"age":-1,"entry":{}}

# The same actual resolved hit starts this pose phase. No second damage or
# flight solver. The source recipe is the terminal 095 pose; actor y/vy
# and push_v are still owned by Combat.
func begin_knockdown(slot:int,source:String)->void:
    if not knockdown_enabled:return
    down_state[slot]={"pending":true,"age":-1,"entry":presentation_pose(slot),"air_age":0}
    knockdown_log.append([tick,slot,source])

func advance_positions()->void:
    super.advance_positions()
    if not knockdown_enabled:return
    for i in 2:
        var d:Dictionary=down_state[i]
        var s:Dictionary=actors[i]
        if d.get("relaunch",false):
            d.air_age=int(d.air_age)+1
            if d.air_age>=RELAUNCH_BLEND_TICKS:down_state[i]={"pending":false,"age":-1,"entry":{}}
            continue
        if d.pending and s.evade_left>0:
            down_state[i]={"pending":false,"age":-1,"entry":{}}
            knockdown_log.append([tick,i,"escape"])
            continue
        if d.pending and not airborne(i):
            # Land from the last actual airborne silhouette, not upright idle.
            d.entry=presentation_pose(i)
            d.pending=false
            d.age=0
            # Existing push damping is the slide integrator; no extra root.
            s.push_v=maxf(float(s.push_v),.84)
            s.stun=maxi(int(s.stun),TOTAL_TICKS)
            s.buffer=""
            knockdown_log.append([tick,i,"land"])
        elif d.pending:
            d.air_age=int(d.get("air_age",0))+1
        elif d.age>=0:
            if airborne(i):
                down_state[i]={"pending":false,"age":-1,"entry":{}}
                continue
            d.age+=1
            if d.age>=TOTAL_TICKS:
                down_state[i]={"pending":false,"age":-1,"entry":{}}
                knockdown_log.append([tick,i,"ready"])
            else:
                # This is an extension of existing stun, not a new action or
                # damage resolver. Never shorten a subsequent hit's stun.
                s.stun=maxi(int(s.stun),TOTAL_TICKS-int(d.age))

func presentation_phase(slot:int)->String:
    var d:Dictionary=down_state[slot]
    if not knockdown_enabled:return "NORMAL"
    if d.get("relaunch",false):return "RELAUNCH_AIR"
    if d.pending:return "SLAM_AIR"
    if d.age<0:return "NORMAL"
    if d.age<FALL_TICKS:return "FALL"
    if d.age<DOWN_TICKS:return "DOWN"
    return "RECOVERY"

func presentation_pose(slot:int)->Dictionary:
    var base:Dictionary=players[slot].final_pose
    var d:Dictionary=down_state[slot]
    if not knockdown_enabled or d.is_empty():return base.duplicate(true)
    if d.get("relaunch",false):
        return pose_adapter.blend(d.entry,base,smoothstep(0.,float(RELAUNCH_BLEND_TICKS),float(d.air_age)))
    if d.pending:
        var a:Dictionary=d.entry
        var b:Dictionary=pose_adapter.terminal(a)
        # Bounded rotation in the existing flight; no additional altitude.
        var weight:float=.66*smoothstep(0.,12.,float(d.get("air_age",0)))
        return pose_adapter.blend(a,b,weight)
    if d.age<0:return base.duplicate(true)
    var terminal:Dictionary=pose_adapter.terminal(d.entry)
    if d.age<DOWN_TICKS:
        return pose_adapter.blend(d.entry,terminal,smoothstep(0.,float(FALL_TICKS),float(d.age)))
    return pose_adapter.blend(terminal,base,smoothstep(float(DOWN_TICKS),float(TOTAL_TICKS),float(d.age)))

# Every collector (ordinary markers, Ability, Aura) already calls point/
# center/tip. Publish exactly the same local pose as the renderer during
# knockdown. Retain the original single torso-circle radius and resolver.
func uses_down_geometry(slot:int)->bool:
    if not knockdown_enabled or down_state[slot].is_empty():return false
    return bool(down_state[slot].pending) or int(down_state[slot].age)>=0 or bool(down_state[slot].get("relaunch",false))

func point(slot:int,id:String)->Vector2:
    if not uses_down_geometry(slot):return super.point(slot,id)
    var r=contact_rigs[slot]
    r.evaluate(presentation_pose(slot))
    var p:Vector2=r.point(id)
    return Vector2(root_x(slot)+p.x*facing(slot),p.y+float(actors[slot].y))

func tip(slot:int,id:String)->Vector2:
    if not uses_down_geometry(slot):return super.tip(slot,id)
    var p:Vector2=point(slot,id)
    if id.begins_with("foot_"):
        var v:Vector2=Toe.toe_vector(presentation_pose(slot),id.trim_prefix("foot_"))
        p+=Vector2(v.x*facing(slot),v.y)
    return p

func decode_knockdown_snapshot(bytes:PackedByteArray)->Array:
    var s:Variant=bytes_to_var(bytes)
    if not (s is Array and s.size()==5 and s[0]==12 and s[1]==knockdown_enabled and s[2] is PackedByteArray):return []
    var authored:Array=super.decode_authored_snapshot(s[2])
    if authored.is_empty():return []
    return [s,authored]

func accepts_knockdown_snapshot(bytes:PackedByteArray)->bool:
    return not decode_knockdown_snapshot(bytes).is_empty()

func save()->PackedByteArray:
    return var_to_bytes([12,knockdown_enabled,super.save(),down_state,knockdown_log])

func restore(bytes:PackedByteArray)->void:
    var decoded:Array=decode_knockdown_snapshot(bytes)
    if decoded.is_empty():
        push_error("Incompatible knockdown snapshot")
        return
    var s:Array=decoded[0]
    super.restore_authored_payload(decoded[1])
    down_state=s[3]
    knockdown_log=s[4]
