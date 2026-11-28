extends "res://lab/combat_study_009/world.gd"
## Free movement uses the existing Combat world positions, contact resolver,
## hitstop and Hybrid091 rig. No independent flight simulation or pose solver.
const FREE_JUMP_EDGE:int=256
const JUMP_SPEED:float=3.2 # 192 rig units/s; bounded combat arc, not v21 height
const SECOND_SPEED:float=2.4
const AIR_SPEED:float=64./60.
const AIR_ACCEL:float=110./3600.
const SECOND_SCALE:float=1.25
var jump_edges:Array=[false,false]
var air_input:Array=[0,0]
var jump_state:Array=[{},{}]
var jump_held:Array=[false,false]
var jump_log:Array=[]

func _init(gap:float=30.,stop_enabled:bool=true,profile:int=2,enabled:bool=true):
    super(gap,stop_enabled,profile,enabled)
    for i in 2:
        jump_state[i]={"active":false,"second":false,"vx":0.,"limit":AIR_SPEED,"queued":false,"ground_vx":0.}

func step(left:Dictionary,right:Dictionary)->void:
    var commands:Array=[left.duplicate(true),right.duplicate(true)]
    var live:bool=freeze==0 and actors[0].hp>0 and actors[1].hp>0
    var old_travel:Array=[players[0].gait.travel,players[1].gait.travel]
    for i in 2:
        var c:Dictionary=commands[i]
        var edge:int=int(c.get("edge",0))
        var pressed:bool=bool(c.get("jump",false)) or (edge&FREE_JUMP_EDGE)!=0
        # A jump edge wins over simultaneous attack edges. Held named input
        # does not auto-repeat; an explicit raw edge represents a fresh press.
        jump_edges[i]=(pressed and not jump_held[i]) or (edge==FREE_JUMP_EDGE)
        jump_held[i]=bool(c.get("jump",false))
        if pressed:
            c.erase("action")
            c.edge=0
        var f:bool=bool(c.get("forward",false))
        var b:bool=bool(c.get("back",false))
        air_input[i]=(int(f)-int(b))*int(facing(i))
        var s:Dictionary=actors[i]
        var j:Dictionary=jump_state[i]
        if jump_edges[i] and not s.guard and not bool(c.get("guard",false)) and s.stun==0 and s.remaining==0 and not s.interrupt and (not airborne(i) or j.active and not j.second):
            j.queued=true
        if not live:continue
        if j.queued:
            j.queued=false
            if s.stun>0 or s.remaining>0 or s.interrupt or bool(c.get("guard",false)):continue
            if not airborne(i):
                j.active=true
                j.second=false
                var inherited:float=j.ground_vx
                j.limit=maxf(AIR_SPEED,absf(inherited))
                j.vx=inherited if absf(inherited)>.01 else AIR_SPEED*air_input[i]
                if absf(inherited)>.01 and signf(inherited)==float(air_input[i]):j.vx=float(air_input[i])*j.limit
                s.vy=-JUMP_SPEED
                s.buffer=""
                jump_log.append([tick,i,"first",root_x(i),j.vx])
            elif j.active and not j.second:
                j.second=true
                j.limit*=SECOND_SCALE
                if air_input[i]!=0:j.vx=j.limit*air_input[i]
                s.vy=-SECOND_SPEED
                jump_log.append([tick,i,"second",root_x(i),j.vx])
    super.step(commands[0],commands[1])
    if live:
        for i in 2:
            var j:Dictionary=jump_state[i]
            var s:Dictionary=actors[i]
            # Only neutral controllable ground motion is inherited, never
            # hit push, attack drive or the other actor's pushbox correction.
            j.ground_vx=facing(i)*(float(players[i].gait.travel)-float(old_travel[i])-float(retreat_steps[i])) if not airborne(i) and s.stun==0 and s.remaining==0 and not s.interrupt and float(s.push_v)==0. else 0.

func advance_positions()->void:
    super.advance_positions()
    for i in 2:
        var j:Dictionary=jump_state[i]
        if not j.active:continue
        if not airborne(i):
            j.active=false
            j.second=false
            j.vx=0.
            continue
        if air_input[i]!=0:j.vx=move_toward(float(j.vx),float(j.limit)*air_input[i],AIR_ACCEL)
        # Fixed-facing combat still owns its pushbox. Limit self-propelled
        # outward travel to the same retreat cap; no crossing or teleport.
        var delta:float=j.vx
        if delta*facing(i)<0.:
            delta=-facing(i)*minf(absf(delta),retreat_budget)
        actors[i].x=float(actors[i].x)+delta

func interrupted(slot:int)->void:
    super.interrupted(slot)
    var j:Dictionary=jump_state[slot]
    j.active=false
    j.second=false
    j.vx=0.
    j.queued=false
    j.ground_vx=0.

func save()->PackedByteArray:
    return var_to_bytes([10,super.save(),jump_state,jump_held,jump_log])

func restore(bytes:PackedByteArray)->void:
    var s:Array=bytes_to_var(bytes)
    assert(s[0]==10)
    super.restore(s[1])
    jump_state=s[2]
    jump_held=s[3]
    jump_log=s[4]
