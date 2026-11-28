extends SceneTree
const W=preload("res://lab/unified_motion/workshop_world.gd")
const Leg=preload("res://lab/leg_constraints_082.gd")
class ObservedWorld extends W:
    var observed:Array=[]
    var struck_pose:Dictionary={}
    var struck_points:Dictionary={}
    func outcome(e:Dictionary,stun:int)->void:
        if e.attack==W.LowAction and e.result=="hit":
            struck_pose=presentation_pose(e.target)
            struck_points={}
            for id in players[e.target].rig.points:struck_points[id]=point(e.target,id)
        observed.append({"event":e.duplicate(true),"phase":presentation_phase(e.target),"center":center(e.target),"tip":tip(e.attacker,e.anchor),"gap":root_x(1)-root_x(0),"age":down_state[e.target].age})
        super.outcome(e,stun)
var failures:Array=[]
func _initialize():call_deferred("run")
func check(ok:bool,label:String):
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)
func route(t:int)->Dictionary:
    var actions:Dictionary={8:"launch",22:"chase",26:"air_cross",35:"air_pulse",44:"slam"}
    return {"action":actions[t]} if actions.has(t) else {}
func trace(slot:int,delay:int,enabled:bool,validate:bool)->Dictionary:
    var w=ObservedWorld.new(26.,true,2,true,1,{},enabled)
    var states:Array=[]
    var pairs:Array=[]
    var evs:Array=[]
    var target:int=1-slot
    var hit_tick:int=-1
    var relaunch_peak:float=0.
    var recovered:bool=false
    var before_move:float=0.
    var min_gap:float=INF
    var low_starts:int=0
    var relaunch_frozen:int=0
    var hit_pose_error:float=0.
    var previous:Dictionary={}
    var max_relaunch_step:float=0.
    for t in 155:
        var a:Dictionary=route(t)
        if t>=59 and t<59+delay:a={"forward":true,"sprint":true}
        if t==59+delay:a={"action":W.LowAction}
        var b:Dictionary={"back":true} if t>=125 else {}
        if t==125:before_move=w.root_x(target)
        var pair:Array=[a,b] if slot==0 else [b,a]
        var frozen:bool=w.freeze>0
        previous={}
        for id in w.players[target].rig.points:previous[id]=w.point(target,id)-Vector2(w.root_x(target),w.actors[target].y)
        if validate:
            states.append(w.save())
            pairs.append(pair)
        w.step(pair[0],pair[1])
        if validate:evs.append(w.events.duplicate(true))
        min_gap=minf(min_gap,w.root_x(1)-w.root_x(0))
        for e in w.events:
            if e.attack==W.LowAction and e.result=="hit":
                hit_tick=t
                if validate:
                    check(w.presentation_phase(target)=="RELAUNCH_AIR" and w.presentation_pose(target)==w.struck_pose,"same actual hit silhouette")
                    for id in w.struck_points:hit_pose_error=maxf(hit_pose_error,w.point(target,id).distance_to(w.struck_points[id]))
                    check(hit_pose_error<.0001,"no pose or hurtbox teleport on low hit")
        if hit_tick>=0 and t>hit_tick and t<=hit_tick+W.RELAUNCH_BLEND_TICKS+3:
            var delta:float=0.
            for id in previous:
                var now:Vector2=w.point(target,id)-Vector2(w.root_x(target),w.actors[target].y)
                delta=maxf(delta,now.distance_to(previous[id]))
            max_relaunch_step=maxf(max_relaunch_step,delta)
            if frozen:
                relaunch_frozen+=1
                if validate:check(delta<.0001 and w.presentation_pose(target)==w.struck_pose,"relaunch pose frozen exactly")
        if hit_tick>=0:
            relaunch_peak=maxf(relaunch_peak,-float(w.actors[target].y))
            if t>hit_tick and not w.airborne(target) and w.actors[target].stun==0 and w.presentation_phase(target)=="NORMAL":recovered=true
        if w.actors[slot].action==W.LowAction:
            low_starts+=1
            if validate:
                for limb in Leg.SIDES:check(Leg.valid(w.players[slot].final_pose,limb),"low strike joint limits")
    var result:Dictionary={"slot":slot,"delay":delay,"enabled":enabled,"contacts":w.observed,"log":w.knockdown_log,"hp":w.actors[target].hp,"hit_tick":hit_tick,"peak":relaunch_peak,"recovered":recovered,"movement":absf(w.root_x(target)-before_move),"min_gap":min_gap,"low_active_ticks":low_starts,"landings":w.landings,"hit_pose_error":hit_pose_error,"relaunch_frozen":relaunch_frozen,"max_relaunch_step":max_relaunch_step}
    if validate:
        check(min_gap>=w.PUSH_GAP-.0001,"valid pushbox")
        var low:Array=w.observed.filter(func(c):return c.event.attack==W.LowAction)
        if enabled:
            check(low.size()==1,"single low contact")
            if low.size()==1:
                check(low[0].event.result=="hit" and low[0].phase=="DOWN","actual prone re-hit")
                check(low[0].event.distance<=w.RADIUS and Vector2(low[0].event.point).distance_to(low[0].tip)<.0001,"real FK marker unchanged radius")
            check(w.actors[target].hp==49,"exact original43 plus low8 damage")
            check(relaunch_peak>0. and recovered,"actual relaunch and recovery")
            check(relaunch_frozen==3 and max_relaunch_step<12.,"bounded relaunch silhouette")
            check(result.movement>1.,"recovered movement")
            check(w.knockdown_log.map(func(e):return e[2])==["slam","land","ground_relaunch"],"actual fall/relaunch lifecycle")
        else:
            check(low.is_empty() and low_starts==0,"disabled named action rejected")
        var final:PackedByteArray=w.save()
        for at in [0,50,58,59+delay,maxi(0,hit_tick),maxi(0,hit_tick+1),100]:
            var fresh=ObservedWorld.new(26.,true,2,true,1,{},enabled)
            fresh.restore(states[at])
            for t in range(at,155):
                fresh.step(pairs[t][0],pairs[t][1])
                check(fresh.events==evs[t],"fresh replay events")
                check(fresh.save()==(states[t+1] if t<154 else final),"fresh replay bytes")
    return result
func run():
    var results:Array=[]
    var found:int=-1
    for delay in [0,2,4,6,8]:
        var r:Dictionary=trace(0,delay,true,false)
        print("LOW_PROBE ",JSON.stringify(r))
        if r.contacts.any(func(c):return c.event.attack==W.LowAction and c.event.result=="hit" and c.phase=="DOWN"):
            found=delay
            break
    check(found>=0,"real low strike reaches actual DOWN")
    if found>=0:
        for slot in 2:results.append(trace(slot,found,true,true))
    results.append(trace(0,0,false,true))
    print("KNOCKDOWN_REHIT ",JSON.stringify({"results":results,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
