extends "res://lab/unified_010/world.gd"
## 0.10b: the original T WalkControl and JumpControl own neutral input
## and controlled flight. Combat still owns x/y, pushbox, hits and stun.
## The adapter publishes their actual solved local pose to the existing rig
## BEFORE the inherited collector runs. No second movement or contact engine.
const Walk=preload("res://lab/walk_control.gd")
const Jump=preload("res://lab/jump_control.gd")
const Snapshot=preload("res://lab/unified_motion/workshop_snapshot.gd")
const Profile=preload("res://lab/fighter_profile.gd")
const KickClip=preload("res://lab/unified_motion/workshop_attack_clip.gd")
const KickTuning=preload("res://lab/attack_tuning.gd")
const KickPolicy=preload("res://lab/combat_study_002/policy.gd")
const KickSkills=preload("res://lab/combat_study_003/skills.gd")
const ComboClip=preload("res://lab/unified_motion/workshop_combo_clip.gd")
const TrainingPunch=preload("res://lab/training_punch.gd")
var training_docs:Dictionary={}
var training_signature:String=""
var training_fallbacks:Dictionary={}
var kick_settings:Array=[KickTuning.defaults(false),KickTuning.defaults(true)]
var kick_active:Array=[{},{}]
var kick_old_hips:Array=[]
var kick_old_centers:Array=[]
var strike_old_proximals:Array=[]
const CONTROLLED_AIR_MOVES=["air_cross","slam","air_pulse"]
const AIR_GROUND_SHOULDER_AIM:float=30.
const AIR_GROUND_ELBOW_AIM:float=15.
const ATTACK_BUFFER:int=18
const GROUND_RECOVERY_ACTIONS=["jab","cross","kick"]
const HIT_RECOVERY_SCALE:float=.70
const BLOCK_RECOVERY_SCALE:float=.84
const MIN_HIT_LINK_TICKS:int=6
const MIN_BLOCK_RECOVERY_TICKS:int=4
var air_overlay:Array=["",""]
var walkers:Array=[]
var jumps:Array=[]
var origins:Array=[]
var owned:Array=[true,true]
var eligible:Array=[false,false]
var inputs:Array=[0,0]
var sprints:Array=[false,false]
var queued:Array=[false,false]
var held_jump:Array=[false,false]
var settings:Dictionary=Jump.DEFAULTS.duplicate(true)
var workshop_enabled:bool=true

func _init(gap:float=52.,stop_enabled:bool=true,policy:int=2,abilities:bool=true,variant:int=1,document:Dictionary={},knockdown:bool=true,jump_settings:Dictionary={},profiles:Array=[{},{}],workshop:bool=true):
    super(gap,stop_enabled,policy,abilities,variant,document,knockdown)
    workshop_enabled=workshop
    configure_workshop(jump_settings)
    var loadout:Dictionary=TrainingPunch.loadout()
    var fallbacks:Dictionary={}
    # M/T may accept a marker on the first/last sample, which cannot be
    # represented by C's one-marker action calendar. Keep the valid slots
    # and report the incompatible slot instead of disabling the entire set.
    for stage in range(1,4):
        var problem:String=ComboClip.problem(loadout[stage])
        if not problem.is_empty():
            fallbacks[stage]=problem
            loadout[stage]=TrainingPunch.default_doc(TrainingPunch.IDS[stage-1])
    var configured:bool=configure_training(loadout)
    assert(configured)
    training_fallbacks=fallbacks
    for i in 2:
        var w=Walk.new({},profiles[i])
        w.travel_limit=245.
        w.step(0) # same initial tick as Training.new()
        walkers.append(w)
        jumps.append(Jump.new())
        origins.append(root_x(i))
        if workshop_enabled:publish_pose(i)
        for kind in ["workshop_k","workshop_l"]:
            bank[kind+"_"+str(i)]=bank.kick.duplicate(true)
        for stage in range(1,4):
            bank["workshop_combo_%d_%d"%[stage,i]]={"frames":[{}],"roots":[[0.,0.]],"feet":[{}],"markers":{},"loop":false}

