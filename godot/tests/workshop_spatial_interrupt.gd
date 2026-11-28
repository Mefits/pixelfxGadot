extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Entry=preload("res://lab/spatial_lab/spatial_motion_entry.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)

func make(gap:float):
    return W.new(gap,true,2,true,1,{},false,{},[{},{}],true,true)

func interrupt(id:String,gap:float,start:int,slot:int,validate:bool=false)->Dictionary:
    var w=make(gap)
    var states:Array=[]
    var events:Array=[]
    var inputs:Array=[]
    var observed:bool=false
    var phase:int=-1
    var recovery_frames:int=0
    var bad_support:int=0
    var freeze_ok:bool=true
    var freeze_ticks:int=0
    var max_step:float=0.
    var prev:Dictionary={}
    for joint in w.players[slot].rig.points:prev[joint]=w.point(slot,joint)-Vector2(w.root_x(slot),w.actors[slot].y)
    for t in 80:
        var pair:Array=[{},{}]
        if t==0:pair[1-slot]={"action":"jab"}
        if t==start:pair[slot]={"action":id}
        if t>=50:pair[slot]={"back":true}
        var frozen:bool=w.freeze>0
        var before:Dictionary=w.spatial_slots[slot].duplicate(true)
        if validate:states.append(w.save());inputs.append(pair)
        w.step(pair[0],pair[1])
        if validate:events.append(w.events.duplicate(true))
        var s:Dictionary=w.spatial_slots[slot]
        var recovery:bool=s.get("recover",false)
        var delta:float=0.
        for joint in prev:
            var p:Vector2=w.point(slot,joint)-Vector2(w.root_x(slot),w.actors[slot].y)
            delta=maxf(delta,p.distance_to(prev[joint]))
            prev[joint]=p
        if recovery:
            if not observed:phase=s.age
            observed=true
            recovery_frames+=1
            max_step=maxf(max_step,delta)
            if not s.recover_error.is_empty():bad_support+=1
            if frozen:
                freeze_ticks+=1
                if before!=s or delta>.0001:freeze_ok=false
            if validate:
                var r=FK.new()
                Entry.write_exact(r,w.spatial_sample(slot))
                for joint in r.ids_in_order():
                    var parent:String=r.parent_id(joint)
                    if not parent.is_empty():check(absf(r.point3(joint).distance_to(r.point3(parent))-r.rest_offset_xyz(joint).length())<.0001,"interrupted fixed bone lengths")
        elif before.get("recover",false):max_step=maxf(max_step,delta)
    if validate:
        check(observed and phase>=0 and phase<12 and recovery_frames>0,"actual interrupted early bridge")
        check(freeze_ok and freeze_ticks>0,"spatial pose freezes on actual hit")
        check(max_step<12. and bad_support==0,"bounded supported interrupt recovery")
        check(w.actors[slot].hp==92 and w.contacts.size()==1 and w.contacts[0].attacker==1-slot,"no canceled strike or duplicate damage")
        check(not w.spatial_active(slot) and w.walkers[slot].ground_speed<0.,"returns to original locomotion")
        var final:PackedByteArray=w.save()
        for at in [start+1,21,25,30,50]:
            var fresh=make(gap)
            fresh.restore(states[at])
            for t in range(at,80):
                fresh.step(inputs[t][0],inputs[t][1])
                check(fresh.events==events[t],"interrupt replay events")
                check(fresh.save()==(states[t+1] if t<79 else final),"interrupt replay bytes")
    return {"id":id,"gap":gap,"start":start,"slot":slot,"observed":observed,"phase":phase,"recovery_frames":recovery_frames,"bad_support":bad_support,"freeze_ticks":freeze_ticks,"freeze_ok":freeze_ok,"max_step":max_step,"contacts":w.contacts}

func gates()->Dictionary:
    var w=make(300.)
    for t in 22:w.step({"back":true,"sprint":true},{})
    var speed:float=w.walkers[0].ground_speed
    w.step({"action":"spatial_g20","back":true,"sprint":true},{})
    check(absf(speed)>100. and not w.spatial_active(0),"running entry deliberately rejected")
    var jump=make(52.)
    var neutral=make(52.)
    for t in 65:
        jump.step({"edge":256} if t==0 else ({"action":"spatial_hook"} if t==14 else {}),{})
        neutral.step({"edge":256} if t==0 else {},{})
        check(jump.actors[0].y==neutral.actors[0].y and jump.players[0].final_pose==neutral.players[0].final_pose,"free jump remains original")
    check(jump.starts.is_empty(),"spatial ground action rejected during free jump")
    var after=make(90.)
    var ended:int=-1
    var began:int=-1
    for t in 85:
        var cmd:Dictionary={"action":"jab"} if t==0 else {}
        if t>0 and after.actors[0].action=="jab" and after.actors[0].remaining<=3:cmd={"action":"spatial_g20"}
        var prev:String=after.actors[0].action
        after.step(cmd,{})
        if prev=="jab" and after.actors[0].action=="":ended=t
        if after.spatial_active(0) and began<0:began=t
    check(began==ended+1 and ended>=0,"previous attack enters spatial without intervening idle")
    return {"sprint_speed":speed,"previous_attack_end":ended,"spatial_start":began}

func run()->void:
    var cases:Array=[]
    for id in W.SPATIAL_ACTIONS:
        var found:Dictionary={}
        for gap in [26.,22.,30.,18.]:
            for start in [16,14,18,12]:
                var r:Dictionary=interrupt(id,gap,start,0)
                if r.observed and r.phase<12 and r.bad_support==0 and r.max_step<12.:
                    found=r;break
            if not found.is_empty():break
        check(not found.is_empty(),"qualified interruption "+id)
        if not found.is_empty():
            for slot in 2:cases.append(interrupt(id,found.gap,found.start,slot,true))
    print("WORKSHOP_SPATIAL_INTERRUPT ",JSON.stringify({"cases":cases,"gates":gates(),"failures":failures}))
    quit(0 if failures.is_empty() else 1)
