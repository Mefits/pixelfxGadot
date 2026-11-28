extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const CommandMap=preload("res://lab/combat_study_006/control.gd")
const Feel=preload("res://lab/unified_motion/workshop_world.gd")
var failures:Array[String]=[]

func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)
func make_world(gap:float=26.):return W.new(gap,true,2,true,1,{},false,{},[{},{}],true,false)
func find_contact(w,action:String)->Dictionary:
    for ev in w.contacts:
        if int(ev.attacker)==0 and str(ev.attack)==action:return ev
    return {}

func replay_trace(r:Dictionary,anchors:Array,label:String)->void:
    var w=make_world(26.)
    for at in anchors:
        w.restore(r.states[at])
        for t in range(at,r.commands.size()):
            w.step(r.commands[t][0],r.commands[t][1])
            check(w.events==r.events[t],label+" events "+str(at)+"/"+str(t))
            check(w.save()==(r.states[t+1] if t+1<r.states.size() else r.final),label+" state "+str(at)+"/"+str(t))

func result_trace(result:String,buffer_follow:bool=false,attack_edge:int=CommandMap.HEAVY,attack_name:String="cross")->Dictionary:
    var gap:float=120. if result=="miss" else 26.
    var w=make_world(gap)
    var marker_tick:int=-1
    var marker_left:int=-1
    var first_freeze:int=0
    var follow_start:int=-1
    var follow_sent:bool=false
    var freeze_ticks:int=0
    var buffer_freeze_ticks:int=0
    var buffer_expiry_at_capture:int=-1
    var buffer_expiry_after_freeze:int=-1
    var resume_tick:int=-1
    var before_speed:float=0.
    var states:Array=[]
    var commands:Array=[]
    var events:Array=[]
    for t in 90:
        var a:Dictionary={"forward":true}
        var b:Dictionary={"guard":result=="block"}
        if t==0:a.edge=attack_edge
        if buffer_follow and t==2:a.action="kick"
        if not buffer_follow and marker_tick>=0 and t==marker_tick+1:
            a.action="kick"
            follow_sent=true
        if w.freeze>0:
            freeze_ticks+=1
            if buffer_follow and marker_tick>=0 and buffer_expiry_after_freeze<0:buffer_freeze_ticks+=1
        states.append(w.save())
        commands.append([a.duplicate(true),b.duplicate(true)])
        w.step(a,b)
        events.append(w.events.duplicate(true))
        var ev:Dictionary=find_contact(w,attack_name)
        if not ev.is_empty() and marker_tick<0:
            marker_tick=int(ev.tick)
            marker_left=int(w.actors[0].remaining)
            first_freeze=int(w.freeze)
        if buffer_follow and t==2:buffer_expiry_at_capture=int(w.actors[0].expires)
        if buffer_follow and marker_tick>=0 and freeze_ticks>0 and w.freeze==0 and buffer_expiry_after_freeze<0:
            buffer_expiry_after_freeze=int(w.actors[0].expires)
        for start in w.starts:
            if int(start[1])==0 and str(start[2])=="kick" and follow_start<0:follow_start=int(start[0])
        if resume_tick<0 and absf(w.walkers[0].ground_speed)>.01:
            resume_tick=t
        before_speed=maxf(before_speed,absf(w.walkers[0].ground_speed))
    return {"world":w,"result":result,"marker_tick":marker_tick,"marker_remaining":marker_left,"follow_start":follow_start,"follow_sent":follow_sent,"first_freeze":first_freeze,"freeze_ticks":freeze_ticks,"buffer_freeze_ticks":buffer_freeze_ticks,"resume_tick":resume_tick,"max_walk_speed":before_speed,"buffer_expiry_at_capture":buffer_expiry_at_capture,"buffer_expiry_after_freeze":buffer_expiry_after_freeze,"states":states,"commands":commands,"events":events,"final":w.save()}

func guard_buffer_trace(hold_ticks:int)->Dictionary:
    var w=make_world(26.)
    var start_tick:int=-1
    var buffer_at_release:String=""
    for t in 30:
        var a:Dictionary={"guard":t<hold_ticks}
        if t==0:a.edge=CommandMap.LIGHT
        if t==hold_ticks:buffer_at_release=str(w.actors[0].buffer)
        w.step(a,{})
        for start in w.starts:
            if int(start[1])==0 and str(start[2])=="jab" and start_tick<0:start_tick=int(start[0])
    return {"start_tick":start_tick,"buffer_at_release":buffer_at_release,"action":str(w.actors[0].action),"buffer":str(w.actors[0].buffer)}