func configure_training(docs:Dictionary)->bool:
    # No mid-action mutation of an immutable authoring revision.
    if not kick_active[0].is_empty() or not kick_active[1].is_empty():return false
    for stage in range(1,4):
        if not docs.has(stage) or not ComboClip.problem(docs[stage]).is_empty():return false
    training_docs=docs.duplicate(true)
    training_signature=JSON.stringify(training_docs,"",true,true).sha256_text()
    training_fallbacks={}
    return true

func configure_workshop_attacks(value:Array)->void:
    if value.size()==2:kick_settings=[KickTuning.normalize(value[0],false),KickTuning.normalize(value[1],true)]

func is_workshop_kick(action:String)->bool:
    return action.begins_with("workshop_k_") or action.begins_with("workshop_l_")

func combo_stage(action:String)->int:
    if not action.begins_with("workshop_combo_"):return 0
    var pieces:PackedStringArray=action.split("_")
    if pieces.size()!=4 or not pieces[2] in ["1","2","3"] or not pieces[3] in ["0","1"]:return 0
    return int(pieces[2])

func is_workshop_attack(action:String)->bool:
    return is_workshop_kick(action) or combo_stage(action)>0

func normalized_kick(action:String)->String:
    var stage:int=combo_stage(action)
    if stage>0:return ["jab","cross","kick"][stage-1]
    return "kick" if is_workshop_kick(action) else action

func normalize(slot:int,cmd:Dictionary)->Dictionary:
    if workshop_enabled:
        var edge:int=int(cmd.get("edge",0))
        var name:String=str(cmd.get("action",""))
        if edge in [16384,32768,65536] or name in ["workshop_combo_1","workshop_combo_2","workshop_combo_3"]:
            var c:Dictionary=cmd.duplicate(true)
            c.erase("edge")
            var stage:int=[16384,32768,65536].find(edge)+1 if edge in [16384,32768,65536] else int(name.right(1))
            c.action="workshop_combo_%d_%d"%[stage,slot]
            return super.normalize(slot,c)
        if edge in [1024,2048] or name in ["workshop_k","workshop_l"]:
            var c:Dictionary=cmd.duplicate(true)
            c.erase("edge")
            c.action=("workshop_l" if edge==2048 or name=="workshop_l" else "workshop_k")+"_"+str(slot)
            return super.normalize(slot,c)
    return super.normalize(slot,cmd)

func rule_for(action:String)->Dictionary:
    if combo_stage(action)>0:return super.rule_for(normalized_kick(action)) if workshop_enabled and not training_docs.is_empty() else {}
    if is_workshop_kick(action):return super.rule_for("kick") if workshop_enabled else {}
    return super.rule_for(action)

func capture(slot:int,cmd:Dictionary)->void:
    var action:String=str(cmd.get("action",""))
    var frozen:bool=freeze>0
    # Preserve the remaining attack-buffer window across each frozen tick.
    # Extend before Combat.capture performs its expiry check.
    if frozen and action.is_empty() and not str(actors[slot].buffer).is_empty():
        actors[slot].expires+=1
    super.capture(slot,cmd)
    if not action.is_empty() and not rule_for(action).is_empty():
        # A slightly longer command window lets the next deliberate press
        # survive startup/hitstop without changing parry/escape timing.
        actors[slot].expires=tick+ATTACK_BUFFER+(1 if frozen else 0)

func outcome(ev:Dictionary,target_stun:int)->void:
    super.outcome(ev,target_stun)
    if not workshop_enabled or not ev.attack in GROUND_RECOVERY_ACTIONS:return
    # An M-authored jab owns its complete source timing. Do not retime it here.
    if ev.attack=="jab" and not authored_signature.is_empty():return
    if ev.result not in ["hit","block"]:return # a whiff keeps its punishable recovery
    var source:Dictionary=actors[ev.attacker]
    if source.action!=ev.attack:return
    var left:int=int(source.remaining)
    if ev.result=="hit" and left>MIN_HIT_LINK_TICKS:
        source.remaining=maxi(MIN_HIT_LINK_TICKS,ceili(float(left)*HIT_RECOVERY_SCALE))
    elif ev.result=="block" and left>MIN_BLOCK_RECOVERY_TICKS:
        source.remaining=maxi(MIN_BLOCK_RECOVERY_TICKS,ceili(float(left)*BLOCK_RECOVERY_SCALE))

