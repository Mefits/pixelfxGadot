extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const V=preload("res://lab/unified_010/view.gd")
const Training=preload("res://lab/training_control.gd")
const CASES={"run_jump":[200.,130],"k":[28.,80],"l":[28.,80],"air_cross":[26.,85],"fist":[52.,95],"down":[26.,110],"g20":[22.,75],"hook":[52.,85]}
var failures:Array=[]
var results:Dictionary={}
var out:String=""
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg);print("FAIL ",msg)
func times(a:Array)->Dictionary:
    if a.is_empty():return {}
    a.sort()
    return {"p50_us":a[floori((a.size()-1)*.50)],"p95_us":a[floori((a.size()-1)*.95)],"p99_us":a[floori((a.size()-1)*.99)],"max_us":a[-1],"n":a.size()}
func pair(id:String,t:int)->Array:
    var a:Dictionary={}
    var b:Dictionary={}
    match id:
        "run_jump":a={"back":t<22 or t>=75 and t<89,"forward":t>=32 and t<60,"sprint":t<22,"edge":256 if t in [22,43] else 0}
        "k":a={"edge":1024} if t==0 else {}
        "l":a={"edge":2048} if t==0 else {}
        "air_cross":
            if t==0:a.edge=256;b.edge=256
            if t==14:a.edge=1
        "fist":
            if t==12:a.edge=512
        "down":
            var route={8:"launch",22:"chase",26:"air_cross",35:"air_pulse",44:"slam"}
            if route.has(t):a.action=route[t]
        "g20":
            if t==0:a.action="spatial_g20"
        "hook":
            if t==0:a.action="spatial_hook"
            b={"forward":t>=10,"sprint":t>=10}
    return [a,b]
func trace(id:String,capture:bool)->Dictionary:
    var spec:Array=CASES[id]
    var settings:Dictionary={"height_scale":1.5,"flight_seconds":.9,"second_height_scale":.65,"second_speed_scale":1.3} if id=="run_jump" else {}
    var profile:Dictionary={"guard":{"width_scale":1.1}} if id=="run_jump" else {}
    var w=W.new(spec[0],true,2,true,1,{},id=="down",settings,[profile,profile],true,true)
    var v=V.new()
    v.extended=true
    v.reset()
    check(w.spatial_enabled,"spatial source loaded "+id)
    if capture:
        check(v.raster!=null and v.native_aura!=null,"native classes")
        DirAccess.make_dir_recursive_absolute(out.path_join(id))
    var sim:Array=[]
    var draw:Array=[]
    var png:Array=[]
    var frames:int=0
    var spatial_frames:int=0
    var peak:float=0.
    var origin:float=w.root_x(0)
    var ref=Training.new({},profile)
    ref.walker.travel_limit=165.
    for t in int(spec[1]):
        var cmd:Array=pair(id,t)
        var start:int=Time.get_ticks_usec()
        w.step(cmd[0],cmd[1])
        sim.append(Time.get_ticks_usec()-start)
        peak=maxf(peak,-float(w.actors[0].y))
        if w.spatial_active(0):spatial_frames+=1
        if id=="run_jump":
            var direction:int=int(cmd[0].forward)-int(cmd[0].back)
            if cmd[0].edge==256:
                if ref.jump.state==0:ref.jump.configure(settings)
                ref.press_jump(direction)
            ref.step(direction,cmd[0].sprint)
            check(absf((w.root_x(0)-origin)*w.facing(0)-ref.walker.x)<.00001 and absf(float(w.actors[0].y)+ref.jump.altitude)<.00001 and w.players[0].final_pose==ref.walker.pose,"original T trajectory and pose")
        if capture:
            var before:PackedByteArray=w.save()
            start=Time.get_ticks_usec()
            var im:Image=v.render(w)
            draw.append(Time.get_ticks_usec()-start)
            check(im!=null,"native render "+id)
            check(before==w.save(),"render does not change state "+id)
            if im!=null:
                start=Time.get_ticks_usec()
                check(im.save_png(out.path_join(id).path_join("frame-%03d.png"%t))==OK,"PNG "+id)
                png.append(Time.get_ticks_usec()-start)
                frames+=1
    var hits:Array=w.contacts.filter(func(e):return e.result=="hit")
    var hp:Array=[w.actors[0].hp,w.actors[1].hp]
    if id=="run_jump":
        check(w.jump_log.size()==2 and w.landings.size()==1 and hp==[100,100],"double jump and landing")
    elif id=="down":
        check(hp==[100,57] and w.knockdown_log.size()==3 and w.presentation_phase(1)=="NORMAL","real slam and recovery")
    else:
        var expected:Dictionary={"k":"workshop_k_0","l":"workshop_l_0","air_cross":"air_cross","g20":"spatial_g20","hook":"spatial_hook"}
        var damage:int=8 if id=="air_cross" else 24 if id=="fist" else 18
        check(hp==[100,100-damage] and hits.size()==1,"actual single damage "+id)
        if expected.has(id):check(hits.size()==1 and hits[0].attack==expected[id],"actual attack "+id)
        if id=="fist":check(w.fist_events.size()==1 and w.fist_events[0].result=="hit","real aura event")
        if id in ["g20","hook"]:
            check(spatial_frames>0 and hits.size()==1 and hits[0].tick==(19 if id=="g20" else 40),"original spatial marker "+id)
    if capture:check(frames==spec[1],"complete capture "+id)
    return {"frames":frames,"ticks":spec[1],"hp":hp,"contacts":w.contacts,"fist":w.fist_events,"down":w.knockdown_log,"jumps":w.jump_log,"landings":w.landings,"peak":peak,"spatial_frames":spatial_frames,"simulation":times(sim),"render":times(draw),"png":times(png)}
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty():out=args[0]
    for id in CASES:
        results[id]=trace(id,not out.is_empty())
        print("MEDIA_CASE ",id," ",JSON.stringify(results[id]))
    if not out.is_empty():
        var f:=FileAccess.open(out.path_join("metrics.json"),FileAccess.WRITE)
        f.store_string(JSON.stringify({"cases":results,"failures":failures},"\t"))
    print("MEDIA_FAILURES ",JSON.stringify(failures))
    quit(0 if failures.is_empty() else 1)
