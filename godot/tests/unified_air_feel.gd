extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const ControlMap=preload("res://lab/combat_study_006/control.gd")
const Feel=preload("res://lab/unified_motion/workshop_world.gd")
const Asset=preload("res://lab/authoring/asset.gd")
var failures:Array[String]=[]
var report:Dictionary={}

func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)

func make_world(gap:float=26.,settings:Dictionary={}):
    return W.new(gap,true,2,true,1,{},false,settings,[{},{}],true,false)

func make_m_world(gap:float):
    var doc:Dictionary=Asset.read(Asset.DIR+"jab.json")
    return W.new(gap,true,2,true,1,doc,false,{},[{},{}],true,false)

func aim_pose(target_air:bool):
    var w=make_world(26.)
    for t in 53:
        var a:Dictionary={}
        var b:Dictionary={}
        if t==0:
            a.edge=256
            if target_air:b.edge=256
        if t==47:a.edge=ControlMap.LIGHT
        w.step(a,b)
    return w

func action_name(edge:int)->String:
    match edge:
        ControlMap.LIGHT:return "air_cross"
        ControlMap.HEAVY:return "slam"
        ControlMap.SKILL:return "air_pulse"
    return ""

func contact_for(w,slot:int,action:String)->Dictionary:
    for ev in w.contacts:
        if int(ev.attacker)==slot and str(ev.attack)==action:return ev
    return {}

func trace(slot:int,edge:int,start_tick:int,target_air:bool=false,guarded:bool=false,gap:float=26.,jump_start:int=0,parry_at:int=-1)->Dictionary:
    var w=make_world(gap)
    var states:Array=[]
    var commands:Array=[]
    var events:Array=[]
    var started:bool=false
    var action_at_start:String=""
    var flight_at_start:bool=false
    var target_air_at_start:bool=false
    var contact_state:Dictionary={}
    var post_contact_motion:Array=[]
    for t in 82:
        var pair:Array=[{},{}]
        if t==jump_start:pair[slot].edge=int(pair[slot].get("edge",0))|256
        if t==0 and target_air:pair[1-slot].edge=int(pair[1-slot].get("edge",0))|256
        if t==start_tick:pair[slot].edge=int(pair[slot].get("edge",0))|edge
        if guarded:pair[1-slot].guard=true
        if t==parry_at:pair[1-slot].action="parry"
        states.append(w.save())
        commands.append([pair[0].duplicate(true),pair[1].duplicate(true)])
        w.step(pair[0],pair[1])
        events.append(w.events.duplicate(true))
        if contact_state.is_empty():
            for ev in w.events:
                if int(ev.attacker)==slot and str(ev.attack)==action_name(edge):
                    contact_state={"attacker_stun":int(w.actors[slot].stun),"attacker_y":float(w.actors[slot].y),"attacker_vy":float(w.actors[slot].vy),"attacker_jump_state":int(w.jumps[slot].state),"attacker_owned":bool(w.owned[slot]),"freeze":int(w.freeze),"target_stun":int(w.actors[1-slot].stun),"target_hp":int(w.actors[1-slot].hp),"target_evade_left":int(w.actors[1-slot].evade_left),"target_airborne":w.airborne(1-slot),"parries":w.parries.size(),"evades":w.evades.size()}
        elif post_contact_motion.size()<8:
            post_contact_motion.append({"y":float(w.actors[slot].y),"vy":float(w.actors[slot].vy),"jump_state":int(w.jumps[slot].state)})
        if t==start_tick:
            action_at_start=str(w.actors[slot].action)
            started=action_at_start==action_name(edge)
            flight_at_start=w.jumps[slot].state==2 and w.airborne(slot)
            target_air_at_start=w.airborne(1-slot)
    var ev:Dictionary=contact_for(w,slot,action_name(edge))
    return {"world":w,"states":states,"commands":commands,"events":events,"started":started,"action_at_start":action_at_start,"flight_at_start":flight_at_start,"target_air_at_start":target_air_at_start,"contact":ev,"contact_state":contact_state,"post_contact_motion":post_contact_motion,"final":w.save()}