func after_resolve(ev:Dictionary)->void:
    super.after_resolve(ev)
    if ev.result!="hit" or ev.attack!="slam" or not owns_controlled_flight(ev.attacker):return
    # A successful slam ends player-owned JumpControl. The existing Combat
    # gravity now consumes the authored downward impulse from 004; do not let
    # the next JumpControl step overwrite it with the remaining jump arc.
    interrupted(int(ev.attacker))
    actors[ev.attacker].vy=maxf(float(actors[ev.attacker].vy),2.5)

func can_cancel(slot:int)->bool:
    var s:Dictionary=actors[slot]
    if not is_workshop_attack(s.action) and not is_workshop_attack(s.buffer):return super.can_cancel(slot)
    var used:Array=[]
    for item in s.used:used.append(normalized_kick(item))
    var a:String=normalized_kick(s.action)
    var b:String=normalized_kick(s.buffer)
    if KickSkills.EXTRA.has(a) or KickSkills.EXTRA.has(b):
        return KickSkills.permits(mode,a,b,s.result,used,s.remaining,players[slot].age,s.marker)
    return KickPolicy.permits(mode,a,b,s.result,used,s.remaining,players[slot].age,s.marker)

func started(slot:int,previous_action:String,next:String,cancelled:bool,old_remaining:int)->void:
    super.started(slot,previous_action,next,cancelled,old_remaining)
    kick_active[slot]={}
    if not is_workshop_attack(next):return
    var w=walkers[slot]
    w.x=(root_x(slot)-float(origins[slot]))*facing(slot)
    if not owned[slot]:
        var p=players[slot]
        w.pose=p.final_pose.duplicate(true)
        w.previous_pose=p.previous.duplicate(true)
        w.paths=p.paths.duplicate(true)
        w.rig.evaluate(w.pose)
        w.suspend_motion()
        w.capture_transition()
    # Bounded arena approach, original entry and authored support trajectory.
    var stage:int=combo_stage(next)
    var clip
    var baked:bool
    if stage>0:
        clip=ComboClip.new()
        baked=clip.bake(w,training_docs[stage],w.x+approach_budget)
    else:
        clip=KickClip.new()
        var roundhouse:bool=next.begins_with("workshop_l_")
        baked=clip.bake(w,kick_settings[int(roundhouse)],roundhouse,w.x+approach_budget)
    assert(baked)
    if not baked:return
    # The immutable clip already captured incoming velocity. Do not let the
    # live walk motor or its run-depth layer remain active during the strike.
    w.suspend_motion()
    var timeline:Dictionary={"frames":[],"roots":[],"feet":[],"markers":{},"loop":false}
    # Source frame zero is entry; first simulated step is sample one.
    for age in range(1,clip.frames.size()):
        timeline.frames.append({})
        timeline.roots.append([0.,0.])
        timeline.feet.append({})
    timeline.markers[clip.marker-1]=[{"kind":"strike","anchor":clip.anchor}]
    bank[next]=timeline
    actors[slot].remaining=timeline.frames.size()
    kick_active[slot]={"id":next,"frames":clip.frames,"marker":clip.marker,"anchor":clip.anchor,"final":clip.final_state,"age":0,"root":0.}
    owned[slot]=false
    queued[slot]=false

func configure_workshop(value:Dictionary)->void:
    var validated=Jump.new()
    validated.configure(value)
    settings={"height_scale":validated.height_scale,"flight_seconds":float(validated.flight_ticks)/60.,"power_scale":validated.power_scale,"tuck_scale":validated.tuck_scale,"second_height_scale":validated.second_height_scale,"second_speed_scale":validated.second_speed_scale,"second_power_scale":validated.second_power_scale}

