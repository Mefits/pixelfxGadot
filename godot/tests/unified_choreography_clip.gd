extends SceneTree
const Clip=preload("res://lab/unified_motion/choreography_clip.gd")
const Player=preload("res://lab/authoring/choreography/player.gd")
const Idle=preload("res://lab/spatial_lab/spatial_idle_013.gd")
const Training=preload("res://lab/training_control.gd")
const Support=preload("res://lab/spatial_lab/spatial_support.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)
func run()->void:
    var d:Dictionary=Player.Asset.read(Clip.HOOK)
    var art:Dictionary=Training.new().walker.pose
    var results:Array=[]
    for phase in [0,17,33]:
        var idle=Idle.new()
        idle.mode=3
        idle.setup(art)
        idle.idle(phase-1)
        var prior:Dictionary=Player.Entry.sample(idle.rig,art)
        idle.idle(phase)
        var now:Dictionary=Player.Entry.sample(idle.rig,art)
        var before:PackedByteArray=var_to_bytes([d,now,prior])
        var clip=Clip.new()
        if not clip.bake(d,now,prior):
            check(false,clip.error)
            continue
        check(before==var_to_bytes([d,now,prior]),"inputs unchanged")
        var p=Player.new()
        check(p.start(d,now,prior,42),"source start")
        var count:int=0
        var max_error:float=0.
        var peak:float=0.
        for age in clip.frames.size():
            check(p.step(),"source step")
            var s:Dictionary=clip.load_frame(age)
            check(s.xyz==p.current.xyz and s.basis==p.current.basis and s.overrides==p.current.overrides,"exact original frame")
            for id in p.rig.ids_in_order():check(clip.point(age,id)==p.rig.point(id),"exact projection")
            if p.side!="air":
                max_error=maxf(max_error,s.support_error)
                check(s.support_error<Support.TOL,"support")
                check(Support.toe(clip.rig,s.pose,p.side)==s.toes[p.side],"foot basis reconstruction")
            else:peak=maxf(peak,-maxf(s.toes.near.y,s.toes.far.y))
            count+=clip.events(age).size()
            if not p.events.is_empty():check(clip.events(age)==[{"kind":"strike","anchor":p.events[0].joint}],"marker parity")
        check(count==1 and clip.marker==40 and clip.frames.size()==64 and peak>5.,"hook flight and marker")
        var copy=Clip.new()
        check(copy.bake(d,now,prior),"repeat bake")
        check(var_to_bytes(clip.frames)==var_to_bytes(copy.frames),"byte-exact repeat")
        for age in [40,0,63,40]:check(clip.parts(age)==copy.parts(age),"random access parts")
        results.append({"phase":phase,"frames":clip.frames.size(),"marker":clip.marker,"support_error":max_error,"peak":peak,"parts":clip.parts(40).size()})
    print("UNIFIED_CHOREOGRAPHY_CLIP ",JSON.stringify({"cases":results,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
