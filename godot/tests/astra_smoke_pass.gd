extends SceneTree
## Fast two-fighter smoke benchmark on the actual CharacterView.draw_pass seam.
## Synthetic deterministic moving sockets; not an artistic capture or a combat replacement.
const V=preload("res://lab/character_vfx/view.gd")
const WARM:int=80
const SAMPLES:int=120
var failures:Array[String]=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)
func stats(a:Array)->Dictionary:
    var s:Array=a.duplicate()
    s.sort()
    return {"n":s.size(),"p50":s[ceili(s.size()*.50)-1],"p95":s[ceili(s.size()*.95)-1],"p99":s[ceili(s.size()*.99)-1],"max":s[-1],"total":a.reduce(func(x,y):return x+y,0)}
func batch_counts(v)->Array:
    var sums:Array=[0,0,0]
    for r in [v.fx,v.fx_secondary]:
        var b=r.renderer.batch
        sums[0]+=b.accelerated_calls
        sums[1]+=b.accelerated_groups
        sums[2]+=b.rejected_calls
    return sums
func series(native:bool,reference:bool)->Dictionary:
    var v=V.new()
    check(v.setup(),"Character VFX setup")
    for r in [v.fx,v.fx_secondary]:
        var enabled:bool=r.renderer.enable_acceleration(native)
        if native:check(enabled,"Native renderer available")
        else:check(r.renderer.batch.accelerator==null,"Scalar path forced")
    v.decorated=true
    var h:=HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    var samples:Dictionary={}
    var counts:Dictionary={}
    for tick in WARM+SAMPLES:
        v.configure_camera(sin(tick*.04)*6.,2,420,396)
        v.world_tick=tick
        for slot in 2:
            var sockets:Dictionary={}
            for name in ["head","shoulder_surface_near","shoulder_surface_far"]:
                # World Y is up-negative; positive Y would place smoke below canvas.
                var y:float=-70. if name=="head" else -60.
                sockets[name]={"position":Vector3(-30+60*slot+sin(tick*.05)*10,y,0),"basis":Basis.IDENTITY}
            var r=v.fx if slot==0 else v.fx_secondary
            r.record(tick,sockets)
        var im:=Image.create(792,420,false,Image.FORMAT_RGBA8)
        v.smoke_us=0
        v.smoke_draw_us=0
        v.smoke_composer_us=0
        v.smoke_runtime_overhead_us=0
        v.smoke_composite_us=0
        v.smoke_history_sample_calls=0
        v.particles=0
        v.window_count=0
        var before:Array=batch_counts(v)
        var elapsed:int=0
        for pass_id in ["behind_body","front_body"]:
            var start:int=Time.get_ticks_usec()
            v.draw_pass(im,pass_id)
            elapsed+=Time.get_ticks_usec()-start
            if reference and tick>=WARM:
                var painter=v.behind if pass_id=="behind_body" else v.front
                check(painter.content_bounds().has_area() and painter.color.count(0)<painter.color.size(),"Visible smoke in "+pass_id)
                h.update(painter.rgba_bytes())
                h.update(painter.rgba_bytes(true))
                h.update(im.get_data())
            # Opaque synthetic occluder separates the two production passes.
            if pass_id=="behind_body":im.fill_rect(Rect2i(330,170,132,180),Color("#24313d"))
        if tick<WARM:continue
        var after:Array=batch_counts(v)
        var delta:Array=[after[0]-before[0],after[1]-before[1],after[2]-before[2]]
        var times:Dictionary={"draw_pass_wall":elapsed,"smoke_total":v.smoke_us,"composer":v.smoke_composer_us,"runtime_overhead":v.smoke_runtime_overhead_us,"composite":v.smoke_composite_us}
        var data:Dictionary={"particles":v.particles,"windows":v.window_count,"history_samples":v.smoke_history_sample_calls,"native_calls":delta[0],"native_groups":delta[1],"native_rejects":delta[2],"logical_buffer_bytes":delta[0]*v.W*v.H*8}
        for k in times:
            if not samples.has(k):samples[k]=[]
            samples[k].append(times[k])
        for k in data:
            if not counts.has(k):counts[k]=[]
            counts[k].append(data[k])
    var result:Dictionary={"native":native,"reference":reference,"timings_us":{},"counts":{},"sha256":h.finish().hex_encode() if reference else ""}
    for k in samples:result.timings_us[k]=stats(samples[k])
    for k in counts:result.counts[k]=stats(counts[k])
    check(result.counts.native_rejects.total==0,"Unexpected native rejects")
    check((result.counts.native_calls.total>0) if native else (result.counts.native_calls.total==0),"Actual native/scalar mode")
    return result
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1:
        push_error("Output directory required")
        quit(2)
        return
    var native_ref:Dictionary=series(true,true)
    var scalar_ref:Dictionary=series(false,true)
    check(native_ref.sha256==scalar_ref.sha256,"Exact ordered color/light and composited RGBA parity")
    check(native_ref.counts.particles.total==scalar_ref.counts.particles.total,"Particle count parity")
    var passes:Array=[]
    for i in 3:
        var p:Dictionary=series(true,false)
        check(p.counts.particles.total==native_ref.counts.particles.total,"Measured particle count unchanged")
        passes.append(p)
    var result:Dictionary={"schema":1,"warmup":WARM,"samples":SAMPLES,"native_reference":native_ref,"scalar_reference":scalar_ref,"passes":passes,"failures":failures}
    DirAccess.make_dir_recursive_absolute(args[0])
    var f:=FileAccess.open(args[0].path_join("smoke_metrics.json"),FileAccess.WRITE)
    if f==null:
        push_error("Cannot write smoke metrics")
        quit(2)
        return
    f.store_string(JSON.stringify(result,"  "))
    f.close()
    print("ASTRA smoke: ",JSON.stringify(result))
    for msg in failures:push_error(msg)
    quit(0 if failures.is_empty() else 1)