func owns_controlled_flight(slot:int)->bool:
    return workshop_enabled and jumps.size()==2 and jumps[slot].state!=0

func can_start(slot:int,action:String)->bool:
    if owns_controlled_flight(slot):
        return jumps[slot].state==2 and airborne(slot) and action in CONTROLLED_AIR_MOVES and not actors[slot].air_used.has(action)
    if is_workshop_attack(action):
        return workshop_enabled and action.ends_with("_"+str(slot)) and not airborne(slot) and not uses_down_geometry(slot)
    return super.can_start(slot,action)

func step(left:Dictionary,right:Dictionary)->void:
    if not workshop_enabled:
        super.step(left,right)
        return
    kick_old_hips=[point(0,"hips"),point(1,"hips")]
    kick_old_centers=[center(0),center(1)]
    strike_old_proximals=[]
    for i in 2:
        strike_old_proximals.append({
            "shoulder_near":point(i,"shoulder_near"),
            "shoulder_far":point(i,"shoulder_far"),
            "thigh_near":point(i,"thigh_near"),
            "thigh_far":point(i,"thigh_far")
        })
    var commands:Array=[left.duplicate(true),right.duplicate(true)]
    eligible=[false,false]
    air_overlay=["",""]
    for i in 2:
        var c:Dictionary=commands[i]
        inputs[i]=int(bool(c.get("forward",false)))-int(bool(c.get("back",false)))
        sprints[i]=bool(c.get("sprint",c.get("modifier",false)))
        var raw:int=int(c.get("edge",0))
        var named:bool=bool(c.get("jump",false))
        var edge:bool=(named and not held_jump[i]) or (raw&256)!=0
        held_jump[i]=named
        if named or (raw&256)!=0:
            c.erase("jump")
            c.erase("action")
            c.edge=0
        var s:Dictionary=actors[i]
        var j=jumps[i]
        if edge and not bool(c.get("guard",false)) and s.stun==0 and s.remaining==0 and not s.interrupt and (not airborne(i) or j.can_second()):
            queued[i]=true
    super.step(commands[0],commands[1])
    for i in 2:
        if not kick_active[i].is_empty() and actors[i].remaining==0:
            kick_active[i]={}

func motion_command(slot:int,action:String,command:Dictionary)->Dictionary:
    command=super.motion_command(slot,action,command)
    if not workshop_enabled:return command
    if is_workshop_attack(action):
        command.speed=0.
        command.travel_limit=0.
        retreat_steps[slot]=0.
        eligible[slot]=false
        return command
    var s:Dictionary=actors[slot]
    if owns_controlled_flight(slot) and jumps[slot].state==2 and action in CONTROLLED_AIR_MOVES and s.stun==0:
        # The original Jump owns its arc and support. Existing Combat air
        # attack provides only the upper-body authored layer and one marker.
        air_overlay[slot]=action
        eligible[slot]=true
        walkers[slot].x=(root_x(slot)-float(origins[slot]))*facing(slot)
        command.speed=0.
        command.travel_limit=0.
        retreat_steps[slot]=0.
        return command
    var free:bool=action.is_empty() and s.remaining==0 and s.stun==0 and not command.has("action") and float(s.push_v)==0. and not uses_down_geometry(slot) and (not airborne(slot) or owns_controlled_flight(slot))
    eligible[slot]=free
    if not free:
        if owned[slot]:
            walkers[slot].suspend_motion()
            owned[slot]=false
        queued[slot]=false
        return command
    var w=walkers[slot]
    var j=jumps[slot]
    # Rebase the T controller to the actual last combat pose after action/
    # reaction. This never teleports actor x; only the controller's local
    # support coordinates are synchronized to the one arena position.
    w.x=(root_x(slot)-float(origins[slot]))*facing(slot)
    if not owned[slot]:
        var p=players[slot]
        w.pose=p.final_pose.duplicate(true)
        w.previous_pose=p.previous.duplicate(true)
        w.paths=p.paths.duplicate(true)
        w.rig.evaluate(w.pose)
        w.suspend_motion()
        w.direction=0
        w.capture_transition()
        owned[slot]=true
    if queued[slot]:
        queued[slot]=false
        if not s.guard:
            if j.state==0:
                j.configure(settings)
                if j.start(w,inputs[slot]):
                    s.air_used=[]
                    jump_log.append([tick,slot,"first",root_x(slot),j.launch_vx*facing(slot)/60.])
            elif j.try_second(w,inputs[slot]):
                jump_log.append([tick,slot,"second",root_x(slot),j.vx*facing(slot)/60.])
    # Neutral Hybrid gait and old retreat must NOT move this fighter.
    command.speed=0.
    command.travel_limit=0.
    retreat_steps[slot]=0.
    return command

