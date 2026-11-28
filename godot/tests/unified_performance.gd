extends SceneTree
## Offline fixed-60-Hz CPU microbenchmark for the interactive C world/view.
## Run only on an otherwise idle machine:
## workspace.cmd test unified-010e-media unified_performance --output
## Optional --arg=2 sets the number of measured passes (one full warm-up).
const W=preload("res://lab/unified_motion/spatial_world.gd")
const V=preload("res://lab/unified_010/view.gd")
const HZ:int=60
const BUDGET_US:float=1000000./HZ
const WINDOWS:Array=[1,4,8,12]
const CASES:Dictionary={"idle":[52.,120],"run_jump":[200.,130],"k":[28.,80],"l":[28.,80],"air_cross":[26.,85],"fist":[52.,95],"down":[26.,110],"g20":[22.,75],"hook_miss":[22.,85],"hook_hit":[52.,85],"low_rehit":[26.,155]}
var failures:Array[String]=[]
var rounds:int=2

func _initialize()->void:call_deferred("run")

func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):
        failures.append(label)
        print("FAIL ",label)

func stats(values:Array)->Dictionary:
    if values.is_empty():return {}
    var a:Array=values.duplicate()
    a.sort()
    var over:int=0
    for x in a:
        if float(x)>BUDGET_US:over+=1
    return {"n":a.size(),"p50_us":a[ceili(a.size()*.50)-1],"p95_us":a[ceili(a.size()*.95)-1],"p99_us":a[ceili(a.size()*.99)-1],"max_us":a[-1],"over_60hz_budget":over}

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
            var route:Dictionary={8:"launch",22:"chase",26:"air_cross",35:"air_pulse",44:"slam"}
            if route.has(t):a.action=route[t]
        "low_rehit":
            var route:Dictionary={8:"launch",22:"chase",26:"air_cross",35:"air_pulse",44:"slam",61:W.LowAction}
            if route.has(t):a.action=route[t]
            if t in [59,60]:a={"forward":true,"sprint":true}
            if t>=125:b.back=true
        "g20":
            if t==0:a.action="spatial_g20"
        "hook_miss","hook_hit":
            if t==0:a.action="spatial_hook"
            # At RUN_SPEED=128 the previous 111-speed hit fixture overshoots
            # by one tick. Keep the authored Hook marker/radius and delay only
            # the target's approach start; hook_miss remains the real miss.
            b={"forward":id=="hook_miss" or t>=11,"sprint":id=="hook_miss" or t>=11}
    return [a,b]

func make_world(id:String):
    var settings:Dictionary={"height_scale":1.5,"flight_seconds":.9,"second_height_scale":.65,"second_speed_scale":1.3} if id=="run_jump" else {}
    var profile:Dictionary={"guard":{"width_scale":1.1}} if id=="run_jump" else {}
    return W.new(CASES[id][0],true,2,true,1,{},id in ["down","low_rehit"],settings,[profile,profile],true,id in ["g20","hook_miss","hook_hit"])

func outcome(w)->Dictionary:
    return {"hp":[w.actors[0].hp,w.actors[1].hp],"contacts":w.contacts.duplicate(true),"jump_log":w.jump_log.duplicate(true),"down":w.knockdown_log.duplicate(true),"tick":w.tick}

func simulate(id:String,commands:Array,samples:Array)->Dictionary:
    var w=make_world(id)
    for cmd in commands:
        var start:int=Time.get_ticks_usec()
        w.step(cmd[0],cmd[1])
        var elapsed:int=Time.get_ticks_usec()-start
        samples.append(elapsed)
    return outcome(w)

func render_cpu(id:String,commands:Array,samples:Array,body_samples:Array,fx_samples:Array,overhead_samples:Array)->Dictionary:
    var w=make_world(id)
    var v=V.new()
    v.extended=true
    v.reset()
    check(v.raster!=null and v.native_aura!=null,"native classes")
    # Initialize canvas and native code before timing; then reset view state.
    var prime_image:Image=v.render(w)
    check(prime_image!=null,"initial native render")
    v.reset()
    for cmd in commands:
        w.step(cmd[0],cmd[1])
        var start:int=Time.get_ticks_usec()
        var im:Image=v.render(w)
        var elapsed:int=Time.get_ticks_usec()-start
        samples.append(elapsed)
        body_samples.append(int(v.body_us))
        fx_samples.append(int(v.fx_us))
        overhead_samples.append(maxi(0,elapsed-int(v.body_us)-int(v.fx_us)))
        check(im!=null,"native render "+id)
    return outcome(w)

func rollback(id:String,commands:Array,save_samples:Array,restore_samples:Dictionary,resim_samples:Dictionary,total_samples:Dictionary,byte_sizes:Array)->void:
    var w=make_world(id)
    var snapshots:Array=[]
    var events:Array=[]
    # Save timed on a sequential authoritative trace, with simulation outside
    # the timer; these same snapshots become the rollback test fixtures.
    for t in range(commands.size()+1):
        var start:int=Time.get_ticks_usec()
        var snap:PackedByteArray=w.save()
        var elapsed:int=Time.get_ticks_usec()-start
        save_samples.append(elapsed)
        snapshots.append(snap)
        byte_sizes.append(snap.size())
        if t<commands.size():
            w.step(commands[t][0],commands[t][1])
            events.append(w.events.duplicate(true))
    # Restore and resim share the same measured attempt. Per-attempt combined
    # cost uses elapsed wall time, not addition of independent percentiles.
    for window in WINDOWS:
        for at in range(0,commands.size()-int(window)+1,4):
            var snap:PackedByteArray=snapshots[at]
            var start:int=Time.get_ticks_usec()
            w.restore(snap)
            var restored:int=Time.get_ticks_usec()
            for t in range(at,at+int(window)):
                w.step(commands[t][0],commands[t][1])
            var end:int=Time.get_ticks_usec()
            restore_samples[window].append(restored-start)
            resim_samples[window].append(end-restored)
            total_samples[window].append(end-start)
            # Assertions intentionally outside the timed region.
            check(w.save()==snapshots[at+int(window)],"rollback state "+id)
            check(w.events==events[at+int(window)-1],"rollback last-tick events "+id)

