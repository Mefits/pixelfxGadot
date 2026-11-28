extends SceneTree
const W=preload("res://lab/unified_motion/workshop_world.gd")
const Body=preload("res://lab/body_ankle_069.gd")
# Observe the inherited marker classification without changing it.
class ObservedWorld extends W:
    var observed:Array=[]
    func marker_event(e:Dictionary,a:Vector2,b:Vector2,blocking:bool,kind:String)->Dictionary:
        var r:Dictionary=super.marker_event(e,a,b,blocking,kind)
        observed.append({"event":r.duplicate(true),"phase":presentation_phase(r.target),"a":a,"b":b,"center":center(r.target),"tip":tip(r.attacker,r.anchor),"blocking":blocking})
        return r
var failures:Array=[]
func _initialize():call_deferred("run")
func check(ok:bool,label:String):
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)
func route(t:int)->Dictionary:
    var actions:Dictionary={8:"launch",22:"chase",26:"air_cross",35:"air_pulse",44:"slam"}
    return {"action":actions[t]} if actions.has(t) else {}
func pair_for(t:int,slot:int,s:Dictionary)->Array:
    var a:Dictionary={}
    var b:Dictionary={}
    match s.kind:
        "high":
            a=route(t)
            if t in range(59,62):a={"forward":true,"sprint":true}
            if t==62:a.edge=2048
        "low_fall":
            a=route(t)
            if t in range(59,61):a={"forward":true,"sprint":true}
            if t==61:a.action=W.LowAction
            if t in range(68,76):b.guard=true
        _:
            if t==0:a.action=W.LowAction
            if s.kind=="block":b.guard=true
            if s.kind=="trade" and t==0:b.action=W.LowAction
    return [a,b] if slot==0 else [b,a]
func run_trace(s:Dictionary,slot:int,validate:bool)->Dictionary:
    var w=ObservedWorld.new(float(s.gap),true,2,true,1,{},true)
    var states:Array=[]
    var events:Array=[]
    var seen:Array=[]
    var hp_steps:Array=[]
    var target:int=1-slot
    var min_gap:float=INF
    var rig=Body.make_rig()
    var low_markers:Array=[]
    var last_hp:Array=[100,100]
    var max_fall_age:int=-1
    for t in 130:
        var pair:Array=pair_for(t,slot,s)
        if validate:states.append(w.save())
        w.step(pair[0],pair[1])
        min_gap=minf(min_gap,w.root_x(1)-w.root_x(0))
        var hp:Array=[w.actors[0].hp,w.actors[1].hp]
        if hp!=last_hp:hp_steps.append([t,hp]);last_hp=hp
        if validate:events.append(w.events.duplicate(true))
        for e in w.events:
            seen.append(e.duplicate(true))
            if e.attack==W.LowAction:low_markers.append(e.duplicate(true))
        if w.presentation_phase(target)=="DOWN":max_fall_age=maxi(max_fall_age,int(w.down_state[target].age))
        if validate and w.uses_down_geometry(target):
            var before:PackedByteArray=w.save()
            var p:Dictionary=w.presentation_pose(target)
            rig.evaluate(p)
            var c:Vector2=rig.point("chest").lerp(rig.point("hips"),.3)
            c=Vector2(w.root_x(target)+c.x*w.facing(target),c.y+float(w.actors[target].y))
            check(c.distance_to(w.center(target))<.0001,"actual falling FK center")
            check(before==w.save(),"geometry read-only")
    var result:Dictionary={"scenario":s,"slot":slot,"contacts":w.contacts,"observed":w.observed,"hp":[w.actors[0].hp,w.actors[1].hp],"hp_steps":hp_steps,"log":w.knockdown_log,"min_gap":min_gap,"max_down_age":max_fall_age,"low_markers":low_markers,"starts":w.starts}
    if validate:
        check(min_gap>=w.PUSH_GAP-.0001,"pushbox")
        var ids:Dictionary={}
        for e in seen:
            check(not ids.has(e.id),"unique marker event IDs")
            ids[e.id]=true
        for c in w.observed:
            var e:Dictionary=c.event
            if e.attack!=W.LowAction:continue
            check(Vector2(e.point).distance_to(c.tip)<.0001,"low marker uses actual FK")
            var d:float=W.near_segment(c.a,c.b)
            check(absf(d-float(e.distance))<.0001,"original swept distance")
            if e.result in ["hit","block"]:check(d<=w.RADIUS,"unchanged radius")
            if e.result=="miss":check(d>w.RADIUS,"real geometric miss")
        var final:PackedByteArray=w.save()
        for at in [0,12,13,62,74,75,100]:
            var fresh=ObservedWorld.new(float(s.gap),true,2,true,1,{},true)
            fresh.restore(states[at])
            for t in range(at,130):
                var pair:Array=pair_for(t,slot,s)
                fresh.step(pair[0],pair[1])
                check(fresh.events==events[t],"replay events "+s.kind)
                check(fresh.save()==(states[t+1] if t<129 else final),"replay state "+s.kind)
        check(w.players[0].health==100 and w.players[1].health==100,"single authoritative HP")
    return result