func advance_positions()->void:
    super.advance_positions()
    if not workshop_enabled:return
    # Shared pre-motion budget: both neutral motors may approach the same
    # pushbox without running in place at their original sprint velocity.
    # The inherited symmetric pushbox remains the final safety constraint.
    var neutral_approach:float=maxf(0.,(root_x(1)-root_x(0)-PUSH_GAP)*.5)
    for i in 2:
        if not kick_active[i].is_empty():
            var k:Dictionary=kick_active[i]
            var p=players[i]
            var w=walkers[i]
            var age:int=clampi(p.age,1,k.frames.size()-1)
            var sample:Dictionary=k.frames[age]
            actors[i].x=float(actors[i].x)+(float(sample.root_delta)-float(k.root))*facing(i)
            k.age=age
            k.root=sample.root_delta
            w.previous_pose=w.pose.duplicate(true)
            w.pose=sample.pose.duplicate(true)
            w.paths=sample.paths.duplicate(true)
            w.support_load=sample.support_load.duplicate()
            w.rig.evaluate(w.pose)
            if age==k.frames.size()-1:
                var restored:bool=Snapshot.restore(w,jumps[i],k.final)
                assert(restored)
                owned[i]=true
            publish_pose(i)
            continue
        if not eligible[i]:continue
        var w=walkers[i]
        var j=jumps[i]
        var s:Dictionary=actors[i]
        var old_x:float=w.x
        var old_y:float=s.y
        var attack:String=air_overlay[i]
        # `pose` is the kernel's unlayered authored action pose. `final_pose`
        # may contain the previous tick's presentation overlay, so using it
        # here would accumulate the grounded-target aim offset every frame.
        var upper:Dictionary=players[i].pose.angles.duplicate(true) if not attack.is_empty() else {}
        if not attack.is_empty() and not airborne(1-i) and not uses_down_geometry(1-i):
            # The source air strike points horizontally. Against a grounded
            # target, add a small authored-channel aim-down bias to the same
            # hand marker; lower-body JumpControl, marker, radius and resolver
            # remain unchanged. Air-to-air keeps the original silhouette.
            upper.shoulder_far+=AIR_GROUND_SHOULDER_AIM
            upper.elbow_far+=AIR_GROUND_ELBOW_AIM
        var was_air:bool=j.state==2 and j.altitude>0.
        var command:int=0 if s.guard else inputs[i]
        if j.state!=0:j.step(w,command)
        else:w.step(command,sprints[i] and not s.guard,old_x+neutral_approach)
        s.x=float(s.x)+(w.x-old_x)*facing(i)
        s.y=-j.altitude
        s.vy=float(s.y)-old_y if j.state==2 else 0.
        if was_air and j.state==0:
            landings.append([tick,i])
            s.air_used=[]
            if not attack.is_empty():
                s.action=""
                s.remaining=0
                s.buffer=""
                players[i].action=""
                completed(i)
        publish_pose(i)
        if not attack.is_empty() and j.state==2:
            var p=players[i]
            var length:int=bank[attack].frames.size()
            var age:int=p.age-1
            var weight:float=smoothstep(0.,3.,float(age))*(1.-smoothstep(float(length-4),float(length-1),float(age)))
            for channel in CHANNELS:
                var base:float=p.final_pose.angles[channel]
                p.final_pose.angles[channel]=base+wrapf(float(upper[channel])-base,-180.,180.)*weight
            p.rig.evaluate(p.final_pose)
            p.anchors=p.world_anchors()

