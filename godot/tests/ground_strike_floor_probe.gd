extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const Body=preload("res://lab/body_ankle_069.gd")
const Leg=preload("res://lab/leg_constraints_082.gd")
const Toe=preload("res://lab/support_adaptation_077.gd")
# Set static fixture before construction: base _init compiles the document.
# No contact, collision, motion or damage override.
class CandidateWorld extends W:
    static var candidate:Dictionary={}
    func low_document()->Dictionary:
        var d:Dictionary=super.low_document()
        if candidate.is_empty():return d
        for index in [1,2,3]:
            var k:Dictionary=d.keys[index]
            var y:float=float(candidate.y)*(1. if index<3 else 2./3.)
            k.root=[y*.25,y]
            k.angles.hips=float(candidate.hips)
            k.angles.chest=float(candidate.chest)
            k.angles.head=-minf(65.,float(candidate.hips)+float(candidate.chest)-15.)
            var p:Dictionary={"angles":k.angles,"root":k.root}
            for side in Leg.SIDES:
                k.angles["thigh_"+side]=float(candidate.get("thigh",-65.))
                Leg.put(p,side,float(candidate.get("bend",105.)),float(candidate.get("ankle",0.)))
        return d
    var observed:Array=[]
    func outcome(e:Dictionary,stun:int)->void:
        if e.attack==LowAction:
            observed.append({"event":e.duplicate(true),"phase":presentation_phase(e.target),"age":down_state[e.target].age})
        super.outcome(e,stun)
func _initialize():call_deferred("run")
func route(t:int)->Dictionary:
    var actions:Dictionary={8:"launch",22:"chase",26:"air_cross",35:"air_pulse",44:"slam",61:W.LowAction}
    if t in [59,60]:return {"forward":true,"sprint":true}
    return {"action":actions[t]} if actions.has(t) else {}
func measure(c:Dictionary,slot:int=0)->Dictionary:
    CandidateWorld.candidate=c
    var w=CandidateWorld.new(26.,true,2,true,1,{},true)
    var rig=Body.make_rig()
    var peak_bottom:float=-INF
    var peak_toe:float=-INF
    var peak_body:float=-INF
    var peak_knee:float=-INF
    var peak_hand:float=-INF
    var peak_tick:int=-1
    var marker:Dictionary={}
    var invalid:int=0
    var min_gap:float=INF
    var active:int=0
    var idle_bottom:float=w.pose_adapter.bottom(w.players[slot].final_pose)
    for t in 125:
        var a:Dictionary=route(t)
        w.step(a if slot==0 else {},a if slot==1 else {})
        min_gap=minf(min_gap,w.root_x(1)-w.root_x(0))
        if t<62 or t>93:continue
        var p:Dictionary=w.players[slot].final_pose
        rig.evaluate(p)
        var y:float=float(w.actors[slot].y)
        var bottom:float=w.pose_adapter.bottom(p)+y
        var body_bottom:float=maxf(rig.point("hips").y+4.,maxf(rig.point("chest").y+4.,rig.point("head").y+4.))+y
        var toe_bottom:float=-INF
        var knee_bottom:float=-INF
        var hand_bottom:float=-INF
        for side in Leg.SIDES:
            toe_bottom=maxf(toe_bottom,(Vector2(rig.point("foot_"+side))+Toe.toe_vector(p,side)).y+y)
            knee_bottom=maxf(knee_bottom,rig.point("knee_"+side).y+2.+y)
            hand_bottom=maxf(hand_bottom,rig.point("hand_"+side).y+2.5+y)
            if not Leg.valid(p,side):invalid+=1
        if bottom>peak_bottom:peak_bottom=bottom;peak_tick=t
        peak_toe=maxf(peak_toe,toe_bottom)
        peak_body=maxf(peak_body,body_bottom)
        peak_knee=maxf(peak_knee,knee_bottom)
        peak_hand=maxf(peak_hand,hand_bottom)
        if w.actors[slot].action==W.LowAction:active+=1
        if t==74:
            marker={"bottom":bottom,"body_bottom":body_bottom,"toe_bottom":toe_bottom,"knee_bottom":knee_bottom,"hand_bottom":hand_bottom,"hips":rig.point("hips"),"head":rig.point("head"),"hand":rig.point("hand_near"),"feet":[rig.point("foot_near"),rig.point("foot_far")],"root":p.root,"angles":p.angles.duplicate(true)}
    var hit:bool=w.observed.size()==1 and w.observed[0].event.result=="hit" and w.observed[0].phase=="DOWN" and w.observed[0].event.tick==74 and w.actors[1-slot].hp==49
    # Standing sole proxy is allowed its own baseline envelope; no other
    # body part should cross the world floor (y=0).
    var safe:bool=peak_bottom<=maxf(2.,idle_bottom+.5) and peak_body<=0. and peak_knee<=0. and peak_hand<=0. and peak_toe<=.5 and invalid==0
    return {"candidate":c,"slot":slot,"hit":hit,"safe":safe,"hp":w.actors[1-slot].hp,"observed":w.observed,"log":w.knockdown_log,"idle_bottom":idle_bottom,"max_bottom":peak_bottom,"max_body":peak_body,"max_knee":peak_knee,"max_hand":peak_hand,"max_toe":peak_toe,"worst_tick":peak_tick,"marker_pose":marker,"invalid_legs":invalid,"min_gap":min_gap,"active_ticks":active}
func run():
    var base:Dictionary=measure({})
    print("FLOOR_BASE ",JSON.stringify(base))
    if not "--scan" in OS.get_cmdline_user_args():
        var mirror:Dictionary=measure({},1)
        print("FLOOR_MIRROR ",JSON.stringify(mirror))
        var passed:bool=base.hit and base.safe and mirror.hit and mirror.safe
        print("GROUND_STRIKE_FLOOR ",JSON.stringify({"pass":passed,"left":base,"right":mirror}))
        quit(0 if passed else 1)
        return
    var hits:Array=[]
    var safe_hits:Array=[]
    var cases:int=0
    for y in [5.,6.,7.,8.]:
        for hips in [75.,80.,85.,90.]:
            for chest in [35.,45.,55.,65.]:
                var r:Dictionary=measure({"y":y,"hips":hips,"chest":chest})
                cases+=1
                if r.hit:hits.append(r)
                if r.hit and r.safe:safe_hits.append(r)
                print("FLOOR_CANDIDATE ",JSON.stringify(r))
    # Asset.build's ordinary support solver owns knee/ankle final angles;
    # explicitly measure if raw authored leg variation has any influence.
    for bend in [85.,105.,125.]:
        for ankle in [-20.,0.,20.]:
            for thigh in [-85.,-65.,-45.]:
                var r:Dictionary=measure({"y":8.,"hips":75.,"chest":45.,"bend":bend,"ankle":ankle,"thigh":thigh})
                cases+=1
                if r.hit:hits.append(r)
                if r.hit and r.safe:safe_hits.append(r)
                print("FLOOR_CANDIDATE ",JSON.stringify(r))
    hits.sort_custom(func(a,b):return a.max_bottom<b.max_bottom)
    safe_hits.sort_custom(func(a,b):return a.max_bottom<b.max_bottom)
    var mirrored:Array=[]
    for i in mini(3,safe_hits.size()):
        mirrored.append(measure(safe_hits[i].candidate,1))
    print("FLOOR_SUMMARY ",JSON.stringify({"cases":cases,"hit_count":hits.size(),"safe_hit_count":safe_hits.size(),"best_hits":hits.slice(0,5),"mirrored":mirrored}))
    quit(0 if base.hit else 1)
