extends SceneTree
## Astra Performance 001: measured reference, not a new performance gate.
## Existing production scene, one command/tick; GL includes actual redraw and presentation.
const Combat=preload("res://lab/unified_010/scene.tscn")
const Ability=preload("res://lab/unified_010/ability_entry.tscn")
const Trace=preload("res://lab/aura_study_003/trace.gd")
const FRAMES:int=180
const CASES:Array=[
    {"id":"idle","gap":52.0,"ability":false,"action":"","scenario":"idle"},
    {"id":"ordinary","gap":28.0,"ability":false,"action":"cross","scenario":"hit"},
    {"id":"bolt","gap":96.0,"ability":true,"action":"energy_bolt","scenario":"hit"},
    {"id":"electric_trade","gap":52.0,"ability":true,"action":"electric_breakthrough","scenario":"trade"},
    {"id":"vortex_miss","gap":160.0,"ability":true,"action":"vortex_orb","scenario":"miss"}
]
class TimedView extends "res://lab/unified_010/view.gd":
    var measured_us:int=0
    var calls:int=0
    var reference:bool=false
    var pixel_hash:String=""
    var valid:bool=false
    func render(w,update_camera:bool=true)->Image:
        var start:int=Time.get_ticks_usec()
        var im:Image=super.render(w,update_camera)
        measured_us=Time.get_ticks_usec()-start
        calls+=1
        valid=im!=null and im.get_size()==Vector2i(792,420)
        if reference and valid:
            var h:=HashingContext.new()
            h.start(HashingContext.HASH_SHA256)
            h.update(im.get_data())
            pixel_hash=h.finish().hex_encode()
        return im

class TimedStage extends "res://lab/unified_010/stage_fx.gd":
    var measured_us:int=0
    func present(w,offset:Vector2,density:int,frame:Vector2i,floor_px:int)->void:
        var start:int=Time.get_ticks_usec()
        super.present(w,offset,density,frame,floor_px)
        measured_us=Time.get_ticks_usec()-start

var replacement:Dictionary={}
var variants=["A","B","C","C","B","A"]
var errors:Array[String]=[]
var graphical:bool=false
var rounds:int=2
var out:String=""
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not errors.has(msg):errors.append(msg)
func digest(bytes:PackedByteArray)->String:
    var h:=HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    h.update(bytes)
    return h.finish().hex_encode()
func stats(values:Array)->Dictionary:
    if values.is_empty():return {}
    var sorted:Array=values.duplicate()
    sorted.sort()
    var result:Dictionary={"n":sorted.size(),"p50_us":sorted[ceili(sorted.size()*.5)-1],"p95_us":sorted[ceili(sorted.size()*.95)-1],"p99_us":sorted[ceili(sorted.size()*.99)-1],"max_us":sorted[-1],"mean_us":float(values.reduce(func(a,b):return a+b,0))/values.size()}
    var over:int=0
    for v in values:
        if v>1000000.0/60.0:over+=1
    result.over_budget=over
    return result
func add_sample(samples:Dictionary,key:String,value:int)->void:
    if not samples.has(key):samples[key]=[]
    samples[key].append(value)
func command_pair(spec:Dictionary,t:int)->Array:
    if spec.id=="idle":return [{},{}]
    if spec.id=="ordinary":
        var a:Dictionary={}
        if t in [12,72,132]:a.action="cross"
        return [a,{}]
    return Trace.ability_commands(t,spec.scenario,spec.action,spec.action,spec.scenario=="trade")
func make_app(spec:Dictionary):
    var app=(Ability if spec.ability else Combat).instantiate()
    app.view=TimedView.new()
    app.character_vfx_view=app.view.character_view
    app.stage=TimedStage.new()
    app.gap=spec.gap
    root.add_child(app)
    app.set_process(false)
    app.set_physics_process(false)
    app.paused=true
    app.demo=false
    app.bot_enabled=false
    return app
