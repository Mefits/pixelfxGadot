extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const Asset=preload("res://lab/authoring/asset.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)

func trace(doc:Dictionary,gap:float,slot:int,block:bool=false)->Dictionary:
    var w=W.new(gap,true,2,true,1,doc,false)
    var compiled:Dictionary=Asset.build(doc,60)
    check(w.authoring_error.is_empty() and w.bank.jab==compiled.bank.jab,"live C uses M compiler")
    var states:Array=[]
    var events:Array=[]
    var commands:Array=[]
    for t in 75:
        var a:Dictionary={"edge":1} if t==0 else {}
        var b:Dictionary={"guard":block}
        var pair:Array=[a,b] if slot==0 else [b,a]
        states.append(w.save())
        commands.append(pair)
        w.step(pair[0],pair[1])
        events.append(w.events.duplicate(true))
    var final:PackedByteArray=w.save()
    check(w.contacts.size()==1,"one authoritative authored marker")
    check(w.players[slot].health==100,"no duplicate kernel damage")
    for at in [0,8,19,22,40]:
        var fresh=W.new(gap,true,2,true,1,doc,false)
        fresh.restore(states[at])
        for t in range(at,75):
            fresh.step(commands[t][0],commands[t][1])
            check(fresh.events==events[t],"authored C replay events")
            check(fresh.save()==(states[t+1] if t<74 else final),"authored C replay state")
    return {"hp":w.actors[1-slot].hp,"contacts":w.contacts}

func run()->void:
    var doc:Dictionary=Asset.read(Asset.DIR+"jab.json")
    var results:Dictionary={}
    results.hit=trace(doc,26.,0)
    results.mirror=trace(doc,26.,1)
    results.miss=trace(doc,90.,0)
    results.block=trace(doc,26.,0,true)
    check(results.hit.hp==92 and results.mirror.hp==92 and results.miss.hp==100 and results.block.hp==100,"actual M hit/mirror/miss/block")
    check(results.block.contacts[0].result=="block" and results.miss.contacts[0].result=="miss","actual outcomes")
    var edited:Dictionary=Asset.normalise(doc)
    edited.events[0].t=21./60.
    results.edited=trace(edited,26.,0)
    check(results.edited.contacts[0].tick==21,"M marker edit drives actual C")
    var aimed:Dictionary=doc.duplicate(true)
    aimed.goals=[{"joint":"hand_near","xy":[0.,-65.],"clock":"action","center":20./31.,"width":.3,"weight":1.,"priority":2}]
    results.aimed=trace(aimed,26.,0)
    check(results.aimed.hp==100 and results.aimed.contacts[0].result=="miss","M arm goal changes actual C hit")
    var w=W.new(26.,true,2,true,1,doc,false)
    for t in 70:
        w.step({"edge":1} if t==8 else {},{"action":"cross"} if t==0 else {})
    results.interrupted=w.contacts
    check(w.contacts.any(func(e):return e.attacker==1 and e.result=="hit") and not w.contacts.any(func(e):return e.attacker==0 and e.attack=="jab"),"interrupted M marker absent")
    print("WORKSHOP_AUTHORING ",JSON.stringify({"cases":results,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
