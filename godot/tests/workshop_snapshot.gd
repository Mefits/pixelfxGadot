extends SceneTree
const Walk=preload("res://lab/walk_control.gd")
const Jump=preload("res://lab/jump_control.gd")
const Snapshot=preload("res://lab/unified_motion/workshop_snapshot.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)
func advance(w,j,t:int,double_jump:bool)->void:
    var direction:int=1 if t<42 else (-1 if t<66 else 0)
    if t==28:j.start(w,direction)
    if t==48 and double_jump:j.try_second(w,direction)
    if j.state!=0:j.step(w,direction)
    else:w.step(direction,t<28)
func run()->void:
    var count:int=0
    for double_jump in [false,true]:
        var w=Walk.new()
        var j=Jump.new()
        w.travel_limit=300.
        j.configure({"height_scale":1.5,"flight_seconds":.9})
        var states:Array=[]
        var points:Array=[]
        for t in 150:
            states.append(var_to_bytes(Snapshot.save(w,j)))
            points.append(w.rig.point("hand_near"))
            advance(w,j,t,double_jump)
        var final:PackedByteArray=var_to_bytes(Snapshot.save(w,j))
        for at in [0,12,27,29,33,40,49,65,85,110,140]:
            var copy=Walk.new()
            var jump=Jump.new()
            check(Snapshot.restore(copy,jump,bytes_to_var(states[at])),"restore compatible")
            check(copy.rig.point("hand_near")==points[at],"rig restored immediately")
            for t in range(at,150):
                check(var_to_bytes(Snapshot.save(copy,jump))==states[t],"exact replay at %d/%d/%s"%[at,t,double_jump])
                advance(copy,jump,t,double_jump)
            check(var_to_bytes(Snapshot.save(copy,jump))==final,"final exact")
            count+=1
    var legacy_source=Walk.new()
    for _t in 80:legacy_source.step(1,true)
    for _t in 3:legacy_source.step(-1,true)
    var legacy:Dictionary=Snapshot.save(legacy_source,Jump.new(),true)
    legacy.version=2
    legacy.walk.erase("reverse_accelerating")
    var legacy_copy=Walk.new()
    check(Snapshot.restore(legacy_copy,Jump.new(),legacy),"legacy v2 snapshot restores")
    check(not legacy_copy.reverse_accelerating,"legacy v2 reverse state defaults safely")
    print("WORKSHOP_SNAPSHOT ",JSON.stringify({"cutpoints":count,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
