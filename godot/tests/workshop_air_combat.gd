extends SceneTree
const W=preload("res://lab/unified_motion/workshop_world.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)
func run()->void:
    var results:Array=[]
    for slot in 2:
        var w=W.new(26.)
        var reference=W.new(26.)
        var states:Array=[]
        var commands:Array=[]
        var events:Array=[]
        for t in 100:
            var a:Dictionary={"edge":256} if t==0 else ({"edge":1} if t==14 else {})
            var b:Dictionary={"edge":256} if t==0 else {}
            var pair:Array=[a,b] if slot==0 else [b,a]
            states.append(w.save())
            commands.append(pair)
            w.step(pair[0],pair[1])
            events.append(w.events.duplicate(true))
            # Compare attacker arc with identical no-attack control while
            # hit-stop hasn't started; both use actual T flight controller.
            reference.step(b,b)
            if w.contacts.is_empty():
                check(w.jumps[slot].altitude==reference.jumps[slot].altitude,"same original arc before contact")
                check(not w.jump_state[slot].active,"no old flight solver")
        check(w.contacts.size()==1 and w.contacts[0].attack=="air_cross" and w.contacts[0].result=="hit","real free-jump air hit")
        check(w.actors[1-slot].hp==92 and w.jumps[slot].state==0,"damage and land")
        var final:PackedByteArray=w.save()
        for at in [0,5,14,18,21,40,70]:
            var fresh=W.new(26.)
            fresh.restore(states[at])
            for t in range(at,100):
                fresh.step(commands[t][0],commands[t][1])
                check(fresh.events==events[t],"replayed events")
                check(fresh.save()==(states[t+1] if t<99 else final),"replayed state")
        results.append({"slot":slot,"contacts":w.contacts,"landings":w.landings,"hp":w.actors[1-slot].hp})
    print("WORKSHOP_AIR_COMBAT ",JSON.stringify({"cases":results,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
