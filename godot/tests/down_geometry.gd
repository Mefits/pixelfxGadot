extends SceneTree
const W=preload("res://lab/unified_motion/workshop_world.gd")
const Body=preload("res://lab/body_ankle_069.gd")
const Toe=preload("res://lab/support_adaptation_077.gd")
class ObservedWorld extends W:
    var collected:Array=[]
    func collect_contacts(pending:Array,old_centers:Array,old_tips:Array,blocking:Array,actions:Array)->void:
        var start:int=pending.size()
        super.collect_contacts(pending,old_centers,old_tips,blocking,actions)
        for i in range(start,pending.size()):
            var e:Dictionary=pending[i]
            collected.append({"phase":presentation_phase(e.target),"center":center(e.target),"old_center":old_centers[e.target],"event":e.duplicate(true)})
var failures:Array=[]
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    if not ok and not failures.has(msg):failures.append(msg)
func trace(edge:int,gap:float,slot:int,age:int,seed_tick:int,expect:String,damage:int):
    var w=ObservedWorld.new(gap,false)
    var target:int=1-slot
    var rig=Body.make_rig()
    var phases:Array=[]
    for t in 75:
        # Controlled pose-state fixture only; the real World generates every contact.
        if t==seed_tick:
            w.down_state[target]={"pending":false,"age":age,"entry":w.players[target].final_pose.duplicate(true)}
            w.actors[target].stun=60
        var pair:Array=[{},{}]
        if t==0:pair[slot]={"edge":edge}
        w.step(pair[0],pair[1])
        if w.uses_down_geometry(target):
            var p:Dictionary=w.presentation_pose(target)
            rig.evaluate(p)
            for id in rig.points:
                var local:Vector2=rig.point(id)
                var expected:=Vector2(w.root_x(target)+local.x*w.facing(target),local.y+float(w.actors[target].y))
                check(w.point(target,id).distance_to(expected)<.0001,"render FK equals contact point")
            for id in ["foot_near","foot_far"]:
                var v:Vector2=Toe.toe_vector(p,id.trim_prefix("foot_"))
                check(w.tip(target,id).distance_to(w.point(target,id)+Vector2(v.x*w.facing(target),v.y))<.0001,"toe geometry")
        for e in w.events:
            phases.append(w.presentation_phase(target))
            if edge!=512 and not w.samples.is_empty():
                var sample:Dictionary=w.samples[-1]
                check(Vector2(sample.origin).distance_to(w.center(target))<.0001,"collector center matches pose")
                check(absf(float(sample.distance)-float(e.distance))<.0001,"collector distance")
    check(w.contacts.size()==1,"one actual contact")
    if w.contacts.size()==1:
        check(w.contacts[0].result==expect,"expected result "+str(edge)+" "+str(slot)+" "+str(age))
    check(w.actors[target].hp==100-damage,"exact damage "+str(edge)+" "+str(slot))
    if edge==512:
        check(w.collected.size()==1,"one Aura collector contact")
        if w.collected.size()==1:
            var c:Dictionary=w.collected[0]
            var e:Dictionary=c.event
            if e.result=="hit":
                var center:Vector2=Vector2(c.old_center).lerp(c.center,float(e.fraction))
                check(absf(Vector2(e.fist_center).distance_to(center)-float(e.distance))<.0001,"Aura swept center exact")
                check(c.phase=="RECOVERY","Aura recovery contact before resolve")
    print("DOWN_TRACE ",JSON.stringify({"edge":edge,"slot":slot,"age":age,"phases":phases,"hp":w.actors[target].hp,"contacts":w.contacts,"collected":w.collected}))
    return phases
func run():
    for slot in 2:
        check(trace(1,26.,slot,10,18,"miss",0)==["DOWN"],"high jab misses prone")
        check(trace(2048,20.,slot,10,8,"miss",0)==["DOWN"],"high L misses prone")
        check(trace(1024,20.,slot,10,8,"miss",0)==["DOWN"],"K cannot reach prone")
        check(trace(1024,20.,slot,10,0,"hit",18)==["RECOVERY"],"K recovery hit")
        check(trace(64,20.,slot,10,8,"miss",0)==["DOWN"],"blade misses prone")
        check(trace(64,20.,slot,10,0,"hit",16)==["RECOVERY"],"blade recovery hit")
        trace(512,44.,slot,10,0,"hit",24)
        trace(512,44.,slot,10,5,"miss",0)
    print("DOWN_GEOMETRY ",JSON.stringify(failures))
    quit(0 if failures.is_empty() else 1)
