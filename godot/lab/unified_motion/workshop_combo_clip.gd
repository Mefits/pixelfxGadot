extends RefCounted
## T's full-body authored training action, sampled using its real binding,
## preparation and landing functions. The training bag is never evaluated.
## Combat receives exactly one authored strike marker.
const Walk=preload("res://lab/walk_control.gd")
const Jump=preload("res://lab/jump_control.gd")
const Snapshot=preload("res://lab/unified_motion/workshop_snapshot.gd")
const Punch=preload("res://lab/training_punch.gd")
const Adapt=preload("res://lab/attack_adaptation.gd")
const Recovery=preload("res://lab/attack_recovery.gd")
const Motion=preload("res://lab/walk_motion.gd")
const Asset=preload("res://lab/authoring/asset.gd")
var frames:Array=[]
var marker:int=-1
var source_marker:int=-1
var preparation:int=0
var anchor:String=""
var final_state:Dictionary={}

static func problem(d:Dictionary)->String:
    var error:String=Asset.problem(d)
    if not error.is_empty():return error
    if not d.get("training_attack",false):return "T full-body training document required"
    var duration:int=roundi(float(d.duration)*60.)
    var hit:int=ceili(float(d.events[0].t)*60.)
    if hit<1 or hit>=duration:return "Strike must follow entry and precede completion"
    return ""

func bake(source,d:Dictionary,right_limit:float=INF)->bool:
    frames=[]
    marker=-1
    if not problem(d).is_empty():return false
    var w=Walk.new({},source.profile,source.programs)
    w.snapshot_asset_signature=Snapshot.asset_signature(source)
    var j=Jump.new()
    if not Snapshot.restore(w,j,Snapshot.save(source,j,true)):return false
    var origin:float=w.x
    var entry:Dictionary=w.pose.duplicate(true)
    var feet:Array=Motion.toes(w.rig,w.pose)
    w.suspend_motion()
    w.direction=0
    w.idle_active=false
    w.idle_ticks=0
    var binding:Dictionary=Adapt.bind(d,w.rig,entry,w.guard_lead)
    anchor=binding.anchor
    var landing:Dictionary=Recovery.plan(d,w,binding)
    # Forward landing translates the locomotion frame, not the authored
    # skeleton; reject the optional retarget if Combat's arena cannot fit it.
    if not landing.is_empty() and w.x+float(landing.advance)>right_limit:landing={}
    var release_tick:int=roundi(float(d.duration)*60.) if landing.is_empty() else int(landing.end)
    source_marker=ceili(float(binding.events[0].t)*60.)
    preparation=int(binding.prepare_ticks)
    marker=preparation+source_marker
    if marker>=preparation+release_tick:return false
    w.rig.evaluate(w.pose)
    w.guard_lead=binding.lead
    capture(w,origin,"ENTRY")
    for age in range(1,preparation+1):
        w.previous_pose=w.pose
        Punch.apply(w,Punch.pose_intent(Adapt.prepare_pose(w.rig,binding,age),w.rig))
        if age==preparation:w.guard_lead=binding.target_lead
        capture(w,origin,"PREP")
    for age in range(1,release_tick+1):
        var value:Dictionary=Punch.intent(d,minf(float(age)/60.,float(d.duration)),w.rig,feet,entry,binding)
        if not landing.is_empty() and age>int(landing.start):
            value=Punch.pose_intent(Recovery.pose_at(value.pose,w.rig,landing,age),w.rig)
        w.previous_pose=w.pose
        Punch.apply(w,value)
        if age==release_tick:
            if not landing.is_empty():
                w.rebase_landing(float(landing.advance))
                w.previous_pose.root[0]-=float(landing.advance)
            w.capture_transition()
            w.direction=0
        capture(w,origin,"STRIKE" if age==source_marker else ("STARTUP" if age<source_marker else "RECOVERY"))
    final_state=Snapshot.save(w,j,true)
    return true

func capture(w,origin:float,phase:String)->void:
    var tip:Vector2
    if anchor.begins_with("foot_"):
        tip=Motion.toe(w.rig,w.pose,anchor.trim_prefix("foot_"))
    else:
        var wrist:Vector2=w.rig.point(anchor)
        var elbow:Vector2=w.rig.point(anchor.replace("hand_","elbow_"))
        tip=wrist+(wrist-elbow).normalized()*2.55
    frames.append({"pose":w.pose.duplicate(true),"paths":w.paths.duplicate(true),"support_load":w.support_load.duplicate(),"root_delta":w.x-origin,"tip":tip,"phase":phase})
