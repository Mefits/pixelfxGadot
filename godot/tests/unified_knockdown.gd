extends SceneTree
const W=preload("res://lab/unified_motion/knockdown_world.gd")
const Parent=preload("res://lab/unified_motion/authored_world.gd")
const Leg=preload("res://lab/leg_constraints_082.gd")
var failures:Array=[]
var metrics:Dictionary={}
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)

func route(t:int)->Dictionary:
    match t:
        8:return {"action":"launch"}
        22:return {"action":"chase"}
        26:return {"action":"air_cross"}
        35:return {"action":"air_pulse"}
        44:return {"action":"slam"}
    return {}

func trace(gap:float=26.,mirror:bool=false,guarded:bool=false,enabled:bool=true,escape:bool=false)->Dictionary:
    var w=W.new(gap,true,2,true,{},enabled)
    var parent=Parent.new(gap)
    var side:int=1 if mirror else 0
    var target:int=1-side
    var states:Array=[]
    var pairs:Array=[]
    var events:Array=[]
    var poses:Array=[]
    var phases:Array=[]
    var phase_counts:Dictionary={}
    var min_floor:float=INF
    var max_floor:float=-INF
    var down_angle:float=0.
    for t in 140:
        var pair:Array=[{},{}]
        pair[side]=route(t)
        pair[target]={"guard":guarded}
        if escape and w.presentation_phase(target)=="SLAM_AIR":pair[target]={"escape":true}
        states.append(w.save())
        pairs.append(pair.duplicate(true))
        var phase_before:String=w.presentation_phase(target)
        var was_frozen:bool=w.freeze>0
        w.step(pair[0],pair[1])
        var phase:String=w.presentation_phase(target)
        var before:PackedByteArray=w.save()
        var p:Dictionary=w.presentation_pose(target)
        check(w.save()==before,"read-only presentation")
        for limb in Leg.SIDES:check(Leg.valid(p,limb),"presentation leg limits")
        if phase!=phase_before:phases.append([t,phase])
        phase_counts[phase]=int(phase_counts.get(phase,0))+1
        if phase in ["FALL","DOWN","RECOVERY"]:
            check(not w.airborne(target) and w.actors[target].stun>0,"grounded lock")
            var floor:float=w.pose_adapter.bottom(p)
            min_floor=minf(min_floor,floor)
            max_floor=maxf(max_floor,floor)
            if phase=="DOWN":down_angle=p.angles.hips
        if was_frozen:check(phase==phase_before,"phase freezes with world")
        if not enabled:
            parent.step(pair[0],pair[1])
            check(bytes_to_var(w.save())[2]==parent.save() and w.events==parent.events,"opt-out exact parent parity")
            check(p==w.players[target].final_pose,"opt-out exact pose")
        events.append(w.events.duplicate(true))
        poses.append(p)
    var final:PackedByteArray=w.save()
    for at in [44,49,52,55,60,70,80,100]:
        w.restore(states[at])
        for t in range(at,140):
            w.step(pairs[t][0],pairs[t][1])
            check(w.events==events[t],"replay events")
            check(w.presentation_pose(target)==poses[t],"replay pose")
            if t<139:check(w.save()==states[t+1],"replay state")
        check(w.save()==final,"replay final")
    check(w.presentation_phase(target)=="NORMAL" and w.actors[target].stun==0,"bounded recovery")
    return {"hp":[w.actors[0].hp,w.actors[1].hp],"contacts":w.contacts.map(func(e):return [e.tick,e.attack,e.result]),"log":w.knockdown_log,"phases":phases,"counts":phase_counts,"floor_range":[min_floor if is_finite(min_floor) else 0.,max_floor if is_finite(max_floor) else 0.],"down_angle":down_angle}

func run()->void:
    metrics.normal=trace()
    metrics.mirror=trace(26.,true)
    metrics.block=trace(26.,false,true)
    metrics.miss=trace(90.)
    metrics.disabled=trace(26.,false,false,false)
    metrics.escape=trace(26.,false,false,true,true)
    check(metrics.normal.hp==[100,57] and metrics.normal.contacts==metrics.disabled.contacts,"same actual slam damage and contacts")
    check(metrics.normal.log.size()==3 and metrics.normal.log[0][2]=="slam" and metrics.normal.log[1][2]=="land" and metrics.normal.log[2][2]=="ready","actual slam to recovery")
    check(metrics.normal.counts.get("FALL",0)==W.FALL_TICKS and metrics.normal.counts.get("DOWN",0)==W.DOWN_TICKS-W.FALL_TICKS and metrics.normal.counts.get("RECOVERY",0)==W.RECOVERY_TICKS,"bounded phase durations")
    check(metrics.normal.down_angle==-90.,"095 terminal pose")
    check(metrics.normal.floor_range[1]-metrics.normal.floor_range[0]<.01,"stable presentation floor proxy")
    check(metrics.mirror.hp==[57,100] and metrics.mirror.phases==metrics.normal.phases,"mirror")
    check(metrics.block.log.is_empty() and metrics.miss.log.is_empty() and metrics.disabled.log.is_empty(),"no false knockdown")
    check(metrics.escape.log.size()==2 and metrics.escape.log[-1][2]=="escape","air escape cancels pending fall")
    var w=W.new(26.,true,2,true,{},true)
    var off=W.new(26.)
    check(not w.accepts_knockdown_snapshot(off.save()),"snapshot option rejection")
    # Real route followed by attempted movement, jump and attack during
    # knockdown. Confirm control returns once the existing stun expires.
    for t in 89:
        var b:Dictionary={}
        if t in range(59,88):b={"forward":true,"edge":256 if t%2==1 else 1}
        w.step(route(t),b)
        if t in range(59,88):
            check(w.actors[1].action.is_empty() and not w.airborne(1) and w.jump_log.is_empty(),"down rejects control")
    w.step({}, {"edge":256})
    check(w.airborne(1) and w.jump_log.size()==1,"control restored after recovery")
    metrics.failures=failures
    print("UNIFIED_KNOCKDOWN ",JSON.stringify(metrics))
    quit(0 if failures.is_empty() else 1)