func publish_pose(slot:int)->void:
    var w=walkers[slot]
    var p=players[slot]
    p.previous=w.previous_pose.duplicate(true) if not w.previous_pose.is_empty() else w.pose.duplicate(true)
    p.pose=w.pose.duplicate(true)
    p.final_pose=w.pose.duplicate(true)
    p.paths=w.paths.duplicate(true)
    p.rig.evaluate(p.final_pose)
    p.anchors=p.world_anchors()
    p.style=clampf((absf(w.ground_speed)/60.-1.)/.85,0.,1.) if w.sprint_active and w.direction>0 else 0.

func tip(slot:int,id:String)->Vector2:
    if kick_active.size()==2 and not kick_active[slot].is_empty() and not uses_down_geometry(slot):
        var k:Dictionary=kick_active[slot]
        if id==k.anchor:
            var q:Vector2=k.frames[k.age].tip
            return Vector2(root_x(slot)+q.x*facing(slot),q.y+float(actors[slot].y))
    return super.tip(slot,id)

func authored_limb_contact(ev:Dictionary,a:Vector2,b:Vector2,blocking:bool,kind:String)->Dictionary:
    # A single authored hand/foot marker can already be beyond the opponent
    # at point-blank spacing. Resolve the actual limb capsule at that same
    # marker tick, using the existing 7-unit hurt radius and Combat resolver.
    # Ability projectiles and Aura Fist retain their own authored geometry.
    var attack:String=str(ev.attack)
    if kind!="strike" or ev.has("entity") or attack in ["avatar_fist","slam"] or attack.begins_with("workshop_combo_3_"):return ev
    if strike_old_proximals.size()!=2 or kick_old_centers.size()!=2:return ev
    var anchor:String=str(ev.get("anchor",""))
    var proximal:String=""
    var region:String=""
    if anchor in ["hand_near","hand_far"]:
        proximal="shoulder_"+anchor.trim_prefix("hand_")
        region="arm"
    elif anchor in ["foot_near","foot_far"]:
        proximal="thigh_"+anchor.trim_prefix("foot_")
        region="leg"
    else:return ev
    var attacker:int=int(ev.attacker)
    var target:int=int(ev.target)
    if (root_x(target)-root_x(attacker))*facing(attacker)<=0.:return ev
    var old_origin:Vector2=Vector2(kick_old_centers[target])
    var new_origin:Vector2=center(target)
    var old_start:Vector2=Vector2(strike_old_proximals[attacker][proximal])-old_origin
    var new_start:Vector2=point(attacker,proximal)-new_origin
    var old_end:Vector2=a
    var new_end:Vector2=b
    var best:float=INF
    var best_point:Vector2=Vector2(ev.get("point",new_origin))
    # Sample the limb between the previous and current resolved pose. This
    # catches a limb crossing the body between frames without enlarging reach.
    for sample in 9:
        var u:float=float(sample)/8.
        var start:Vector2=old_start.lerp(new_start,u)
        var finish:Vector2=old_end.lerp(new_end,u)
        var nearest:Vector2=Geometry2D.get_closest_point_to_segment(Vector2.ZERO,start,finish)
        var distance:float=nearest.length()
        if distance<best:
            best=distance
            best_point=old_origin.lerp(new_origin,u)+nearest
    var limb_radius:float=RADIUS+.5 if region=="leg" else RADIUS
    if best<=limb_radius and best<float(ev.get("distance",INF)):
        ev.distance=best
        ev.point=best_point
        ev.hurt_region=region
        ev.result="block" if blocking else "hit"
    return ev

