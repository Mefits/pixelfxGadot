extends SceneTree
const W=preload("res://lab/unified_motion/workshop_world.gd")
const T=preload("res://lab/training_control.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)

func arc(settings:Dictionary,second:bool,slot:int)->Dictionary:
    var w=W.new(300.,true,2,true,1,{},false,settings)
    var t=T.new()
    t.walker.travel_limit=165.
    var origin:float=w.root_x(slot)
    var err:float=0.
    var pose_diff:int=0
    var peak:float=0.
    for age in 180:
        var dir:int=-1 if age<12 else 0
        var jump:bool=age==12 or (second and age==26)
        var c:Dictionary={"back":dir<0,"sprint":dir!=0,"edge":256 if jump else 0}
        if jump:
            if t.jump.state==0:t.jump.configure(settings)
            t.press_jump(dir)
        t.step(dir,dir!=0)
        w.step(c if slot==0 else {},c if slot==1 else {})
        err=maxf(err,absf(w.root_x(slot)-origin-w.facing(slot)*t.walker.x))
        err=maxf(err,absf(float(w.actors[slot].y)+t.jump.altitude))
        if w.players[slot].final_pose!=t.walker.pose:pose_diff+=1
        peak=maxf(peak,t.jump.altitude)
        check(w.jumps[slot].state==t.jump.state,"original phase")
        check(not w.jump_state[slot].active,"no duplicate motor")
    check(err<.00001 and pose_diff==0,"free motion parity")
    check(w.jump_log.size()==(2 if second else 1) and w.jumps[slot].state==0,"jump count and landing")
    return {"slot":slot,"second":second,"settings":settings,"max_error":err,"pose_diff":pose_diff,"peak":peak}

func pushbox()->Dictionary:
    var w=W.new(52.)
    var min_gap:float=INF
    var blocked_speed:float=0.
    var blocked_ticks:int=0
    for t in 100:
        var c:Dictionary={"forward":t<65,"sprint":t<65}
        w.step(c,c)
        var g:float=w.root_x(1)-w.root_x(0)
        min_gap=minf(min_gap,g)
        if g<=w.PUSH_GAP+.0001 and t>=40 and t<65:
            blocked_ticks+=1
            for i in 2:blocked_speed=maxf(blocked_speed,absf(w.walkers[i].ground_speed))
    check(min_gap>=w.PUSH_GAP-.0001,"pushbox never crosses")
    check(blocked_ticks>0,"pushbox engaged")
    check(blocked_speed<.001,"blocked sprint actual velocity")
    check(w.walkers[0].idle_active and w.walkers[1].idle_active,"resume dynamic idle")
    return {"min_gap":min_gap,"blocked_speed":blocked_speed,"blocked_ticks":blocked_ticks}

func guard_freeze()->Dictionary:
    var w=W.new(26.)
    for t in 10:w.step({"guard":true,"forward":true,"edge":256 if t==0 else 0},{})
    check(w.jumps[0].state==0 and w.jump_log.is_empty(),"guard rejects jump")
    var f=W.new(26.)
    for t in 30:
        f.step({"edge":1} if t==0 else {},{})
        if f.freeze>0:break
    check(f.freeze>0,"actual hitstop")
    var roots:Array=[f.root_x(0),f.root_x(1)]
    var poses:Array=[f.players[0].final_pose.duplicate(true),f.players[1].final_pose.duplicate(true)]
    var ages:Array=[f.players[0].age,f.players[1].age]
    while f.freeze>0:
        f.step({"forward":true},{"forward":true})
        for i in 2:
            check(f.root_x(i)==roots[i] and f.players[i].final_pose==poses[i] and f.players[i].age==ages[i],"frozen pose/root/age")
    return {"freeze_ticks":f.frozen_ticks,"guard_jumps":w.jump_log.size()}

func run()->void:
    var cases:Array=[]
    for s in [{"height_scale":.5,"flight_seconds":.4,"second_height_scale":.25},{},{"height_scale":1.7,"flight_seconds":1.4,"second_height_scale":.8,"second_speed_scale":1.5}]:
        for second in [false,true]:
            for slot in 2:cases.append(arc(s,second,slot))
    var collision:Dictionary=pushbox()
    var guard:Dictionary=guard_freeze()
    print("WORKSHOP_MOVEMENT_EDGES ",JSON.stringify({"arcs":cases,"collision":collision,"guard_freeze":guard,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
