extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
func _initialize():call_deferred("run")
func run():
    var best:Dictionary={"distance":INF}
    var hits:Array=[]
    var count:int=0
    for gap in ([] if "--fixed" in OS.get_cmdline_user_args() else range(28,101,4)):
        for delay in range(0,31,2):
            var w=W.new(float(gap),false,2,true,1,{},false,{},[{},{}],true,true)
            var minimum_gap:float=INF
            for t in 45:
                w.step({"action":"spatial_hook"} if t==0 else {},{"forward":t>=delay,"sprint":t>=delay})
                minimum_gap=minf(minimum_gap,w.root_x(1)-w.root_x(0))
                if not w.events.is_empty():
                    var e:Dictionary=w.events[0]
                    var result:Dictionary={"gap":gap,"delay":delay,"tick":t,"distance":e.distance,"result":e.result,"min_gap":minimum_gap,"roots":[w.root_x(0),w.root_x(1)],"hp":w.actors[1].hp,"event":e}
                    count+=1
                    if e.distance<best.distance:best=result
                    if e.result=="hit":hits.append(result)
                    break
    print("HOOK_SCAN ",JSON.stringify({"cases":count,"best":best,"hits":hits}))
    var failures:Array=[]
    for slot in 2:
        var w=W.new(52.,true,2,true,1,{},false,{},[{},{}],true,true)
        var min_gap:float=INF
        for t in 90:
            var pair:Array=[{},{}]
            if t==0:pair[slot]={"action":"spatial_hook"}
            pair[1-slot]={"forward":t>=10,"sprint":t>=10}
            w.step(pair[0],pair[1])
            min_gap=minf(min_gap,w.root_x(1)-w.root_x(0))
        print("HOOK_FIXED ",JSON.stringify({"slot":slot,"min_gap":min_gap,"contacts":w.contacts,"hp":w.actors[1-slot].hp}))
        if w.contacts.size()!=1 or w.actors[1-slot].hp!=82 or min_gap<6.:failures.append("fixed trace "+str(slot))
        elif w.contacts[0].tick!=40 or w.contacts[0].result!="hit":failures.append("source marker "+str(slot))
    print("HOOK_FAILURES ",JSON.stringify(failures))
    quit(0 if failures.is_empty() else 1)
