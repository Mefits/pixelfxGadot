extends SceneTree
const W=preload("res://lab/unified_motion/authored_world.gd")
const Parent=preload("res://lab/unified_motion/world.gd")
const Asset=preload("res://lab/authoring/asset.gd")
var failures:Array=[]
var metrics:Dictionary={}
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)

func trace(d:Dictionary,gap:float,guarded:bool=false,mirror:bool=false)->Dictionary:
    var w=W.new(gap,true,2,true,d)
    var history:Array=[]
    var events:Array=[]
    var states:Array=[]
    var hits:Array=[]
    var side:int=1 if mirror else 0
    for t in 75:
        var pair:Array=[{},{}]
        if t==0:pair[side]={"edge":1}
        pair[1-side]={"guard":guarded}
        history.append(pair.duplicate(true))
        states.append(w.save())
        w.step(pair[0],pair[1])
        events.append(w.events.duplicate(true))
        for e in w.events:
            hits.append([e.tick,e.attack,e.result,e.anchor,e.distance])
            check(e.attack=="jab" and e.anchor==d.events[0].anchor,"actual authored marker")
            check(w.players[side].health==100,"no duplicate kernel HP")
    var final:PackedByteArray=w.save()
    for at in [1,10,20,21,24,40]:
        w.restore(states[at])
        for t in range(at,75):
            w.step(history[t][0],history[t][1])
            check(w.events==events[t],"authoring replay events")
            if t<74:check(w.save()==states[t+1],"authoring replay state")
        check(w.save()==final,"authoring replay final")
    return {"hp":[w.actors[0].hp,w.actors[1].hp],"events":hits,"signature":w.authored_signature,"frames":w.bank.jab.frames.size()}

func run()->void:
    var d:Dictionary=Asset.read(Asset.DIR+"jab.json")
    check(W.document_problem(d)=="","existing document accepted")
    var w=W.new(26.,true,2,true,d)
    var compiled:Dictionary=Asset.build(d,60)
    check(w.bank.jab==compiled.bank.jab and w.players[0].bank.jab==compiled.bank.jab,"same compiler and bank")
    metrics.hit=trace(d,26.)
    metrics.miss=trace(d,90.)
    metrics.block=trace(d,26.,true)
    metrics.mirror=trace(d,26.,false,true)
    check(metrics.hit.hp==[100,92] and metrics.hit.events.size()==1 and metrics.hit.events[0][2]=="hit","authored real hit")
    check(metrics.miss.hp==[100,100] and metrics.miss.events.size()==1 and metrics.miss.events[0][2]=="miss","authored real miss")
    check(metrics.block.hp==[100,100] and metrics.block.events.size()==1 and metrics.block.events[0][2]=="block","authored block")
    check(metrics.mirror.hp==[92,100],"mirror damage")
    # Move the authored contact marker; actual World event must move with it.
    var edited:Dictionary=Asset.normalise(d)
    edited.events[0].t=21./60.
    metrics.edited=trace(edited,26.)
    check(metrics.edited.events.size()==1 and metrics.edited.events[0][0]==21,"v2 edited contact timing")
    var other=W.new(26.,true,2,true,edited)
    check(not other.accepts_snapshot(w.save()) and other.authored_signature!=w.authored_signature,"snapshot revision rejection")
    # Exercise a real M-style arm goal without creating a parallel solver.
    # Deliberately aim well above the opponent to turn the hit into a miss.
    var aimed:Dictionary=d.duplicate(true)
    aimed.goals=[{"joint":"hand_near","xy":[0.,-65.],"clock":"action","center":20./31.,"width":.3,"weight":1.,"priority":2}]
    metrics.aimed=trace(aimed,26.)
    check(metrics.aimed.events.size()==1 and metrics.aimed.events[0][0]==20 and metrics.aimed.events[0][2]=="miss" and metrics.aimed.hp==[100,100],"authored IK edit changes actual contact")
    # A real opponent strike interrupts a later jab before its marker.
    w=W.new(26.,true,2,true,d)
    for t in 65:
        w.step({"edge":1} if t==8 else {},{"action":"cross"} if t==0 else {})
    metrics.interruption=w.contacts.map(func(e):return [e.tick,e.attacker,e.attack,e.result])
    check(w.contacts.any(func(e):return e.attacker==1 and e.result=="hit"),"opponent hit interrupts")
    check(not w.contacts.any(func(e):return e.attacker==0 and e.attack=="jab"),"interrupted authored marker absent")
    # Invalid docs leave the original bank intact with a visible error.
    var bad:Dictionary=d.duplicate(true)
    bad.events.append(bad.events[0].duplicate(true))
    var rejected=W.new(26.,true,2,true,bad)
    var parent=Parent.new(26.)
    check(not rejected.authoring_error.is_empty() and rejected.bank.jab==parent.bank.jab,"reject multi-marker doc")
    w=W.new(26.)
    for t in 100:
        var a:Dictionary={"edge":256} if t==0 else ({"edge":1} if t==40 else {})
        w.step(a,{})
        parent.step(a,{})
        check(bytes_to_var(w.save())[2]==parent.save() and w.events==parent.events,"opt-out parent parity")
    metrics.failures=failures
    print("UNIFIED_AUTHORING ",JSON.stringify(metrics))
    quit(0 if failures.is_empty() else 1)
