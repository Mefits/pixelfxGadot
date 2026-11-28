extends SceneTree
const W=preload("res://lab/unified_motion/workshop_world.gd")
const Snap=preload("res://lab/unified_motion/workshop_snapshot.gd")
# Observe the real resolver's interruption hook before it clears T ownership.
# No overridden contact geometry, seeded damage, or simulated events.
class ObservedWorld extends W:
    var interruptions:Array=[]
    func interrupted(slot:int)->void:
        interruptions.append({"tick":tick,"slot":slot,"phase":jumps[slot].state,"age":jumps[slot].age,"altitude":jumps[slot].altitude,"y":actors[slot].y,"vy":actors[slot].vy,"kick":kick_active[slot].get("id",""),"kick_age":kick_active[slot].get("age",-1)})
        super.interrupted(slot)

var failures:Array=[]
const TICKS:int=120
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)

func commands(t:int,slot:int,s:Dictionary)->Array:
    var a:Dictionary={}
    var b:Dictionary={}
    if s.kind=="air":
        if t==0:a.edge=256;b.edge=256
        if t==14:a.action=s.action
    elif s.kind=="interrupt":
        if t==0:a.action="jab"
        if t==int(s.jump):b.edge=256
    else:
        if t<int(s.kick):a={"forward":true,"sprint":true}
        if t==int(s.kick):a.edge=s.edge
        if s.counter>=0 and t==int(s.counter):b.action="jab"
    # Retreat only after recovery, and verify actual resumed neutral movement.
    if t>=90:
        if s.kind=="interrupt":b.back=true
        else:a.back=true
    return [a,b] if slot==0 else [b,a]

func make_world(s:Dictionary):
    return ObservedWorld.new(float(s.gap),true,2,true,1,{},false,s.get("settings",{}))

func frozen_state(w)->Array:
    var data:Array=[]
    for i in 2:
        data.append([w.root_x(i),w.actors[i].y,w.actors[i].vy,w.players[i].age,w.players[i].final_pose.duplicate(true),Snap.save(w.walkers[i],w.jumps[i]),w.kick_active[i].duplicate(true)])
    return data

func execute(s:Dictionary,slot:int,validate:bool)->Dictionary:
    var w=make_world(s)
    var states:Array=[]
    var inputs:Array=[]
    var events:Array=[]
    var frozen:int=0
    var freeze_ok:bool=true
    var active_air_freeze:int=0
    var before_move:float=0.
    var first_ground:int=-1
    var positive_speed:float=0.
    var starts_with_speed:float=0.
    var contact_phase:int=-1
    var contact_tick:int=-1
    var checkpoints:Array=[0]
    var target:int=1-slot
    for t in TICKS:
        var pair:Array=commands(t,slot,s)
        if validate:
            states.append(w.save())
            inputs.append(pair)
        var was_frozen:bool=w.freeze>0
        var held:Array=frozen_state(w) if was_frozen else []
        if t==90:before_move=w.root_x(target if s.kind=="interrupt" else slot)
        if s.kind=="kick" and t==int(s.kick):starts_with_speed=absf(w.walkers[slot].ground_speed)
        positive_speed=maxf(positive_speed,absf(w.walkers[slot].ground_speed))
        w.step(pair[0],pair[1])
        if validate:events.append(w.events.duplicate(true))
        if was_frozen:
            frozen+=1
            if w.jumps[0].state!=0 or w.jumps[1].state!=0:active_air_freeze+=1
            if held!=frozen_state(w):freeze_ok=false
        for e in w.events:
            if e.result=="hit":
                contact_tick=t
                if validate:checkpoints.append(t)
        if not w.interruptions.is_empty() and contact_phase<0:
            contact_phase=int(w.interruptions[0].phase)
            if validate:checkpoints.append(t+1)
        if contact_tick>=0 and first_ground<0 and not w.airborne(target) and w.jumps[target].state==0:first_ground=t
    var mover:int=target if s.kind=="interrupt" else slot
    var motion:float=absf(w.root_x(mover)-before_move)
    var result:Dictionary={"scenario":s,"slot":slot,"contacts":w.contacts.duplicate(true),"interruptions":w.interruptions.duplicate(true),"hp":[w.actors[0].hp,w.actors[1].hp],"landings":w.landings.duplicate(true),"jumps":w.jump_log.duplicate(true),"frozen_ticks":frozen,"active_air_freeze":active_air_freeze,"freeze_ok":freeze_ok,"first_ground":first_ground,"resumed_motion":motion,"final_ground":not w.airborne(mover) and w.jumps[mover].state==0,"max_speed":positive_speed,"entry_speed":starts_with_speed}
    if validate:
        check(frozen>0 and freeze_ok,"actual hitstop freezes root pose jump and kick age")
        check(motion>1. and bool(result.final_ground),"neutral movement resumes on ground")
        var final:PackedByteArray=w.save()
        checkpoints.append(90)
        for at in checkpoints:
            var fresh=make_world(s)
            fresh.restore(states[at])
            for t in range(at,TICKS):
                fresh.step(inputs[t][0],inputs[t][1])
                check(fresh.events==events[t],"restore events "+str(s.kind))
                check(fresh.save()==(states[t+1] if t<TICKS-1 else final),"restore bytes "+str(s.kind))
    return result

