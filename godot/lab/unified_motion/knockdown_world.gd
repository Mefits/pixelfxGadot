extends "res://lab/unified_motion/authored_world.gd"
const Toe=preload("res://lab/support_adaptation_077.gd")
const KnockdownPose=preload("res://lab/unified_motion/knockdown_pose.gd")
const FALL_TICKS:int=10
const DOWN_TICKS:int=18
const RECOVERY_TICKS:int=12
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

func after_resolve(ev:Dictionary)->void:
    super.after_resolve(ev)
    if not knockdown_enabled or ev.result!="hit":return
    var i:int=ev.target
    if ev.attack=="slam":
        begin_knockdown(i,"slam")
    elif airborne(i):
        down_state[i]={"pending":false,"age":-1,"entry":{}}

# The same actual resolved hit starts this pose phase. No second damage or
# flight solver. The source recipe is the terminal 095 pose; actor y/vy
# and push_v are still owned by Combat.
func begin_knockdown(slot:int,source:String)->void:
    if not knockdown_enabled:return
    down_state[slot]={"pending":true,"age":-1,"entry":players[slot].final_pose.duplicate(true),"air_age":0}
    knockdown_log.append([tick,slot,source])

func advance_positions()->void:
    super.advance_positions()
    if not knockdown_enabled:return
    for i in 2:
        var d:Dictionary=down_state[i]
        var s:Dictionary=actors[i]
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
    if d.pending:return "SLAM_AIR"
    if d.age<0:return "NORMAL"
    if d.age<FALL_TICKS:return "FALL"
    if d.age<DOWN_TICKS:return "DOWN"
    return "RECOVERY"

func presentation_pose(slot:int)->Dictionary:
    var base:Dictionary=players[slot].final_pose
    var d:Dictionary=down_state[slot]
    if not knockdown_enabled or d.is_empty():return base.duplicate(true)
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
    return bool(down_state[slot].pending) or int(down_state[slot].age)>=0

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

func accepts_knockdown_snapshot(bytes:PackedByteArray)->bool:
    var s:Variant=bytes_to_var(bytes)
    return s is Array and s.size()==5 and s[0]==12 and s[1]==knockdown_enabled and s[2] is PackedByteArray and super.accepts_snapshot(s[2])

func save()->PackedByteArray:
    return var_to_bytes([12,knockdown_enabled,super.save(),down_state,knockdown_log])

func restore(bytes:PackedByteArray)->void:
    if not accepts_knockdown_snapshot(bytes):
        push_error("Incompatible knockdown snapshot")
        return
    var s:Array=bytes_to_var(bytes)
    super.restore(s[2])
    down_state=s[3]
    knockdown_log=s[4]