func configure(app,spec:Dictionary)->void:
    app.gap=spec.gap
    app.reset()
    var c=app.view.character_view
    c.smoke_on=spec.variant!="B"
    c.secondary_smoke_on=spec.variant!="B"
    if spec.variant=="C":
        c.sidecar=replacement.duplicate(true)
        check(c.fx.configure(c.sidecar,c.player_profile.id) and c.fx_secondary.configure(c.sidecar,c.target_profile.id),"C profile rejected")
    check(c.wings_on and c.secondary_wings_on and c.ability_on and c.secondary_ability_on,"Unrelated VFX disabled")
    app.paused=true
    app.view.transparent_stage=app.stage.environment_enabled
    app.view.character_decorate=app.character_vfx_enabled
    app.view.ability_vfx_enabled=true
    app.view.ability_reaction_enabled=true
    app.view.presenter.verify_compositor=false
    check(app.stage.original_available and app.stage.original_enabled,"Original backend unavailable")
    check(app.stage.environment_enabled and app.character_vfx_ready,"Environment or Character unavailable")
    check(app.view.presenter.accelerated and app.view.presenter.compositor!=null,"Native compositor unavailable")
func collect(samples:Dictionary,app,sim:int,prepare:int,redraw:int,wall:int,interval:int)->void:
    var v=app.view
    var c=v.character_view
    var p=v.presenter
    var times:Dictionary={"simulation":sim,"pre_render_update":prepare,"view_render":v.measured_us,"step_view":sim+v.measured_us,"cpu_step_redraw":sim+prepare+redraw,"body_inclusive":v.body_us,"fist_aura":v.aura_us,"fx_inclusive":v.fx_us,"bridge":c.bridge_us,"shape_rows":c.bridge.shape_rows_us,"make_parts":c.bridge.make_parts_us,"character_raster_wall":c.raster_wall_us,"character_native_raster":c.native_raster_us,"character_crop":c.crop_us,"character_attachment":c.attachment_us,"smoke_total":c.smoke_us,"smoke_draw":c.smoke_draw_us,"smoke_composer":c.smoke_composer_us,"smoke_runtime_overhead":c.smoke_runtime_overhead_us,"smoke_composite":c.smoke_composite_us,"smoke_convert_bytes":c.composite_bytes_us,"smoke_image":c.composite_image_us,"smoke_crop":c.composite_crop_us,"smoke_resize":c.composite_resize_us,"smoke_blend":c.composite_blend_us,"presenter_update":p.update_us,"presenter_vfx":p.vfx_us,"presenter_composer":p.pixel_fx_draw_us,"presenter_composite":p.composite_us}
    if graphical:
        times.merge({"redraw":redraw,"stage_present":app.stage.measured_us,"environment":app.stage.environment_us,"original":app.stage.original_us,"original_draw":app.stage.original_draw_us,"original_present":app.stage.original_present_us,"step_to_post_draw":wall,"redraw_other_inclusive":maxi(0,redraw-v.measured_us-app.stage.measured_us)})
        if interval>0:times.frame_interval=interval
    for key in times:add_sample(samples,key,int(times[key]))
func count_samples(counts:Dictionary,app)->void:
    var c=app.view.character_view
    var p=app.view.presenter
    var data:Dictionary={"history_samples":c.smoke_history_sample_calls,"windows":c.window_count,"particles":c.particles,"raster_calls":int(c.fighter_raster_calls[0])+int(c.fighter_raster_calls[1]),"crop_area":c.crop_area_pixels,"native_buffer_growths":c.native_buffer_growths,"active_layers":p.active_layers,"active_original":app.stage.original_active if graphical else 0}
    for key in data:add_sample(counts,key,int(data[key]))
func summarize(samples:Dictionary)->Dictionary:
    var summary:Dictionary={}
    for k in samples:summary[k]=stats(samples[k])
    return summary
