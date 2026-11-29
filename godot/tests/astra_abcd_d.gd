extends SceneTree
## A-D diagnostic D: real Composer load scaling, no production modifications.
## Run with --path <canonical godot project> --script <absolute path to this file>.
## Optional user args: -- --family=smoke_zero --samples=24
const P=preload("res://addons/pixelfx/composer/preset.gd")
const R=preload("res://addons/pixelfx/composer/renderer.gd")
const Painter=preload("res://addons/pixelfx/native/painter.gd")
const Composite=preload("res://addons/pixelfx/native/image_composite.gd")
const W=396
const H=210
const SCALE=2
const WARMUP=3
const FAMILIES=["smoke_zero","sparks_zero","smoke_glow","sparks_glow","trail","tendril","beam"]
const LOADS=[1,2,4,8]
const TIMINGS=["clear_us","eval_us","flush_us","composite_us","total_us"]
var failures:int=0
var compositor:Object
var background_bytes:PackedByteArray

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("ABCD_D "+label)

func make_preset(family:String)->Dictionary:
    var l:Dictionary
    if family.begins_with("smoke") or family.begins_with("sparks"):
        # Identical parameters AND seeds across particle primitive families.
        # Two paired experiments isolate glow separately from primitive type.
        l=P.layer("smoke")
        l.type="sparks" if family.begins_with("sparks") else "smoke"
        l.anchor="hand"
        l.start=0.0
        l.duration=1.4
        l.follow=false
        l.size=3.0
        l.end_size=1.0
        l.speed=28.0
        l.end_speed=12.0
        l.gravity=0.0
        l.angle=0.0
        l.spread=70.0
        l.alpha=.7
        l.end_alpha=.15
        l.glow=.25 if family.ends_with("_glow") else 0.0
        l.color="#70a9df"
        l.emitter={"rate":24.0,"life":.65,"life_jitter":.15,"shape":"disc","radius":3.0}
    elif family=="trail":
        l=P.layer("trail")
        l.duration=1.4
        l.size=4.0
        l.end_size=1.0
        l.alpha=.7
        l.end_alpha=.15
        l.glow=.25
        l.trail.life=.45
        l.trail.rate=32.0
        l.trail.style="ribbon"
        l.trail.break_distance=32.0
    elif family=="tendril":
        l=P.layer("tendril")
        l.duration=1.4
        l.size=4.0
        l.end_size=2.0
        l.organic.arms=2.0
        l.organic.length=22.0
        l.organic.wave=5.0
        l.organic.aim=true
        l.glow=.25
    else:
        l=P.layer("beam")
        l.duration=1.4
        l.size=3.0
        l.end_size=2.0
        l.field.length=26.0
        l.field.thickness=1.5
        l.field.aim=true
        l.glow=.25
    return {"schema":1,"name":family,"seed":28137,"layers":[l]}

func make_provider(slot:int)->Callable:
    # Nested loads use the identical first N instances, no changed density,
    # canvas, emission history or lifetime. Slots remain inside the canvas.
    var center:=Vector2(42+float(slot%4)*97,48+float(slot/4)*100)
    # Integer row (Godot integer division is deliberate); no RNG/wall clock.
    center.y=48.0+float(floori(float(slot)/4.0))*100.0
    return func(name:String,t:float)->Vector2:
        var pos:Vector2=center+Vector2(32.0*t,5.0*sin(t*6.0))
        if name=="target":return pos+Vector2(29,0)
        return pos