func pulse_evade_trace()->Dictionary:
    var w=make_world(26.)
    var states:Array=[]
    var commands:Array=[]
    var events:Array=[]
    var contact_state:Dictionary={}
    for t in 72:
        var a:Dictionary={}
        var b:Dictionary={}
        if t==0:a.edge=256;b.edge=256
        if t==21:a.edge=ControlMap.LIGHT
        if t==27:a.edge=ControlMap.SKILL
        if t==34:b.escape=true
        states.append(w.save())
        commands.append([a.duplicate(true),b.duplicate(true)])
        w.step(a,b)
        events.append(w.events.duplicate(true))
        if contact_state.is_empty():
            for ev in w.events:
                if int(ev.attacker)==0 and str(ev.attack)=="air_pulse":
                    contact_state={"attacker_stun":int(w.actors[0].stun),"target_hp":int(w.actors[1].hp),"target_evade_left":int(w.actors[1].evade_left),"target_airborne":w.airborne(1),"evades":w.evades.size()}
    var contact:Dictionary=contact_for(w,0,"air_pulse")
    return {"world":w,"states":states,"commands":commands,"events":events,"contact":contact,"contact_state":contact_state,"final":w.save()}

func find_hit(slot:int,edge:int,target_air:bool=false)->Dictionary:
    # Grounded target contact is only geometrically reachable at the low
    # end of the original JumpControl arc and legal minimum pushbox spacing.
    var starts:Array=[14] if target_air else ([46] if edge==ControlMap.HEAVY else [47])
    for start_tick in starts:
        var r:Dictionary=trace(slot,edge,start_tick,target_air,false,26.)
        if r.started and not r.contact.is_empty() and r.contact.result=="hit":
            r.start_tick=start_tick
            return r
    return {}

func replay(r:Dictionary,anchors:Array,label:String)->void:
    var w=make_world()
    for at in anchors:
        w.restore(r.states[at])
        for t in range(at,r.commands.size()):
            w.step(r.commands[t][0],r.commands[t][1])
            check(w.events==r.events[t],label+" events "+str(at)+"/"+str(t))
            check(w.save()==(r.states[t+1] if t+1<r.states.size() else r.final),label+" state "+str(at)+"/"+str(t))

func replay_m(r:Dictionary,anchors:Array,label:String)->void:
    var w=make_m_world(52.)
    for at in anchors:
        w.restore(r.states[at])
        for t in range(at,r.commands.size()):
            w.step(r.commands[t][0],r.commands[t][1])
            check(w.events==r.events[t],label+" events "+str(at)+"/"+str(t))
            check(w.save()==(r.states[t+1] if t+1<r.states.size() else r.final),label+" state "+str(at)+"/"+str(t))