func run_case(spec:Dictionary)->Dictionary:
    var app=make_app(spec)
    var samples:Dictionary={}
    var counts:Dictionary={}
    var passes:Array=[]
    var ref_hashes:Array=[]
    var ref_state:Array=[]
    var ref_final:String=""
    var contacts:Dictionary={}
    var visible_frames:int=0
    var native_calls:int=0
    var rejects:int=0
    for round in range(-1,rounds):
        configure(app,spec)
        var measured:bool=round>=0
        var local:Dictionary={}
        var last_start:int=0
        app.view.reference=not measured
        if graphical:
            await process_frame
            await RenderingServer.frame_post_draw
        for t in FRAMES:
            var c=app.view.character_view
            var before:int=c.fx.renderer.batch.accelerated_calls+c.fx_secondary.renderer.batch.accelerated_calls
            var before_reject:int=c.fx.renderer.batch.rejected_calls+c.fx_secondary.renderer.batch.rejected_calls
            if graphical:await process_frame
            var pair:Array=command_pair(spec,t)
            var frame_start:int=Time.get_ticks_usec()
            var interval:int=frame_start-last_start if last_start>0 else 0
            last_start=frame_start
            app.world.step(pair[0],pair[1])
            var sim:int=Time.get_ticks_usec()-frame_start
            var state:PackedByteArray=app.world.save() if not measured else PackedByteArray()
            var start:int=Time.get_ticks_usec()
            app.view.update_presentation(app.world)
            app.view.update_motion_fx(app.world)
            var prepare:int=Time.get_ticks_usec()-start
            start=Time.get_ticks_usec()
            if graphical:app.redraw()
            else:app.view.render(app.world)
            var redraw:int=Time.get_ticks_usec()-start
            if graphical:await RenderingServer.frame_post_draw
            var wall:int=Time.get_ticks_usec()-frame_start
            check(app.view.valid and app.view.character_active,"Real 792x420 Character frame missing: "+spec.id)
            if measured:
                native_calls+=c.fx.renderer.batch.accelerated_calls+c.fx_secondary.renderer.batch.accelerated_calls-before
                rejects+=c.fx.renderer.batch.rejected_calls+c.fx_secondary.renderer.batch.rejected_calls-before_reject
                if c.behind.content_bounds().has_area() or c.front.content_bounds().has_area():visible_frames+=1
                if spec.variant=="B":check(c.particles==0 and c.window_count==0,"B still draws ambient")
                collect(samples,app,sim,prepare,redraw,wall,interval)
                count_samples(counts,app)
                add_sample(local,"step_view",sim+app.view.measured_us)
                if graphical and interval>0:add_sample(local,"frame_interval",interval)
            else:
                check(state==app.world.save(),"Presentation mutated world: "+spec.id)
                ref_state.append(digest(state))
                ref_hashes.append(app.view.pixel_hash)
                if t in [36,90,150]:
                    var im:Image=app.sprite.texture.get_image() if graphical else null
                    if im!=null:im.save_png(out.path_join(spec.variant+"-"+spec.id+"-"+str(spec.block)+"-"+str(t)+".png"))
        var final:String=digest(app.world.save())
        if measured:
            check(final==ref_final,"Final world hash changed: "+spec.id)
            passes.append(summarize(local))
        else:
            ref_final=final
            for event in app.world.contacts:
                var label:String=str(event.get("attack",""))+"/"+str(event.get("result",""))
                contacts[label]=int(contacts.get(label,0))+1
    app.view.reference=false
    if spec.id=="ordinary":check(int(contacts.get("cross/hit",0))>0,"Ordinary hit trace did not hit")
    if spec.id=="bolt":check(int(contacts.get("energy_bolt/hit",0))==1,"Bolt trace did not hit")
    if spec.id=="electric_trade":check(int(contacts.get("electric_breakthrough/hit",0))==2,"Trade trace did not hit twice")
    if spec.id=="vortex_miss":check(int(contacts.get("vortex_orb/miss",0))==1,"Vortex miss trace not observed")
    if graphical:
        var capture:Image=root.get_texture().get_image()
        if capture!=null:check(capture.save_png(out.path_join(spec.variant+"-"+spec.id+"-"+str(spec.block)+".png"))==OK,"Capture failed: "+spec.id)
    var result:Dictionary={"case":spec.id,"variant":spec.variant,"block":spec.block,"visible_frames":visible_frames,"native_calls":native_calls,"native_rejects":rejects,"spec":spec,"contacts":contacts,"timings_us":summarize(samples),"counts":{},"passes":passes,"reference_world_sha256":digest(JSON.stringify(ref_state).to_utf8_buffer()),"reference_rgba_sha256":digest(JSON.stringify(ref_hashes).to_utf8_buffer()),"reference_frames":ref_hashes.size(),"final_world_sha256":ref_final}
    for key in counts:
        var st:Dictionary=stats(counts[key])
        result.counts[key]={"n":st.n,"p50":st.p50_us,"p95":st.p95_us,"p99":st.p99_us,"max":st.max_us,"mean":st.mean_us}
    check(rejects==0,"Unexpected native rejection")
    if spec.variant!="B":check(visible_frames>0 and native_calls>0,"Ambient not visible or native not used: "+spec.variant)
    else:check(visible_frames==0 and native_calls==0,"B ambient still visible")
    app.queue_free()
    await process_frame
    print("ABCD case ",spec.variant," ",spec.block," ",spec.id," ",JSON.stringify({"step_view":result.timings_us.step_view,"smoke":result.timings_us.smoke_total,"frame_interval":result.timings_us.get("frame_interval",{}),"contacts":contacts}))
    return result