func frame(renderer,painter,preset:Dictionary,providers:Array,at:float)->Dictionary:
    var stamp:int=Time.get_ticks_usec()
    painter.clear()
    var clear_us:int=Time.get_ticks_usec()-stamp
    var prev_calls:int=renderer.batch.accelerated_calls
    var prev_groups:int=renderer.batch.accelerated_groups
    var prev_reject:int=renderer.batch.rejected_calls+renderer.bolt.rejected_calls
    var prev_bolt:int=renderer.bolt.accelerated_calls
    var counts:Array=[0,0,0,0,0]
    stamp=Time.get_ticks_usec()
    for provider in providers:
        renderer.render(painter,preset,at,{},198.0,provider,false)
        counts[0]+=renderer.active_layers
        counts[1]+=renderer.particles
        counts[2]+=renderer.trail_segments
        counts[3]+=renderer.organic_segments
        counts[4]+=renderer.field_segments
    # Scalar directly rasterizes in render(); native defers its command groups.
    # No lightning in these fixtures, so no intended intermediate flush.
    var eval_us:int=Time.get_ticks_usec()-stamp
    var pending:int=renderer.batch.pending_configs.size()
    var slots:int=0
    for commands in renderer.batch.pending_commands:
        slots+=commands.size()
    stamp=Time.get_ticks_usec()
    renderer.batch.flush()
    var flush_us:int=Time.get_ticks_usec()-stamp
    var native_calls:int=renderer.batch.accelerated_calls-prev_calls
    var groups:int=renderer.batch.accelerated_groups-prev_groups
    var rejects:int=renderer.batch.rejected_calls+renderer.bolt.rejected_calls-prev_reject
    var bolts:int=renderer.bolt.accelerated_calls-prev_bolt
    # Use the same production color blend and native light compositor for
    # both modes to isolate Composer backend differences. Scalar means the
    # Renderer/Painter raster backend, NOT a fully scalar whole pipeline.
    stamp=Time.get_ticks_usec()
    var color:PackedByteArray=painter.rgba_bytes()
    var light:PackedByteArray=painter.rgba_bytes(true)
    var overlay:=Image.create_from_data(W,H,false,Image.FORMAT_RGBA8,color)
    var out:=Image.create(W*SCALE,H*SCALE,false,Image.FORMAT_RGBA8)
    out.fill(Color("#24313d"))
    Composite.blend_scaled(out,overlay,SCALE)
    var blended:PackedByteArray=compositor.add_light_scaled(out.get_data(),painter.light,W,H,SCALE)
    var composed_ok:bool=blended.size()==W*H*SCALE*SCALE*4
    if composed_ok:
        out=Image.create_from_data(W*SCALE,H*SCALE,false,Image.FORMAT_RGBA8,blended)
    var composite_us:int=Time.get_ticks_usec()-stamp
    # QA/serialization deliberately outside all measured stages.
    return {"clear_us":clear_us,"eval_us":eval_us,"flush_us":flush_us,
        "composite_us":composite_us,"total_us":clear_us+eval_us+flush_us+composite_us,
        "counts":counts,"color":color,"light":light,"rgba":out.get_data(),
        "composite_ok":composed_ok,"visible_color_pixels":painter.color.size()-painter.color.count(0),
        "visible_light_pixels":painter.light.size()-painter.light.count(0),
        "native_calls":native_calls,"groups":groups,"queued_groups":pending,"command_slots":slots,
        "rejections":rejects,"bolt_calls":bolts}

func stats(values:Array)->Dictionary:
    var sorted:Array=values.duplicate()
    sorted.sort()
    var n:int=sorted.size()
    return {"n":n,"p50":sorted[clampi(ceili(.50*n)-1,0,n-1)],
        "p95":sorted[clampi(ceili(.95*n)-1,0,n-1)],
        "p99":sorted[clampi(ceili(.99*n)-1,0,n-1)],"max":sorted[n-1]}

func summary(rows:Array)->Dictionary:
    var result:Dictionary={}
    for key in TIMINGS+["native_calls","groups","queued_groups","command_slots","visible_color_pixels","visible_light_pixels"]:
        var values:Array=[]
        for row in rows:values.append(row[key])
        result[key]=stats(values)
    for j in 5:
        var values:Array=[]
        for row in rows:values.append(row.counts[j])
        result[["active_layers","particles","trail_segments","organic_segments","field_segments"][j]]=stats(values)
    return result

func slim(row:Dictionary)->Dictionary:
    var result:Dictionary={}
    for key in TIMINGS+["counts","native_calls","groups","queued_groups","command_slots","visible_color_pixels","visible_light_pixels"]:
        result[key]=row[key]
    return result