func run()->void:
    var names:Array=["air_cross","slam","air_pulse"]
    var edges:Array=[ControlMap.LIGHT,ControlMap.HEAVY,ControlMap.SKILL]
    var ground_hits:Array=[]
    var close_ground_hits:Array=[]
    var minimum_gap:Array=[]
    var airborne_hits:Array=[]
    var ground_aim:Dictionary={}
    for n in edges.size():
        var edge:int=edges[n]
        var name:String=names[n]
        for slot in 2:
            var hit:Dictionary=find_hit(slot,edge,false)
            check(not hit.is_empty(),name+" real hit on grounded target slot "+str(slot))
            if hit.is_empty():continue
            var w=hit.world
            check(hit.started and hit.flight_at_start and not hit.target_air_at_start,name+" starts from genuine free jump against grounded target")
            check(w.contacts.size()==1 and w.actors[1-slot].hp==100-int(w.rule_for(name).damage),name+" one real Combat-resolved hit")
            if name=="slam":
                check(w.actors[1-slot].vy==0. and w.actors[1-slot].y==0.,"ground slam does not leave stale positive target vy")
                check(int(hit.contact_state.attacker_jump_state)==0 and not bool(hit.contact_state.attacker_owned) and float(hit.contact_state.attacker_vy)>=2.5,"slam transfers attacker from JumpControl to Combat gravity")
                check(hit.post_contact_motion.any(func(q):return float(q.y)>float(hit.contact_state.attacker_y) and float(q.vy)>float(hit.contact_state.attacker_vy) and int(q.jump_state)==0),"slam resumes on the existing forced-flight integrator after hitstop")
            ground_hits.append({"slot":slot,"action":name,"start":hit.start_tick,"contact":hit.contact,"hp":w.actors[1-slot].hp,"contact_state":hit.contact_state,"post_contact_motion":hit.post_contact_motion})
            replay(hit,[0,5,hit.start_tick,mini(81,hit.start_tick+1),mini(81,int(hit.contact.tick)+1)],name+" free jump grounded replay")

            var blocked:Dictionary=trace(slot,edge,hit.start_tick,false,true,26.)
            check(blocked.started and not blocked.contact.is_empty() and blocked.contact.result=="block",name+" actual grounded block")
            if not blocked.contact.is_empty():check(blocked.world.actors[1-slot].hp==100,name+" block prevents damage")

            var missed:Dictionary=trace(slot,edge,hit.start_tick,false,false,120.)
            check(missed.started and not missed.contact.is_empty() and missed.contact.result=="miss",name+" real marker miss")
            if not missed.contact.is_empty():check(missed.world.actors[1-slot].hp==100,name+" miss prevents damage")

            var close_start:int=46 if edge==ControlMap.HEAVY else 47
            var close:Dictionary=trace(slot,edge,close_start,false,false,18.)
            check(not close.contact.is_empty() and close.contact.result=="hit" and float(close.contact.distance)<=Feel.RADIUS,"%s close grounded hit keeps original marker radius"%name)
            close_ground_hits.append({"slot":slot,"action":name,"distance":float(close.contact.get("distance",999.))})

            var minimum:Dictionary=trace(slot,edge,close_start,false,false,14.)
            var expected_result:String="miss" if edge==ControlMap.HEAVY else "hit"
            var expected_hp:int=100 if expected_result=="miss" else 100-int(minimum.world.rule_for(name).damage)
            check(not minimum.contact.is_empty() and minimum.contact.result==expected_result,name+" minimum-gap authored geometry classification")
            check(minimum.world.actors[1-slot].hp==expected_hp,name+" minimum-gap damage matches actual contact")
            minimum_gap.append({"slot":slot,"action":name,"contact":minimum.contact,"hp":minimum.world.actors[1-slot].hp})

        var air_hit:Dictionary=find_hit(0,edge,true)
        check(not air_hit.is_empty(),name+" real hit on airborne target")
        if not air_hit.is_empty():
            check(air_hit.started and air_hit.flight_at_start and air_hit.target_air_at_start,name+" airborne target path")
            check(air_hit.world.actors[1].hp==100-int(air_hit.world.rule_for(name).damage),name+" airborne target damage")
            airborne_hits.append({"action":name,"start":air_hit.start_tick,"contact":air_hit.contact})
            replay(air_hit,[0,5,air_hit.start_tick,int(air_hit.contact.tick),mini(81,int(air_hit.contact.tick)+1)],name+" air-to-air replay")

        # The move must also be accepted at all three phases. At the apex a
        # real miss is valid; no synthetic contact or enlarged radius is used.
        for phase in [{"name":"rise","tick":8},{"name":"apex","tick":28},{"name":"descent","tick":44}]:
            var phase_trace:Dictionary=trace(0,edge,int(phase.tick),false,false,26.)
            check(phase_trace.started and phase_trace.flight_at_start,name+" starts on "+str(phase.name))
            check(not phase_trace.contact.is_empty(),name+" resolves its authored marker on "+str(phase.name))

    var pulse_parry:Dictionary=trace(0,ControlMap.SKILL,47,false,false,26.,0,49)
    check(not pulse_parry.contact.is_empty() and pulse_parry.contact.result=="parry","air_pulse uses inherited parry window")
    check(pulse_parry.world.parries.size()==1 and int(pulse_parry.contact_state.attacker_stun)>=19 and int(pulse_parry.contact_state.target_hp)==100,"air_pulse parry punishes attacker without damage")

    var pulse_evade:Dictionary=pulse_evade_trace()
    check(not pulse_evade.contact.is_empty() and pulse_evade.contact.result=="evade","air_pulse respects real airborne escape window")
    check(pulse_evade.world.evades.size()==1 and int(pulse_evade.contact_state.target_hp)==92 and int(pulse_evade.contact_state.target_evade_left)>0 and bool(pulse_evade.contact_state.target_airborne),"air_pulse evade prevents a second damage step")
    replay(pulse_parry,[0,47,49,int(pulse_parry.contact.tick),mini(81,int(pulse_parry.contact.tick)+1)],"air pulse parry replay")
    replay(pulse_evade,[0,5,14,19,int(pulse_evade.contact.tick),mini(81,int(pulse_evade.contact.tick)+1)],"air pulse evade replay")

    # Existing air link topology remains hit-confirmed: air_cross -> slam.
    var combo=make_world(26.)
    var combo_starts:Array=[]
    var combo_contact:Dictionary={}
    for t in 70:
        var a:Dictionary={}
        var b:Dictionary={}
        if t==0:a.edge=256;b.edge=256
        if t==14:a.edge=ControlMap.LIGHT
        if not combo_contact.is_empty() and t==int(combo_contact.tick)+1:a.edge=ControlMap.HEAVY
        combo.step(a,b)
        if not combo.contacts.is_empty() and combo_contact.is_empty():combo_contact=combo.contacts[0].duplicate(true)
    for s in combo.starts:
        if int(s[1])==0:combo_starts.append(str(s[2]))
    check(combo_starts.has("air_cross") and combo_starts.has("slam"),"hit-confirmed air link survives")

    # Compare the exact same free-jump attack with a grounded vs airborne
    # target. Only the grounded-target FK overlay should differ, once.
    var aimed=aim_pose(false)
    var un_aimed=aim_pose(true)
    var shoulder_delta:float=wrapf(float(aimed.players[0].final_pose.angles.shoulder_far)-float(un_aimed.players[0].final_pose.angles.shoulder_far),-180.,180.)
    var elbow_delta:float=wrapf(float(aimed.players[0].final_pose.angles.elbow_far)-float(un_aimed.players[0].final_pose.angles.elbow_far),-180.,180.)
    ground_aim={"shoulder":shoulder_delta,"elbow":elbow_delta}
    check(absf(shoulder_delta-Feel.AIR_GROUND_SHOULDER_AIM)<.001 and absf(elbow_delta-Feel.AIR_GROUND_ELBOW_AIM)<.001,"grounded-target air aim is applied once, not accumulated")

    # Preserve the authored M jab's sprint-entry trajectory. The authored
    # clip is identical; only the live pre-action sprint pose may seed its
    # adaptive transition, and the real marker must still resolve once.
    var m_sprint=make_m_world(52.)
    var m_idle=make_m_world(52.)
    var m_states:Array=[]
    var m_commands:Array=[]
    var m_events:Array=[]
    for _t in 25:
        var command:Dictionary={"forward":true,"sprint":true}
        m_states.append(m_sprint.save())
        m_commands.append([command,{}])
        m_sprint.step(command,{})
        m_events.append(m_sprint.events.duplicate(true))
    var sprint_entry:Dictionary=m_sprint.players[0].pose.duplicate(true)
    var sprint_root:float=m_sprint.root_x(0)
    var m_transition_difference:float=0.
    var m_transition_max_step:float=0.
    var previous_m_pose:Dictionary=sprint_entry.duplicate(true)
    var action_previous:Dictionary={}
    var action_sprint:bool=false
    var action_walk_sprint:bool=true
    var action_root_snap:float=INF
    var action_name:String=""
    for t in 28:
        var command:Dictionary={"forward":true,"sprint":true,"edge":ControlMap.LIGHT} if t==0 else {}
        m_states.append(m_sprint.save())
        m_commands.append([command.duplicate(true),{}])
        m_sprint.step(command,{})
        m_events.append(m_sprint.events.duplicate(true))
        if t==0:
            m_idle.step({"edge":ControlMap.LIGHT},{})
            action_previous=m_sprint.players[0].previous.duplicate(true)
            action_sprint=m_sprint.sprints[0]
            action_walk_sprint=m_sprint.walkers[0].sprint_active
            action_root_snap=absf(m_sprint.root_x(0)-sprint_root)
            action_name=str(m_sprint.actors[0].action)
        else:m_idle.step({}, {})
        if t<8:
            for channel in ["chest","head","shoulder_near","elbow_near","shoulder_far","elbow_far"]:
                m_transition_difference=maxf(m_transition_difference,absf(wrapf(float(m_sprint.players[0].pose.angles[channel])-float(m_idle.players[0].pose.angles[channel]),-180.,180.)))
                m_transition_max_step=maxf(m_transition_max_step,absf(wrapf(float(m_sprint.players[0].pose.angles[channel])-float(previous_m_pose.angles[channel]),-180.,180.)))
            previous_m_pose=m_sprint.players[0].pose.duplicate(true)
    var m_final:PackedByteArray=m_sprint.save()
    check(m_sprint.authored_signature==m_idle.authored_signature and not m_sprint.authored_signature.is_empty(),"same M jab authoring asset retained")
    check(action_name=="jab" and action_previous==sprint_entry,"sprint pose seeds the authored M jab transition")
    check(not action_walk_sprint and action_root_snap<.001,"M jab takes motion ownership without root snap")
    check(action_sprint,"M jab retains the sprint input modifier at entry")
    check(m_transition_difference>1.,"M jab trajectory differs from idle through the sprint-seeded transition")
    check(m_transition_max_step<=20.,"sprint-seeded M jab entry avoids an excessive per-tick pose jump")
    var m_contact:Dictionary={}
    for ev in m_sprint.contacts:
        if ev.attack=="jab":m_contact=ev
    check(not m_contact.is_empty() and m_contact.result=="hit" and m_sprint.actors[1].hp==92,"sprint-entered M jab keeps its real authored contact")
    check(m_sprint.actors[0].remaining-m_idle.actors[0].remaining==m_sprint.frozen_ticks and m_sprint.frozen_ticks==3,"authored M jab timing changes only by its original hitstop, not generic recovery scaling")
    var m_replay={"states":m_states,"commands":m_commands,"events":m_events,"final":m_final}
    replay_m(m_replay,[0,23,24,25,26,int(m_contact.tick),mini(53,int(m_contact.tick)+1)],"sprint-seeded M jab replay")

    # An opposing air hit interrupts a free jump and a newly entered air move
    # before its own marker. JumpControl hands off to Combat without a snap.
    var interrupted=make_world(26.)
    var enemy_start:int=14
    var air_start:int=19
    var handoff:Dictionary={}
    var interrupt_states:Array=[]
    var interrupt_commands:Array=[]
    var interrupt_events:Array=[]
    for t in 75:
        var a:Dictionary={}
        var b:Dictionary={}
        if t==0:a.edge=256;b.edge=256
        if t==enemy_start:b.edge=ControlMap.LIGHT
        if t==air_start:a.edge=ControlMap.LIGHT
        var expected_y:float=0.
        var expected_vy:float=0.
        if t==air_start:
            var j=interrupted.jumps[0]
            var next_age:int=int(j.age)+1
            var u:float=float(next_age)/float(j.flight_ticks)
            expected_y=-float(j.height)*4.*u*(1.-u)
            expected_vy=expected_y-float(interrupted.actors[0].y)
        interrupt_states.append(interrupted.save())
        interrupt_commands.append([a.duplicate(true),b.duplicate(true)])
        interrupted.step(a,b)
        interrupt_events.append(interrupted.events.duplicate(true))
        if t==air_start:
            handoff={"expected_y":expected_y,"expected_vy":expected_vy,"y":float(interrupted.actors[0].y),"vy":float(interrupted.actors[0].vy),"jump_state":int(interrupted.jumps[0].state),"stun":int(interrupted.actors[0].stun),"freeze":int(interrupted.freeze),"action_started":interrupted.starts.any(func(s):return int(s[0])==air_start and int(s[1])==0 and str(s[2])=="air_cross")}
        elif t>air_start and t<=air_start+3 and not handoff.is_empty():
            handoff["freeze_hold_%d"%(t-air_start)]=absf(float(interrupted.actors[0].y)-float(handoff.y))<.000001 and absf(float(interrupted.actors[0].vy)-float(handoff.vy))<.000001
    check(interrupted.contacts.any(func(e):return e.attacker==1 and e.attack=="air_cross" and e.result=="hit"),"real opponent air hit interrupts free jump")
    check(not interrupted.contacts.any(func(e):return e.attacker==0 and e.attack=="air_cross"),"interrupted air marker is absent")
    check(bool(handoff.get("action_started",false)),"air action enters before the opponent hit")
    check(int(handoff.get("jump_state",-1))==0 and int(handoff.get("stun",0))>0 and absf(float(handoff.get("y",999.))-float(handoff.get("expected_y",-999.)))<.00001 and absf(float(handoff.get("vy",999.))-float(handoff.get("expected_vy",-999.)))<.00001,"interruption transfers exact airborne position/velocity to Combat")
    check(bool(handoff.get("freeze_hold_1",false)) and bool(handoff.get("freeze_hold_2",false)) and bool(handoff.get("freeze_hold_3",false)),"hitstop preserves interrupted flight handoff")
    replay({"states":interrupt_states,"commands":interrupt_commands,"events":interrupt_events,"final":interrupted.save()},[0,13,14,18,19,20,22],"free jump interruption replay")

    # Two simultaneous free-jump markers are both collected before the one
    # resolver mutates either actor: a genuine trade remains possible.
    var trade=make_world(26.)
    var trade_states:Array=[]
    var trade_commands:Array=[]
    var trade_events:Array=[]
    for t in 42:
        var a:Dictionary={}
        var b:Dictionary={}
        if t==0:a.edge=256;b.edge=256
        if t==14:a.edge=ControlMap.LIGHT;b.edge=ControlMap.LIGHT
        trade_states.append(trade.save())
        trade_commands.append([a.duplicate(true),b.duplicate(true)])
        trade.step(a,b)
        trade_events.append(trade.events.duplicate(true))
    check(trade.contacts.size()==2 and trade.contacts.all(func(e):return e.result=="hit"),"simultaneous air trade uses pending-first Combat")
    check(trade.actors[0].hp==92 and trade.actors[1].hp==92,"trade applies both real damages")
    replay({"states":trade_states,"commands":trade_commands,"events":trade_events,"final":trade.save()},[0,13,14,15,18,20],"simultaneous air trade replay")

    # The same physical attack edge maps to the ground action while sprint is
    # held; sprint and the attack modifier are now independent fields.
    var sprint=make_world(80.)
    sprint.step({"forward":true,"sprint":true,"edge":ControlMap.LIGHT},{})
    check(sprint.actors[0].action=="jab" and sprint.sprints[0],"sprint+Light remains a normal jab")
    var modified=make_world(80.)
    modified.step({"forward":true,"sprint":true,"modifier":true,"edge":ControlMap.LIGHT},{})
    check(modified.actors[0].action=="launch" and modified.sprints[0],"dedicated modifier selects the alternate move")

    report={"ground_hits":ground_hits,"close_ground_hits":close_ground_hits,"minimum_gap":minimum_gap,"ground_aim":ground_aim,"m_jab":{"transition_difference":m_transition_difference,"transition_max_step":m_transition_max_step,"remaining_sprint":m_sprint.actors[0].remaining,"remaining_idle":m_idle.actors[0].remaining,"hitstop_ticks":m_sprint.frozen_ticks,"contact":m_contact,"hp":m_sprint.actors[1].hp},"airborne_hits":airborne_hits,"air_combo":combo_starts,"pulse_parry":{"contact":pulse_parry.contact,"state":pulse_parry.contact_state,"parries":pulse_parry.world.parries},"pulse_evade":{"contact":pulse_evade.contact,"state":pulse_evade.contact_state,"escapes":pulse_evade.world.escapes,"evades":pulse_evade.world.evades},"trade":trade.contacts,"interrupt_contacts":interrupted.contacts,"interrupt_handoff":handoff,"failures":failures}
    print("UNIFIED_AIR_FEEL ",JSON.stringify(report))
    quit(0 if failures.is_empty() else 1)
