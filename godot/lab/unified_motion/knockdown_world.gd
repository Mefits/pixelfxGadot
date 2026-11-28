extends "res://lab/unified_motion/authored_world.gd"
const KnockdownPose=preload("res://lab/unified_motion/knockdown_pose.gd")
const FALL_TICKS:int=10
const DOWN_TICKS:int=18
const RECOVERY_TICKS:int=12
const TOTAL_TICKS:int=DOWN_TICKS+RECOVERY_TICKS
var knockdown_enabled:bool=false
var down_state:Array=[{},{}]
var knockdown_log:Array=[]
var pose_adapter=KnockdownPose.new()

func _init(gap:float=30.,stop_enabled:bool=true,profile:int=2,enabled:bool=true,document:Dictionary={},knockdown:bool=false):
    super(gap,stop_enabled,profile,enabled,document)
    knockdown_enabled=knockdown
    for i in 2:down_state[i]={"pending":false,"age":-1,"entry":{}}

func after_resolve(ev:Dictionary)->void:
    super.after_resolve(ev)
    if not knockdown_enabled or ev.result!="hit":return
    var i:int=ev.target
    if ev.attack=="slam":
        down_state[i]={"pending":true,"age":-1,"entry":{}}
        knockdown_log.append([tick,i,"slam"])
    elif airborne(i):
        down_state[i]={"pending":false,"age":-1,"entry":{}}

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
            d.pending=false
            d.age=0
            d.entry=players[i].final_pose.duplicate(true)
            s.stun=maxi(int(s.stun),TOTAL_TICKS)
            s.buffer=""
            knockdown_log.append([tick,i,"land"])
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
    if not knockdown_enabled or d.age<0:return base.duplicate(true)
    var terminal:Dictionary=pose_adapter.terminal(d.entry)
    if d.age<DOWN_TICKS:
        return pose_adapter.blend(d.entry,terminal,smoothstep(0.,float(FALL_TICKS),float(d.age)))
    return pose_adapter.blend(terminal,base,smoothstep(float(DOWN_TICKS),float(TOTAL_TICKS),float(d.age)))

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
