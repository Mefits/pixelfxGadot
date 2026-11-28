extends SceneTree
const Clip=preload("res://lab/unified_motion/spatial_kick_clip.gd")
const Seq=preload("res://lab/spatial_lab/spatial_kick_014.gd")
const Walk=preload("res://lab/walk_control.gd")
const Support=preload("res://lab/spatial_lab/spatial_support.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)
func run()->void:
    var art:Dictionary=Walk.new().pose
    var clip=Clip.new()
    if not clip.bake(art):
        push_error(clip.error)
        quit(1)
        return
    var source=Seq.new()
    source.setup(art,2,17)
    var count:int=0
    var error:float=0.
    var marker_count:int=0
    for t in range(Seq.PRE+clip.frames.size()):
        var q:Dictionary=source.step(t)
        check(q.accepted,"original sample accepted")
        if t<Seq.PRE:continue
        var age:int=t-Seq.PRE
        var s:Dictionary=clip.load_frame(age)
        check(s.xyz==source.rig.joint_xyz and s.basis==source.rig.joint_basis and s.overrides==source.rig.foot_basis_override,"exact spatial sample")
        for id in source.rig.ids_in_order():
            check(clip.point(age,id)==source.rig.point(id),"projected point")
        var side:String=s.support_side
        var toe:Vector3=Support.toe(clip.rig,art,side)
        check(toe==s.toes[side],"reconstructed toe")
        error=maxf(error,float(s.support_error))
        check(float(s.support_error)<Support.TOL,"planted support")
        marker_count+=clip.events(age).size()
        count+=1
    var copy=Clip.new()
    check(copy.bake(art),"repeat bake")
    check(var_to_bytes(copy.frames)==var_to_bytes(clip.frames),"byte exact bake")
    for age in [clip.marker,0,clip.frames.size()-1,clip.marker]:
        check(copy.parts(age)==clip.parts(age),"stateless native parts")
    var p:Vector2=clip.point(clip.marker,"foot_near")
    var hip:Vector2=clip.point(clip.marker,"thigh_near")
    check(marker_count==1 and clip.marker==19 and p.x>hip.x and p.y<hip.y,"original strike marker")
    print("UNIFIED_SPATIAL_CLIP ",JSON.stringify({"frames":count,"marker":clip.marker,"point":[p.x,p.y],"support_error":error,"parts":clip.parts(clip.marker).size(),"failures":failures}))
    quit(0 if failures.is_empty() else 1)