func windows()->Dictionary:
    var result:Dictionary={}
    for window in WINDOWS:result[window]=[]
    return result

func window_stats(values:Dictionary)->Dictionary:
    var result:Dictionary={}
    for window in WINDOWS:result[str(window)]=stats(values[window])
    return result

func check_outcome(id:String,actual:Dictionary)->void:
    var hp:Array=actual.hp
    var expected:Dictionary={"idle":100,"run_jump":100,"k":82,"l":82,"air_cross":92,"fist":76,"down":57,"g20":82,"hook_miss":100,"hook_hit":82,"low_rehit":49}
    check(hp==[100,expected[id]],"expected actual HP "+id)
    check(int(actual.tick)==int(CASES[id][1]),"one world tick per step "+id)
    if id=="run_jump":check(actual.jump_log.size()==2,"two jump impulses")
    if id=="down":check(actual.down.size()==3,"slam and recovery")
    if id=="low_rehit":check(actual.down==[[50,1,"slam"],[58,1,"land"],[74,1,"ground_relaunch"]],"real low relaunch")
    if id in ["g20","hook_miss","hook_hit"]:
        var contacts:Array=actual.contacts
        check(contacts.size()==1 and contacts[0].attack==("spatial_g20" if id=="g20" else "spatial_hook") and contacts[0].result==("miss" if id=="hook_miss" else "hit") and contacts[0].tick==(19 if id=="g20" else 40),"actual spatial contact "+id)

func benchmark(id:String)->Dictionary:
    var commands:Array=[]
    for t in int(CASES[id][1]):commands.append(pair(id,t))
    # Full discarded warm-up of all paths, including first attacks and FX.
    var warm:Dictionary=simulate(id,commands,[])
    check_outcome(id,warm)
    check(render_cpu(id,commands,[],[],[],[])==warm,"warm-up render parity "+id)
    rollback(id,commands,[],windows(),windows(),windows(),[])
    var simulation:Array=[]
    var render:Array=[]
    var render_body:Array=[]
    var render_fx:Array=[]
    var render_overhead:Array=[]
    var saves:Array=[]
    var restores:Dictionary=windows()
    var resims:Dictionary=windows()
    var totals:Dictionary=windows()
    var bytes:Array=[]
    for _pass in rounds:
        check(simulate(id,commands,simulation)==warm,"simulation repeat "+id)
    for _pass in rounds:
        check(render_cpu(id,commands,render,render_body,render_fx,render_overhead)==warm,"render repeat "+id)
    for _pass in rounds:
        rollback(id,commands,saves,restores,resims,totals,bytes)
    bytes.sort()
    return {"outcome":warm,"ticks_per_pass":commands.size(),"simulation_only":stats(simulation),"cpu_render_only":stats(render),"render_breakdown":{"body":stats(render_body),"fx":stats(render_fx),"view_overhead":stats(render_overhead)},"snapshot":stats(saves),"snapshot_bytes":{"p50":bytes[ceili(bytes.size()*.5)-1],"max":bytes[-1]},"restore_by_ticks":window_stats(restores),"resim_by_ticks":window_stats(resims),"restore_plus_resim_by_ticks":window_stats(totals)}

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()>1:rounds=clampi(int(args[1]),1,5)
    check(Engine.physics_ticks_per_second==HZ and int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second"))==HZ,"60 Hz project tick")
    if not ClassDB.class_exists("PixelFXBodyRaster") or not ClassDB.class_exists("PixelFXAuraRaster"):
        push_error("Native raster required")
        quit(1)
        return
    var results:Dictionary={}
    var selected:Array=CASES.keys()
    if args.size()>2:
        selected=[args[2]]
        if not CASES.has(args[2]):
            push_error("Unknown benchmark case: "+args[2])
            quit(2)
            return
    for id in selected:
        results[id]=benchmark(id)
        print("UNIFIED_PERFORMANCE_CASE ",id," ",JSON.stringify(results[id]))
    var report:Dictionary={"engine":Engine.get_version_info(),"os":OS.get_name(),"cpu":OS.get_processor_name(),"tick_hz":HZ,"tick_budget_us":BUDGET_US,"measured_passes":rounds,"warmup_passes":1,"capture_dimensions":[792,420],"rollback_anchor_stride_ticks":4,"percentile":"nearest rank","scope":"offline fixed-step CPU; no real-time pacing; setup, validation, GPU upload, UI, PNG and GIF excluded","cases":results,"failures":failures}
    if not args.is_empty():
        var f:=FileAccess.open(args[0].path_join("performance.json"),FileAccess.WRITE)
        if f==null:check(false,"report write")
        else:f.store_string(JSON.stringify(report,"\t"));f.close()
    print("UNIFIED_PERFORMANCE_FAILURES ",JSON.stringify(failures))
    quit(0 if failures.is_empty() else 1)
