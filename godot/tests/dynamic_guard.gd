extends SceneTree
const Walk=preload("res://lab/walk_control.gd")
const Motion=preload("res://lab/walk_motion.gd")
const Training=preload("res://lab/training_control.gd")
const Punch=preload("res://lab/training_punch.gd")
const Preview=preload("res://lab/walk_preview.gd")
const Adapt=preload("res://lab/attack_adaptation.gd")
var failures:Array=[]
func check(ok:bool,message:String)->void:
    if not ok and not failures.has(message):failures.append(message)
func _initialize()->void:call_deferred("run")
func run()->void:
    var stance:Dictionary=Motion.default_doc("walk_idle")
    var guard:Dictionary=Motion.breathing_doc(stance)
    var docs:Dictionary={"walk_idle":stance,"walk_breathe":guard,"walk_forward":Motion.default_doc("walk_forward"),"walk_backward":Motion.default_doc("walk_backward")}
    var w=Walk.new(docs)
    check(w.programs.walk_breathe.procedural,"default procedural mode")
    check(w.action_name()=="walk_breathe" and w.idle_ticks==0,"idle starts at initialization")
    var target:Array=Motion.toes(w.rig,w.pose)
    var low:float=1.
    var high:float=0.
    var error:float=0.
    var pose_hashes:Dictionary={}
    for i in 240:
        w.step(0)
        check(w.idle_ticks==i+1,"clock increments exactly once per tick")
        check(w.x==0. and w.direction==0,"no locomotion during idle")
        check(is_equal_approx(float(w.support_load[0])+float(w.support_load[1]),1.),"normalized support")
        low=minf(low,float(w.support_load[0]))
        high=maxf(high,float(w.support_load[0]))
        for side in 2:
            error=maxf(error,Motion.toe(w.rig,w.pose,Motion.SIDES[side]).distance_to(target[side]))
            check(w.paths[side].stance,"toe contact in idle")
        if i%6==0:pose_hashes[JSON.stringify(w.pose)]=true
    check(low<.46 and high>.54 and low>.40 and high<.60,"support alternates between legs")
    check(error<.1,"toe anchors remain fixed")
    check(pose_hashes.size()>15,"idle changes across frames")
    check(is_zero_approx(w.idle_time()),"clock wraps after two full cycles")
    w.step(1)
    check(not w.idle_active and w.idle_ticks==0,"walking interrupts idle")
    for i in 15:w.step(1)
    for i in Walk.STOP_TICKS+3:w.step(0)
    check(w.idle_active and w.idle_ticks==1,"idle restarts after stopping")
    var altered:Dictionary=guard.duplicate(true)
    altered.keys[1].angles.chest+=5.
    check(not Motion.prepare(altered,stance).procedural,"authored editor changes are respected")
    var preview=Preview.new(guard)
    preview.update(.25)
    var expected:Dictionary=Motion.resolve(preview.rig,preview.support,Motion.intent(Motion.prepare(guard,stance),.25,preview.rig))
    check(preview.final_pose==expected,"editor uses same guard sampler")
    var source:Dictionary=Punch.source()
    var attack_docs:Dictionary={}
    for i in 3:attack_docs[i+1]=Punch.default_doc(Punch.IDS[i])
    for start_tick in [0,30,60,90]:
        var f=Training.new(attack_docs)
        for i in start_tick:f.step(0)
        var initial:Dictionary=f.walker.pose.duplicate(true)
        var initial_x:float=f.walker.x
        f.press(1)
        check(f.entry==initial and not f.walker.idle_active,"attack starts from actual idle pose")
        f.press(1)
        f.press(1)
        var landing:Dictionary={}
        var landing_checked:bool=false
        var recovery_changed:bool=false
        var held_through_age_25:bool=false
        var released_on_age_26:bool=false
        for tick in range(1,77):
            f.step(0)
            if f.active!=3:
                if f.age==26:released_on_age_26=true
                continue
            if f.age==25:held_through_age_25=true
            if not landing_checked:
                landing=f.landing.duplicate(true)
                check(not landing.is_empty() and int(landing.start)==14 and int(landing.end)==26,"adaptive landing plan is active")
                landing_checked=true
            if landing.is_empty():continue
            check(f.age==tick-38,"third attack age follows source timeline")
            var original:Dictionary=source.keys[tick].pose
            var mapped_source:Dictionary=Adapt.mapped_channels(original,f.walker.rig,f.binding.swapped,f.binding.legs_swapped)
            if f.age<=int(landing.start):
                if float(f.age)/60.>=float(f.binding.blend_time)-.000001:
                    # Preserve authored FK after entry blending and through
                    # the exact recovery handoff, with the latched role map.
                    for channel in mapped_source.angles:
                        check(absf(float(f.walker.pose.angles[channel])-float(mapped_source.angles[channel]))<.001,"authored source FK before recovery")
                    for axis in 2:
                        check(absf(float(f.walker.pose.root[axis])-float(mapped_source.root[axis]))<.001,"authored source root before recovery")
            elif f.age<=int(landing.end):
                for channel in mapped_source.angles:
                    if absf(float(f.walker.pose.angles[channel])-float(mapped_source.angles[channel]))>.001:recovery_changed=true
                var toes:Array=Motion.toes(f.walker.rig,f.walker.pose)
                check(Vector2(toes[landing.support]).distance_to(landing.support_toe)<.02,"support foot fixed during recovery")
                if f.age==int(landing.end):
                    check(Vector2(toes[landing.kick]).distance_to(landing.landing_toe)<.02,"kick foot reaches landing target")
        if landing.is_empty():continue
        check(recovery_changed,"adaptive landing intentionally replaces authored tail FK")
        check(held_through_age_25 and released_on_age_26,"combo remains locked through age 25 and releases at age 26")
        check(f.active==0 and f.release_tick==26 and f.age==26 and roundi(float(f.docs[3].duration)*60.)==38,"combo releases at landing 12 ticks before authored clip end")
        check(f.strikes==3 and f.last_chain==3,"all three strikes resolve")
        check(f.starts==[1,2,3],"all three original stages")
        var landed:Array=Motion.toes(f.walker.rig,f.walker.pose)
        check((Vector2(landed[landing.support])+Vector2.RIGHT*f.walker.x).distance_to(Vector2(landing.support_toe)+Vector2.RIGHT*initial_x)<.02,"support world coordinate preserved across rebase")
        check((Vector2(landed[landing.kick])+Vector2.RIGHT*f.walker.x).distance_to(Vector2(landing.landing_toe)+Vector2.RIGHT*initial_x)<.02,"landing world coordinate preserved across rebase")
        var end_lead:int=Walk.lead_of(Motion.toes(f.walker.rig,f.walker.pose),f.walker.guard_lead)
        for i in 40:f.step(0)
        check(f.walker.idle_active and f.walker.idle_ticks>0,"idle resumes after combo")
        check(f.walker.guard_lead==end_lead and Walk.lead_of(Motion.toes(f.walker.rig,f.walker.pose),end_lead)==end_lead,"combo end lead preserved")
    print("DYNAMIC_GUARD_LOAD ",low," .. ",high," TOE_ERROR ",error," UNIQUE_POSES ",pose_hashes.size())
    if failures.is_empty():print("DYNAMIC_GUARD_OK")
    else:
        for failure in failures:push_error(failure)
    quit(0 if failures.is_empty() else 1)