func live_demo()->Dictionary:
    var app=make_app(CASES[1])
    configure(app,CASES[1])
    app.paused=false
    app.demo=true
    app.set_process(true)
    for i in 60:await process_frame
    var times:Array=[]
    var last:int=Time.get_ticks_usec()
    var first:int=last
    var tick:int=app.world.tick
    var draws:int=app.view.calls
    for i in 180:
        await process_frame
        var now:int=Time.get_ticks_usec()
        times.append(now-last)
        last=now
    var elapsed:int=last-first
    var result:Dictionary={"frames":180,"elapsed_us":elapsed,"frame_interval_us":stats(times),"ticks":app.world.tick-tick,"redraws":app.view.calls-draws,"ticks_per_second":float(app.world.tick-tick)*1000000./elapsed,"redraws_per_second":float(app.view.calls-draws)*1000000./elapsed}
    check(app.world.tick>tick and app.view.calls>draws,"Live demo did not advance")
    app.set_process(false)
    app.queue_free()
    await process_frame
    return result
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()<1:
        push_error("Output directory required")
        quit(2)
        return
    out=args[0]
    rounds=1
    if args.size()>1:variants=args[1].split(",")
    if "C" in variants:
        var profile=preload("res://lab/character_vfx/profile.gd")
        replacement=profile.load_profile("res://tests/astra_abcd_c.json")
        var original:Dictionary=profile.load_profile("res://lab/character_vfx/profiles/control_fx.json")
        if replacement.is_empty() or replacement.attachments!=original.attachments:
            push_error("Replacement invalid or attachments changed")
            quit(2)
            return
    DirAccess.make_dir_recursive_absolute(out)
    graphical=DisplayServer.get_name()!="headless"
    Engine.max_fps=0
    if graphical:DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    check(ClassDB.class_exists("PixelFXBodyRaster") and ClassDB.class_exists("PixelFXOriginal"),"Required native classes missing")
    var results:Array=[]
    var block:int=0
    for variant in variants:
        for original in CASES:
            if not original.id in ["idle","ordinary","electric_trade"]:continue
            if graphical and original.id=="idle":continue
            var spec:Dictionary=original.duplicate()
            spec.variant=variant
            spec.block=block
            results.append(await run_case(spec))
        block+=1
    var reference:Dictionary={}
    var pixels:Dictionary={}
    for r in results:
        var key:String=r.case
        if not reference.has(key):reference[key]=r.reference_world_sha256
        check(r.reference_world_sha256==reference[key],"State changed "+key)
        var pk:String=key+"/"+r.variant
        if pixels.has(pk):check(pixels[pk]==r.reference_rgba_sha256,"Same variant pixels changed "+pk)
        pixels[pk]=r.reference_rgba_sha256
    for key in reference:
        if pixels.has(key+"/A") and pixels.has(key+"/B"):check(pixels[key+"/A"]!=pixels[key+"/B"],"A/B no visual difference")
        if pixels.has(key+"/C") and pixels.has(key+"/B"):check(pixels[key+"/C"]!=pixels[key+"/B"],"C invisible")
    var live:Dictionary={}
    var report:Dictionary={"schema":1,"mode":"graphical" if graphical else "headless","engine":Engine.get_version_info(),"display":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name(),"vsync":DisplayServer.window_get_vsync_mode() if graphical else -1,"warmup_frames_per_case":FRAMES,"frames_per_pass":FRAMES,"rounds":rounds,"results":results,"live_demo":live,"failures":errors}
    var file:=FileAccess.open(out.path_join("metrics.json"),FileAccess.WRITE)
    if file==null:
        push_error("Cannot write benchmark results")
        quit(2)
        return
    file.store_string(JSON.stringify(report,"  "))
    file.close()
    for msg in errors:push_error(msg)
    print("ASTRA benchmark failures: ",errors.size())
    quit(0 if errors.is_empty() else 1)
