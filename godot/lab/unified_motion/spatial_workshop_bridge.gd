extends RefCounted
## Bounded stationary planar/spatial conversion. Reconstruct local bone
## directions and rotations with SpatialEntry, then solve explicit toe
## targets through the original spatial support transaction.
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Entry=preload("res://lab/spatial_lab/spatial_motion_entry.gd")
const Support=preload("res://lab/spatial_lab/spatial_support.gd")
const HORIZON:int=12
var samples:Dictionary={}
var max_anchor_error:float=0.
var max_bone_error:float=0.
var max_step:float=0.
var error:String=""
var rig=FK.new()
var solved=FK.new()
var solver=Support.new()

func lifted(pose:Dictionary,yaw:int=0)->Dictionary:
    rig.lift_legacy(pose,yaw)
    return Entry.sample(rig,pose)

func distance(a:Dictionary,b:Dictionary)->float:
    var d:float=0.
    for id in a.xyz:
        var x:Vector3=a.xyz[id]
        var y:Vector3=b.xyz[id]
        d=maxf(d,Vector2(x.x,x.y).distance_to(Vector2(y.x,y.y)))
    return d

func foot_goal(a:Vector3,b:Vector3,side:String,age:int,length:int,first:String)->Vector3:
    # Deliberate alternating step: the other toe remains at its current
    # anchor until this swing is finished. Only IK targets are interpolated.
    var half:int=length/2
    var u:float=clampf(float(age if side==first else age-half)/float(half if side==first else length-half),0.,1.)
    var goal:Vector3=a.lerp(b,smoothstep(0.,1.,u))
    goal.y-=2.5*sin(PI*u)
    return goal

func transition(e,target:Dictionary,age:int,length:int,first:String,grounded:bool=true,travel:float=0.,start_travel:float=0.,end_travel:float=0.)->Dictionary:
    var p:Dictionary=e.blend(rig,target,age,length)
    if age==0 or age==length or not grounded:
        return Entry.sample(rig,p)
    solver.contacts.clear()
    for side in Support.SIDES:
        solver.capture(rig,p,side,Support.FIXED)
        # For a moving entry, contact targets are planned in the arena
        # frame, then expressed relative to the actual authored root travel.
        # The FK pose itself is still reconstructed from local orientations.
        solver.contacts[side].anchor=foot_goal(Vector3(e.current.toes[side])+Vector3.RIGHT*start_travel,Vector3(target.toes[side])+Vector3.RIGHT*end_travel,side,age,length,first)-Vector3.RIGHT*travel
    var q:Dictionary=solver.resolve_evaluated(solved,rig,8.)
    if not q.accepted:
        error="incompatible support at %d: %.6f"%[age,q.max_anchor_error]
        return {}
    var sample:Dictionary=Entry.sample(solved,p)
    for side in Support.SIDES:
        max_anchor_error=maxf(max_anchor_error,Vector3(sample.toes[side]).distance_to(solver.contacts[side].anchor))
    for id in solved.ids_in_order():
        var parent:String=solved.parent_id(id)
        if not parent.is_empty():
            max_bone_error=maxf(max_bone_error,absf(solved.point3(id).distance_to(solved.point3(parent))-solved.rest_offset_xyz(id).length()))
    return sample

func bake(clip,seed:Dictionary)->bool:
    samples={}
    error=""
    max_anchor_error=0.
    max_bone_error=0.
    max_step=0.
    var last:int=clip.frames.size()-1
    var travel:Array=seed.get("entry_travel",[])
    var moving:bool=not travel.is_empty()
    var entry_end:int=mini(HORIZON,clip.marker-2) if not moving else maxi(HORIZON,travel.size()-1)
    var exit_start:int=maxi(clip.marker+2,last-HORIZON)
    if entry_end<4 or entry_end>clip.marker-2 or last-exit_start<4:
        error="entry cannot settle before authored marker"
        return false
    var now:Dictionary=lifted(seed.pose)
    var prior:Dictionary=lifted(seed.previous)
    var end:Dictionary=lifted(seed.get("end_pose",seed.pose),roundi(float(clip.frames[last].yaw)/FK.TURN)*FK.TURN)
    # Entry and exit use exact fixed boundary samples, not a retimed
    # strike. Preserve the original clip, including the marker sweep pair.
    var first:String="far" if seed.lead==0 else "near"
    if moving:
        # One real supporting toe must stay on the floor while the other
        # steps. Do not turn an unsupported gait flight into fake support.
        var found:bool=false
        for side in [first,"far" if first=="near" else "near"]:
            var other:String="far" if side=="near" else "near"
            if absf(Vector3(now.toes[other]).y)<=.5 and absf(Vector3(clip.frames[entry_end].toes[side]).y)<=.5:
                first=side
                found=true
                break
        if not found:
            error="moving entry has no compatible planted toe"
            return false
    var entry=Entry.new(now,prior)
    var recovery=Entry.new(clip.frames[exit_start],clip.frames[exit_start-1])
    var previous:Dictionary=now
    for age in range(entry_end):
        var sample:Dictionary=transition(entry,clip.frames[entry_end],age,entry_end,first,true,float(travel[mini(age,travel.size()-1)]) if moving else 0.,float(travel[0]) if moving else 0.,float(travel[-1]) if moving else 0.)
        if sample.is_empty():return false
        if moving:
            var toe_a:float=Vector3(sample.toes.near).y
            var toe_b:float=Vector3(sample.toes.far).y
            if maxf(toe_a,toe_b)>.5 or minf(absf(toe_a),absf(toe_b))>.5:
                error="moving entry lost floor support at "+str(age)
                return false
        max_step=maxf(max_step,distance(previous,sample))
        previous=sample
        samples[age]=sample
    max_step=maxf(max_step,distance(previous,clip.frames[entry_end]))
    previous=clip.frames[exit_start]
    for age in range(exit_start+1,last+1):
        var sample:Dictionary=transition(recovery,end,age-exit_start,last-exit_start,first)
        if sample.is_empty():return false
        max_step=maxf(max_step,distance(previous,sample))
        previous=sample
        samples[age]=sample
    if moving and max_step>=12.:
        error="moving entry exceeds bounded pose step"
        return false
    return max_anchor_error<Support.TOL and max_bone_error<.0001