func marker_event(ev:Dictionary,a:Vector2,b:Vector2,blocking:bool,kind:String)->Dictionary:
    ev=authored_limb_contact(ev,a,b,blocking,kind)
    # K is a low heel strike. The original centre circle models the upper
    # torso; additionally test the actual pelvis (including a fallen pose).
    # Select the closer of the two swept hurt circles, then let the SAME
    # inherited classification/defense/HP resolver handle the one marker.
    var pelvis:bool=false
    if str(ev.attack).begins_with("workshop_k_") and kick_old_hips.size()==2:
        var target:int=ev.target
        var attacker:int=ev.attacker
        var side:String=str(ev.anchor).trim_prefix("foot_")
        var proximal:String="thigh_"+side
        var old_center:Vector2=Vector2(kick_old_hips[target])
        var new_center:Vector2=point(target,"hips")
        var k:Dictionary=kick_active[attacker]
        if not k.is_empty() and strike_old_proximals.size()==2:
            # The low kick can pass the pelvis with its foot tip at point blank.
            # Sweep the same authored lower-leg segment against the pelvis
            # hurt circle, keeping its original five-unit radius.
            var old_torso:Vector2=Vector2(kick_old_centers[target])
            var new_torso:Vector2=center(target)
            var old_start:Vector2=Vector2(strike_old_proximals[attacker][proximal])-old_center
            var new_start:Vector2=point(attacker,proximal)-new_center
            var old_end:Vector2=a+old_torso-old_center
            var new_end:Vector2=b+new_torso-new_center
            var best:float=INF
            var best_point:Vector2=Vector2(ev.get("point",new_center))
            for sample in 9:
                var u:float=float(sample)/8.
                var start:Vector2=old_start.lerp(new_start,u)
                var finish:Vector2=old_end.lerp(new_end,u)
                var nearest:Vector2=Geometry2D.get_closest_point_to_segment(Vector2.ZERO,start,finish)
                var distance:float=nearest.length()
                if distance<best:
                    best=distance
                    best_point=old_center.lerp(new_center,u)+nearest
            if best<=5. and best<float(ev.distance) and (root_x(target)-root_x(attacker))*facing(attacker)>0.:
                ev.distance=best
                ev.point=best_point
                ev.result="block" if blocking else "hit"
                ev.hurt_region="pelvis"
                a=old_end
                b=new_end
                pelvis=true
    ev=super.marker_event(ev,a,b,blocking,kind)
    if pelvis and diagnostic and not samples.is_empty():
        samples[-1].origin=point(ev.target,"hips")
        samples[-1].radius=5.
    return ev

func interrupted(slot:int)->void:
    super.interrupted(slot)
    kick_active[slot]={}
    if not workshop_enabled or jumps.size()!=2:return
    # Existing Combat y/vy retain the last exact controlled-flight
    # position and velocity. Subsequent impulse and gravity are Combat's.
    jumps[slot]=Jump.new()
    walkers[slot].suspend_motion()
    owned[slot]=false
    queued[slot]=false

func save()->PackedByteArray:
    var motion:Array=[]
    for i in 2:motion.append(Snapshot.save(walkers[i],jumps[i],true))
    var timelines:Dictionary={}
    for i in 2:
        for kind in ["workshop_k","workshop_l","workshop_combo_1","workshop_combo_2","workshop_combo_3"]:
            var id:String=kind+"_"+str(i)
            timelines[id]=bank[id]
    return var_to_bytes([112,super.save(),workshop_enabled,settings,origins,owned,queued,held_jump,motion,kick_settings,kick_active,timelines,training_signature])

func restore(bytes:PackedByteArray)->void:
    var s:Array=bytes_to_var(bytes)
    assert(s[0]==112 and s[2]==workshop_enabled and s.size()==13 and s[12]==training_signature)
    for id in s[11]:bank[id]=s[11][id]
    super.restore(s[1])
    settings=s[3]
    origins=s[4]
    owned=s[5]
    queued=s[6]
    held_jump=s[7]
    kick_settings=s[9]
    kick_active=s[10]
    for i in 2:
        var restored:bool=Snapshot.restore(walkers[i],jumps[i],s[8][i])
        assert(restored)
