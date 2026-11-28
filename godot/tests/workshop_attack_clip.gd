extends SceneTree
const Clip=preload("res://lab/unified_motion/workshop_attack_clip.gd")
const Walk=preload("res://lab/walk_control.gd")
const Jump=preload("res://lab/jump_control.gd")
const Snap=preload("res://lab/unified_motion/workshop_snapshot.gd")
const Kick=preload("res://lab/sparse_kick.gd")
const Round=preload("res://lab/roundhouse_kick.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)
func exercise(roundhouse:bool,settings:Dictionary,moving:bool)->Dictionary:
    var w=Walk.new()
    w.travel_limit=300.
    for t in 20:w.step(1 if moving else 0,moving)
    var j=Jump.new()
    var before:Dictionary=Snap.save(w,j)
    var clip=Clip.new()
    check(clip.bake(w,settings,roundhouse),"bake")
    check(Snap.save(w,j)==before,"source unchanged")
    var origin:float=w.x
    var a=Round.new() if roundhouse else Kick.new()
    a.configure(settings)
    a.start(w,INF)
    var markers:int=0
    for age in clip.frames.size():
        if age>0:a.step(w,INF)
        var s:Dictionary=clip.sample(age)
        check(s.pose==w.pose and s.paths==w.paths and s.support_load==w.support_load,"exact pose and support")
        check(s.root_delta==w.x-origin and s.tip==a.strike_tip(w)-Vector2.RIGHT*w.x,"exact root and strike tip")
        markers+=clip.events(age).size()
    check(not a.active and markers==1 and clip.marker==a.hit_tick,"single contact marker")
    check(clip.final_state==Snap.save(w,j),"final state exact")
    var p:Dictionary=clip.sample(clip.marker)
    return {"marker":clip.marker,"frames":clip.frames.size(),"reach":p.tip.x+p.root_delta,"anchor":clip.anchor}
func run()->void:
    var result:Array=[]
    for roundhouse in [false,true]:
        for moving in [false,true]:
            var baseline:Dictionary=exercise(roundhouse,{},moving)
            var edited:Dictionary=exercise(roundhouse,{"prep_ticks":16,"strike_ticks":6,"reach_scale":.8},moving)
            check(edited.marker!=baseline.marker,"F4 marker changed")
            check(absf(edited.reach-baseline.reach)>.01,"F4 reach changed")
            result.append([roundhouse,moving,baseline,edited])
    print("WORKSHOP_ATTACK_CLIP ",JSON.stringify({"cases":result,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
