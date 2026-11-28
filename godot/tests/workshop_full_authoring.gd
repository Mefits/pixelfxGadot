extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const T=preload("res://lab/training_control.gd")
const Clip=preload("res://lab/unified_motion/workshop_combo_clip.gd")
const Punch=preload("res://lab/training_punch.gd")
const Snap=preload("res://lab/unified_motion/workshop_snapshot.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)

func docs()->Dictionary:
    var out:Dictionary={}
    for i in 3:out[i+1]=Punch.default_doc(Punch.IDS[i])
    return out

func parity(d:Dictionary)->Array:
    var results:Array=[]
    for stage in range(1,4):
        for moving in [false,true]:
            var t=T.new(d)
            t.walker.travel_limit=165.
            t.walker.x=-100.
            if moving:
                for k in 22:t.step(1,true)
            var c=Clip.new()
            check(c.bake(t.walker,d[stage],INF),"source clip accepted "+str(stage))
            if c.frames.is_empty():continue
            t.begin(stage,1)
            check(c.marker==c.preparation+ceili(float(d[stage].events[0].t)*60.),"source marker unchanged")
            var origin:float=t.walker.x
            var mismatches:int=0
            for age in range(1,c.frames.size()):
                t.step(0)
                var f:Dictionary=c.frames[age]
                if f.pose!=t.walker.pose or f.paths!=t.walker.paths or absf(f.root_delta-(t.walker.x-origin))>.000001:mismatches+=1
            check(mismatches==0 and t.active==0,"exact T sampled action")
            results.append({"stage":stage,"moving":moving,"frames":c.frames.size(),"marker":c.marker,"source_marker":c.source_marker,"prep":c.preparation,"pose_mismatches":mismatches})
    return results

func make(d:Dictionary,gap:float):
    var w=W.new(gap,true,2,true,1,{},false)
    check(w.configure_training(d),"training loadout accepted")
    return w

func trace(d:Dictionary,stage:int,gap:float,slot:int,block:bool=false,replay:bool=false,runup:bool=false)->Dictionary:
    var w=make(d,gap)
    var states:Array=[]
    var inputs:Array=[]
    var events:Array=[]
    var marker:int=-1
    var max_speed:float=0.
    for t in 90:
        var pair:Array=[{},{}]
        if runup and t<22:pair[slot]={"forward":true,"sprint":true}
        if t==(22 if runup else 0):pair[slot]={"action":"workshop_combo_"+str(stage)}
        pair[1-slot]={"guard":block}
        if replay:states.append(w.save());inputs.append(pair)
        max_speed=maxf(max_speed,absf(w.walkers[slot].ground_speed))
        w.step(pair[0],pair[1])
        if replay:events.append(w.events.duplicate(true))
        if not w.kick_active[slot].is_empty():marker=w.kick_active[slot].marker
    if replay:
        var final:PackedByteArray=w.save()
        for at in [0,8,20,32,55]:
            var fresh=make(d,gap)
            fresh.restore(states[at])
            for t in range(at,90):
                fresh.step(inputs[t][0],inputs[t][1])
                check(fresh.events==events[t],"full-body replay events")
                check(fresh.save()==(states[t+1] if t<89 else final),"full-body replay state")
    return {"stage":stage,"gap":gap,"slot":slot,"marker":marker,"max_speed":max_speed,"hp":w.actors[1-slot].hp,"contacts":w.contacts}

func chain(d:Dictionary,gap:float,slot:int)->Dictionary:
    var w=make(d,gap)
    var stage:int=1
    for t in 105:
        var pair:Array=[{},{}]
        if t==0:pair[slot]={"action":"workshop_combo_1"}
        elif stage<3 and w.actors[slot].result=="hit" and w.actors[slot].remaining>0 and w.freeze==0:
            stage+=1
            pair[slot]={"action":"workshop_combo_"+str(stage)}
        w.step(pair[0],pair[1])
    return {"gap":gap,"slot":slot,"links":w.links,"contacts":w.contacts,"hp":w.actors[1-slot].hp}

func run()->void:
    var d:Dictionary=docs()
    var results:Dictionary={"source":parity(d),"cases":[],"chain":[]}
    for stage in range(1,4):
        var found:Dictionary={}
        for gap in [22.,26.,30.,34.,18.,14.,38.,42.]:
            var r:Dictionary=trace(d,stage,gap,0)
            if r.contacts.size()==1 and r.contacts[0].result=="hit":found=r;break
        check(not found.is_empty(),"real contact stage "+str(stage))
        if found.is_empty():continue
        var gap:float=found.gap
        var hit:Dictionary=trace(d,stage,gap,0,false,true)
        var mirror:Dictionary=trace(d,stage,gap,1,false,true)
        var block:Dictionary=trace(d,stage,gap,0,true,true)
        var miss:Dictionary=trace(d,stage,110.,0,false,true)
        check(hit.contacts.size()==1 and mirror.contacts.size()==1 and hit.hp==mirror.hp and hit.hp<100,"mirrored single damage")
        check(block.hp==100 and block.contacts.size()==1 and block.contacts[0].result=="block","block full-body marker")
        check(miss.hp==100 and miss.contacts.size()==1 and miss.contacts[0].result=="miss","miss full-body marker")
        results.cases.append_array([hit,mirror,block,miss])
    for gap in [18.,22.,26.,30.,14.,34.]:
        var r:Dictionary=chain(d,gap,0)
        results.chain.append(r)
        if not r.links.is_empty():
            results.chain.append(chain(d,gap,1))
            break
    check(results.chain.any(func(r):return not r.links.is_empty()),"real no-idle authoring cancel")
    var running:Dictionary={}
    for gap in [52.,48.,56.,60.,64.]:
        var r:Dictionary=trace(d,1,gap,0,false,false,true)
        if r.max_speed>=100. and r.contacts.size()==1 and r.contacts[0].result=="hit":running=r;break
    check(not running.is_empty(),"full-body attack from real sprint")
    if not running.is_empty():
        results.running=[trace(d,1,running.gap,0,false,true,true),trace(d,1,running.gap,1,false,true,true)]
        check(results.running[0].hp==92 and results.running[1].hp==92,"mirrored sprint full-body hit")
    # Edit a full-body M key and marker, not merely a panel value.
    var edit:Dictionary=d.duplicate(true)
    var first:Dictionary=edit[1]
    var old_marker:int=ceili(float(first.events[0].t)*60.)
    first.events[0].t=float(old_marker+1)/60.
    for k in first.keys:k.angles.chest+=8.
    var edited:Dictionary=trace(edit,1,26.,0,false,true)
    var standard:Dictionary=trace(d,1,26.,0)
    check(edited.marker!=standard.marker,"authored marker changes calendar")
    check(edited.contacts[0].point!=standard.contacts[0].point,"edited key changes actual strike geometry")
    results.edited=edited
    # Free controlled jump is not a forced-flight workaround. Ground-only
    # source documents must be rejected without destroying original arc.
    var w=make(d,52.)
    var neutral=make(d,52.)
    for t in 65:
        w.step({"edge":256} if t==0 else ({"action":"workshop_combo_1"} if t==14 else {}),{})
        neutral.step({"edge":256} if t==0 else {},{})
        check(w.jumps[0].state==neutral.jumps[0].state and w.actors[0].y==neutral.actors[0].y and w.players[0].final_pose==neutral.players[0].final_pose,"ground authoring rejected during free flight")
    check(w.contacts.is_empty(),"no airborne ground marker")
    print("WORKSHOP_FULL_AUTHORING ",JSON.stringify({"results":results,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