func run()->void:
    var hit:Dictionary=result_trace("hit")
    var block:Dictionary=result_trace("block")
    var miss:Dictionary=result_trace("miss")
    var jab_hit:Dictionary=result_trace("hit",false,CommandMap.LIGHT,"jab")
    var jab_miss:Dictionary=result_trace("miss",false,CommandMap.LIGHT,"jab")
    replay_trace(hit,[0,1,hit.marker_tick,hit.marker_tick+1,hit.marker_tick+4,89],"ground hit recovery replay")
    replay_trace(block,[0,1,block.marker_tick,block.marker_tick+1,block.marker_tick+4,89],"ground block recovery replay")
    replay_trace(miss,[0,1,miss.marker_tick,miss.marker_tick+1,89],"ground miss recovery replay")
    replay_trace(jab_hit,[0,1,jab_hit.marker_tick,jab_hit.marker_tick+1,89],"ground jab hit recovery replay")
    replay_trace(jab_miss,[0,1,jab_miss.marker_tick,jab_miss.marker_tick+1,89],"ground jab miss recovery replay")
    check(not find_contact(hit.world,"cross").is_empty() and find_contact(hit.world,"cross").result=="hit","ground cross hit uses real marker")
    check(not find_contact(block.world,"cross").is_empty() and find_contact(block.world,"cross").result=="block","ground cross block uses real guard")
    check(not find_contact(miss.world,"cross").is_empty() and find_contact(miss.world,"cross").result=="miss","ground cross whiff uses real marker")
    check(hit.marker_remaining>0 and hit.marker_remaining<miss.marker_remaining,"hit recovery shortens but keeps a link window")
    check(block.marker_remaining>0 and block.marker_remaining<miss.marker_remaining,"block recovery differs from punishable miss")
    check(hit.marker_remaining<=block.marker_remaining,"hit recovers before block")
    check(hit.first_freeze==4 and block.first_freeze==4 and miss.first_freeze==0,"first hitstop window preserves authored 4-tick timing")
    check(jab_hit.marker_remaining<jab_miss.marker_remaining and jab_hit.marker_remaining>0,"normal ground jab recovery is shortened only on hit")

    var buffered:Dictionary=result_trace("hit",true)
    replay_trace(buffered,[0,1,2,buffered.marker_tick,buffered.marker_tick+1,89],"buffered hit-confirm replay")
    check(buffered.buffer_expiry_at_capture-2==Feel.ATTACK_BUFFER,"attack input buffer duration is 18 ticks")
    check(buffered.buffer_expiry_after_freeze-buffered.buffer_expiry_at_capture==buffered.buffer_freeze_ticks,"attack buffer pauses during hitstop")
    check(buffered.world.starts.any(func(s):return int(s[1])==0 and str(s[2])=="kick"),"buffered hit-confirm starts linked kick")

    var guard_held:Dictionary=guard_buffer_trace(6)
    var guard_expired:Dictionary=guard_buffer_trace(20)
    check(int(guard_held.start_tick)==6 and str(guard_held.buffer_at_release)=="jab","attack buffer survives a short guard hold and starts on release")
    check(int(guard_expired.start_tick)<0 and str(guard_expired.buffer_at_release)=="","guard-held attack buffer expires instead of firing late")

    # A whiff remains punishable: the next command is queued, never cancelled
    # through the miss recovery. A block is also not converted into a hit link.
    check(miss.follow_sent and (miss.follow_start<0 or miss.follow_start>miss.marker_tick+1),"miss cannot cancel into cross")
    check(block.follow_sent and (block.follow_start<0 or block.follow_start>block.marker_tick+1),"block cannot use hit-confirm cancel")

    var report:Dictionary={
        "hit":{"remaining_at_marker":hit.marker_remaining,"follow_start":hit.follow_start,"resume_tick":hit.resume_tick,"first_freeze":hit.first_freeze,"total_freeze":hit.freeze_ticks},
        "block":{"remaining_at_marker":block.marker_remaining,"follow_start":block.follow_start,"resume_tick":block.resume_tick,"first_freeze":block.first_freeze,"total_freeze":block.freeze_ticks},
        "miss":{"remaining_at_marker":miss.marker_remaining,"follow_start":miss.follow_start,"resume_tick":miss.resume_tick,"first_freeze":miss.first_freeze,"total_freeze":miss.freeze_ticks},
        "jab":{"hit_remaining":jab_hit.marker_remaining,"miss_remaining":jab_miss.marker_remaining},
        "buffer":{"expires_at_capture":buffered.buffer_expiry_at_capture,"expires_after_freeze":buffered.buffer_expiry_after_freeze,"kick_started":buffered.world.starts.any(func(s):return int(s[1])==0 and str(s[2])=="kick")},
        "guard_buffer":{"released":guard_held,"expired":guard_expired},
        "failures":failures
    }
    print("UNIFIED_COMBAT_FEEL ",JSON.stringify(report))
    quit(0 if failures.is_empty() else 1)
