extends SceneTree
const W=preload("res://lab/unified_motion/workshop_world.gd")
const Training=preload("res://lab/training_control.gd")
const V=preload("res://lab/unified_010/view.gd")
var failures:Array[String]=[]
var metrics:Dictionary={}
var out:String=""
func _initialize():call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)
func command(t:int)->Dictionary:
    return {"back":t<22 or t>=75 and t<89,"forward":t>=32 and t<60,"sprint":t<22,"edge":256 if t in [22,43] else 0}
func parity(slot:int,settings:Dictionary,profile:Dictionary)->Dictionary:
    var w=W.new(200.,true,2,true,1,{},false,settings,[profile,profile])
    var t=Training.new({},profile)
    t.walker.travel_limit=165.
    var origin:float=w.root_x(slot)
    var states:Array=[]
    var poses:Array=[]
    var max_x:float=0.
    var max_y:float=0.
    var mismatches:int=0
    var peak:float=0.
    var view=V.new()
    for k in 130:
        states.append(w.save())
        var c:Dictionary=command(k)
        var dir:int=int(c.forward)-int(c.back)
        if c.edge==256:
            if t.jump.state==0:t.jump.configure(settings)
            t.press_jump(dir)
        t.step(dir,c.sprint)
        w.step(c if slot==0 else {},c if slot==1 else {})
        var ex:float=absf((w.root_x(slot)-origin)*w.facing(slot)-t.walker.x)
        var ey:float=absf(float(w.actors[slot].y)+t.jump.altitude)
        max_x=maxf(max_x,ex)
        max_y=maxf(max_y,ey)
        peak=maxf(peak,t.jump.altitude)
        if w.players[slot].final_pose!=t.walker.pose:mismatches+=1
        check(w.jumps[slot].state==t.jump.state,"jump phase parity")
        check(w.jumps[slot].second_used==t.jump.second_used,"second parity")
        poses.append(w.players[slot].final_pose.duplicate(true))
        if not out.is_empty() and slot==0:
            var im:Image=view.render(w)
            check(im!=null,"native view")
            if im!=null:im.save_png(out.path_join("workshop-%03d.png"%k))
    check(max_x<.00001 and max_y<.00001 and mismatches==0,"exact T/C trace")
    var final:PackedByteArray=w.save()
    for at in [0,21,23,26,43,60,90]:
        w.restore(states[at])
        for k in range(at,130):
            var c:Dictionary=command(k)
            w.step(c if slot==0 else {},c if slot==1 else {})
            check(w.players[slot].final_pose==poses[k],"replay pose")
            if k<129:check(w.save()==states[k+1],"replay state")
        check(w.save()==final,"replay final")
    return {"slot":slot,"max_x_error":max_x,"max_y_error":max_y,"pose_mismatches":mismatches,"peak":peak,"jumps":w.jump_log,"landings":w.landings}
func run()->void:
    var a:=OS.get_cmdline_user_args()
    if not a.is_empty():out=a[0];DirAccess.make_dir_recursive_absolute(out)
    var cfg:Dictionary={"height_scale":1.5,"flight_seconds":.9,"second_height_scale":.65,"second_speed_scale":1.3}
    metrics.left=parity(0,cfg,{"guard":{"width_scale":1.1}})
    metrics.right=parity(1,cfg,{"guard":{"width_scale":1.1}})
    var w=W.new(26.)
    for k in 80:w.step({"edge":1} if k==0 else {},{})
    check(w.actors[1].hp<100,"real combat after T stance")
    metrics.combat={"hp":w.actors[1].hp,"contacts":w.contacts}
    metrics.failures=failures
    print("WORKSHOP_WORLD ",JSON.stringify(metrics))
    if not out.is_empty():
        var f:=FileAccess.open(out.path_join("metrics.json"),FileAccess.WRITE);f.store_string(JSON.stringify(metrics,"\t"))
    quit(0 if failures.is_empty() else 1)