func qualifying(s:Dictionary,expected:String)->bool:
    var r:Dictionary=run_trace(s,0,false)
    print("LOW_EDGE_PROBE ",JSON.stringify(r))
    check(r.low_markers.size()==(2 if s.kind=="trade" else 1),"probe emitted real markers "+s.kind)
    if s.kind=="trade":
        return r.low_markers.size()==2 and r.low_markers.all(func(e):return e.result=="hit") and r.low_markers[0].tick==r.low_markers[1].tick
    return r.low_markers.size()==1 and r.low_markers[0].result==expected

func run():
    var results:Array=[]
    # A grounded low attack can miss a standing torso by construction. Block
    # and trade are only called qualified if the original geometry connects.
    for kind in ["block","trade"]:
        var selected:Dictionary={}
        for gap in [14.,18.,22.,26.,30.,34.]:
            var s:Dictionary={"kind":kind,"gap":gap}
            if qualifying(s,"block"):selected=s;break
        if selected.is_empty():
            print("UNQUALIFIED ",kind," no geometric contact in legal tested gaps")
            continue
        for slot in 2:
            var r:Dictionary=run_trace(selected,slot,true)
            if kind=="block":
                check(r.low_markers.size()==1 and r.low_markers[0].result=="block" and r.hp==[100,100] and r.hp_steps.is_empty(),"actual block no damage")
            else:
                check(r.low_markers.size()==2 and r.low_markers.all(func(e):return e.result=="hit") and r.hp==[92,92] and r.hp_steps.size()==1,"simultaneous actual low trade")
                if r.low_markers.size()==2:check(r.low_markers[0].tick==r.low_markers[1].tick and r.low_markers[0].attacker!=r.low_markers[1].attacker,"both trade markers same tick")
            results.append(r)
    for slot in 2:
        var miss:Dictionary=run_trace({"kind":"miss","gap":100.},slot,true)
        check(miss.low_markers.size()==1 and miss.low_markers[0].result=="miss" and miss.hp==[100,100] and miss.hp_steps.is_empty() and miss.log.is_empty(),"distant low miss no damage")
        results.append(miss)
        var high:Dictionary=run_trace({"kind":"high","gap":26.},slot,true)
        var h:Array=high.observed.filter(func(c):return str(c.event.attack).begins_with("workshop_l_"))
        check(h.size()==1 and h[0].phase=="DOWN" and h[0].event.result=="miss","actual high miss after full slam fall")
        check(high.hp[1-slot]==57 and high.log.map(func(e):return e[2])==["slam","land","ready"],"high miss does not damage or relaunch")
        results.append(high)
        var low:Dictionary=run_trace({"kind":"low_fall","gap":26.},slot,true)
        check(low.low_markers.size()==1 and low.low_markers[0].result=="hit","prone guard cannot block actual low re-hit")
        check(low.hp[1-slot]==49 and low.hp_steps.size()==5,"no duplicate low damage")
        check(low.log.map(func(e):return e[2])==["slam","land","ground_relaunch"],"one actual relaunch")
        results.append(low)
    print("GROUND_STRIKE_EDGES ",JSON.stringify({"results":results,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