func _run()->void:
    var samples:int=12
    var chosen:String=""
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--samples="):samples=clampi(int(arg.trim_prefix("--samples=")),4,120)
        elif arg.begins_with("--family="):chosen=arg.trim_prefix("--family=")
    if not chosen.is_empty() and not chosen in FAMILIES:
        check(false,"unknown family "+chosen)
        quit(1)
        return
    var native_renderer=R.new()
    var scalar_renderer=R.new()
    var available:bool=native_renderer.enable_acceleration(true)
    scalar_renderer.enable_acceleration(false)
    if not available or native_renderer.batch.accelerator==null or not native_renderer.batch.accelerator.has_method("render_batch_many") or not native_renderer.batch.accelerator.has_method("add_light_scaled"):
        check(false,"required Native PixelFX extension/methods unavailable; no silent fallback")
        quit(1)
        return
    compositor=native_renderer.batch.accelerator
    native_renderer.batch.defer_finish=true
    scalar_renderer.batch.defer_finish=true
    var np=Painter.new(W,H)
    var sp=Painter.new(W,H)
    var bg:=Image.create(W*SCALE,H*SCALE,false,Image.FORMAT_RGBA8)
    bg.fill(Color("#24313d"))
    background_bytes=bg.get_data()
    print("ABCD_D_CONFIG ",JSON.stringify({"width":W,"height":H,"scale":SCALE,
        "samples":samples,"warmup":WARMUP,"families":FAMILIES,"loads":LOADS,
        "percentiles":"nearest rank; p95/p99 often max at small n; not 60 FPS certification",
        "scalar_eval":"includes scalar raster","native_eval":"command recording/evaluation",
        "composite":"same production color blend + native light compositor in both modes"}))
    var paired_counts:Dictionary={}
    for family in FAMILIES:
        if not chosen.is_empty() and family!=chosen:continue
        var preset:Dictionary=make_preset(family)
        if not P.valid(preset):
            check(false,"invalid preset "+family)
            continue
        # Match live smoke/particle bounds-tracking path. Field/trail/organic
        # use completed color image bounds in the production Aura compositor.
        np.track_bounds=P.is_stream(preset.layers[0])
        sp.track_bounds=np.track_bounds
        var single_counts:Array=[]
        for count in LOADS:
            var providers:Array=[]
            for slot in count:providers.append(make_provider(slot))
            var nrows:Array=[]
            var srows:Array=[]
            var parity_checks:int=0
            var parity_failures:int=0
            for i in range(WARMUP+samples):
                # Exact same age sequence across N/family/backend. All live.
                var at:float=.62+float(i%12)/60.0
                var n:Dictionary
                var s:Dictionary
                if i%2==0:
                    n=frame(native_renderer,np,preset,providers,at)
                    s=frame(scalar_renderer,sp,preset,providers,at)
                else:
                    s=frame(scalar_renderer,sp,preset,providers,at)
                    n=frame(native_renderer,np,preset,providers,at)
                var tag:String=family+"/"+str(count)+"/"+str(i)
                var same:bool=n.color==s.color and n.light==s.light and n.rgba==s.rgba and n.counts==s.counts
                parity_checks+=1
                if not same:
                    parity_failures+=1
                    if parity_failures==1:check(false,"exact RGBA/light/count mismatch "+tag)
                check(n.composite_ok and s.composite_ok,"composite valid "+tag)
                check(n.visible_color_pixels>0 and s.visible_color_pixels>0 and n.rgba!=background_bytes and s.rgba!=background_bytes,"visible output "+tag)
                if float(preset.layers[0].glow)>0.0:
                    check(n.visible_light_pixels>0 and s.visible_light_pixels>0,"visible light "+tag)
                else:
                    check(n.visible_light_pixels==0 and s.visible_light_pixels==0,"zero glow light empty "+tag)
                check(n.native_calls>0 and n.groups==n.queued_groups and n.queued_groups==count and n.command_slots>0 and n.rejections==0 and n.bolt_calls==0,"native queued group execution "+tag)
                check(s.native_calls==0 and s.groups==0 and s.queued_groups==0 and s.rejections==0 and s.bolt_calls==0,"scalar backend "+tag)
                check(n.counts[0]==count,"active layers "+tag)
                var work_index:int=1 if P.is_stream(preset.layers[0]) else (2 if family=="trail" else (3 if family=="tendril" else 4))
                check(n.counts[work_index]>0,"family work >0 "+tag)
                if count==1:
                    single_counts.append(n.counts.duplicate())
                else:
                    for j in 5:check(n.counts[j]==single_counts[i][j]*count,"linear work count "+tag+"/"+str(j))
                if P.is_stream(preset.layers[0]):
                    # Compare exact live count across matched smoke/sparks and
                    # glow settings; only draw primitive / light varies.
                    var key:String=str(count)+"/"+str(i)
                    if not paired_counts.has(key):paired_counts[key]=n.counts[1]
                    else:check(n.counts[1]==paired_counts[key],"matched stream particle count "+tag)
                if i>=WARMUP:
                    nrows.append(slim(n))
                    srows.append(slim(s))
            print("ABCD_D_CASE ",JSON.stringify({"family":family,"instances":count,
                "preset":preset,"track_bounds":np.track_bounds,"parity_checks":parity_checks,
                "parity_failures":parity_failures,"native":summary(nrows),"scalar":summary(srows),
                "native_samples":nrows,"scalar_samples":srows}))
    print("ABCD_D_FAILURES ",failures)
    quit(0 if failures==0 else 1)