func hit_on(r:Dictionary,slot:int,attack:String)->bool:
    return r.contacts.any(func(e):return e.attacker==slot and e.attack==attack and e.result=="hit")

func find_interrupt(phase:int)->Dictionary:
    # Small bounded timing search against actual jab geometry.
    for gap in [26.,22.,30.,18.,34.]:
        for jt in ([16,17,18,19,20] if phase==1 else [10,11,12,13,14,15]):
            var s:Dictionary={"kind":"interrupt","gap":gap,"jump":jt,"settings":{"height_scale":.5,"flight_seconds":1.4}}
            var r:Dictionary=execute(s,0,false)
            if hit_on(r,0,"jab") and r.interruptions.any(func(e):return e.slot==1 and e.phase==phase):return s
    return {}

func run()->void:
    var results:Array=[]
    for phase in [1,2]:
        var s:Dictionary=find_interrupt(phase)
        check(not s.is_empty(),"actual jump interruption phase "+str(phase))
        if s.is_empty():continue
        for slot in 2:
            var r:Dictionary=execute(s,slot,true)
            check(hit_on(r,slot,"jab"),"mirrored jab contact")
            check(r.interruptions.any(func(e):return e.slot==1-slot and e.phase==phase),"real resolver interrupted requested phase")
            check(r.hp[1-slot]==92 and r.contacts.size()==1,"single damage")
            if phase==2:
                check(r.landings.any(func(e):return e[1]==1-slot),"interrupted flight lands")
            results.append(r)
    for slot in 2:
        var r:Dictionary=execute({"kind":"air","gap":26.,"action":"air_pulse"},slot,true)
        check(hit_on(r,slot,"air_pulse"),"actual free jump air pulse")
        check(r.active_air_freeze>0,"hitstop with live T jump")
        check(r.landings.any(func(e):return e[1]==slot),"air pulse attacker lands")
        results.append(r)
    for edge in [1024,2048]:
        var found:Dictionary={}
        for gap in [48.,52.,56.,60.,64.]:
            var s:Dictionary={"kind":"kick","gap":gap,"kick":22,"edge":edge,"counter":-1}
            var r:Dictionary=execute(s,0,false)
            if r.entry_speed>60.01 and hit_on(r,0,"workshop_"+("k" if edge==1024 else "l")+"_0"):
                found=s
                break
        if found.is_empty():print("SPRINT_KICK_UNQUALIFIED ",edge);continue
        for slot in 2:
            var r:Dictionary=execute(found,slot,true)
            check(r.entry_speed>60.01 and hit_on(r,slot,"workshop_"+("k" if edge==1024 else "l")+"_"+str(slot)),"mirrored sprint kick hit")
            check(r.contacts.size()==1 and r.hp[1-slot]==82,"single kick damage")
            results.append(r)
        # Optional genuine counter before the kick marker. Do not invent one.
        for ct in [10,12,14]:
            var counter:Dictionary=found.duplicate(true)
            counter.counter=ct
            var r:Dictionary=execute(counter,0,false)
            if hit_on(r,1,"jab") and r.interruptions.any(func(e):return e.slot==0 and not str(e.kick).is_empty()):
                for slot in 2:
                    var c:Dictionary=execute(counter,slot,true)
                    check(hit_on(c,1-slot,"jab") and c.interruptions.any(func(e):return e.slot==slot and not str(e.kick).is_empty()),"mirrored kick interruption")
                    check(c.contacts.size()==1 and c.hp[slot]==92 and c.hp[1-slot]==100,"interrupted marker absent, single jab damage")
                    results.append(c)
                break
    print("WORKSHOP_INTERRUPTIONS ",JSON.stringify({"cases":results,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
