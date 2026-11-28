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

func transition(e,target:Dictionary,age:int,length:int,first:String,grounded:bool=true)->Dictionary:
    var p:Dictionary=e.blend(rig,target,age,length)
    if age==0 or age==length or not grounded:
        return Entry.sample(rig,p)
    solver.contacts.clear()
    for side in Support.SIDES:
        solver.capture(rig,p,side,Support.FIXED)
        solver.contacts[side].anchor=foot_goal(e.current.toes[side],target.toes[side],side,age,length,first)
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
    var entry_end:int=mini(HORIZON,clip.marker-2)
    var exit_start:int=maxi(clip.marker+2,last-HORIZON)
    if entry_end<4 or last-exit_start<4:return false
    var now:Dictionary=lifted(seed.pose)
    var prior:Dictionary=lifted(seed.previous)
    var end:Dictionary=lifted(seed.pose,roundi(float(clip.frames[last].yaw)/FK.TURN)*FK.TURN)
    # Entry and exit use exact fixed boundary samples, not a retimed
    # strike. Preserve the original clip, including the marker sweep pair.
    var first:String="far" if seed.lead==0 else "near"
    var entry=Entry.new(now,prior)
    var recovery=Entry.new(clip.frames[exit_start],clip.frames[exit_start-1])
    var previous:Dictionary=now
    for age in range(entry_end):
        var sample:Dictionary=transition(entry,clip.frames[entry_end],age,entry_end,first)
        if sample.is_empty():return false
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
    return max_anchor_error<Support.TOL and max_bone_error<.0001
