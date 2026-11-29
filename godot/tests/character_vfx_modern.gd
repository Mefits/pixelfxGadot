extends SceneTree
## Independent Character VFX schema2 regression. Requires the modernized
## canonical runtime; old 9416477 is expected to reject schema2.
## --profile=<absolute fixture path> [--output=<absolute capture directory>]
const F=preload("res://lab/character_vfx/profile.gd")
const Runtime=preload("res://lab/character_vfx/runtime.gd")
const View=preload("res://lab/character_vfx/view.gd")
const S=preload("res://lab/character_vfx/sockets.gd")
const P=preload("res://addons/pixelfx/composer/preset.gd")
const Renderer=preload("res://addons/pixelfx/composer/renderer.gd")
const Painter=preload("res://addons/pixelfx/native/painter.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const UnifiedView=preload("res://lab/unified_010/view.gd")
const World=preload("res://lab/unified_motion/spatial_world.gd")
const LEGACY="res://lab/character_vfx/profiles/control_fx.json"
const DEFAULT_FIXTURE="res://lab/character_vfx/profiles/modern_demo_fx.json"
const W=396
const H=210
const SCALE=2
const ORIGIN=Vector2(198,198)
const FLOOR_Y=198.0
const PASSES=["behind_body","front_body"]
const BG=Color("#24313d")
var failures:Array[String]=[]
var checks:int=0
var output:String=""
var native_available:bool=false
var metrics:Dictionary={}

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok and not failures.has(label):
        failures.append(label)
        push_error("CHAR_VFX_MODERN "+label)

func close_num(a:Variant,b:Variant)->bool:
    return is_equal_approx(float(a),float(b))

func binding(profile:Dictionary,id:String)->Dictionary:
    for a in profile.ambient:
        if a.id==id:return a
    return {}

func only(profile:Dictionary,id:String)->Dictionary:
    var q:Dictionary=profile.duplicate(true)
    q.ambient=[binding(q,id)]
    q.attachments=[]
    return q

func invalid(d:Dictionary,label:String)->void:
    check(not F.problem(d).is_empty(),"Profile rejects "+label)
    var r=Runtime.new()
    check(not r.configure(d,"control"),"Runtime rejects "+label)

func validate(profile:Dictionary,legacy:Dictionary)->void:
    check(F.problem(profile).is_empty(),"schema2 fixture: "+F.problem(profile))
    check(F.problem(legacy).is_empty() and legacy.schema==1,"legacy schema1 valid")
    if not F.problem(profile).is_empty():return
    var q:Dictionary=profile.duplicate(true)
    q.schema=3
    invalid(q,"unsupported schema")
    q=profile.duplicate(true)
    q.extra=true
    invalid(q,"unknown root key")
    q=profile.duplicate(true)
    q.ambient[0].extra=true
    invalid(q,"unknown binding key")
    q=profile.duplicate(true)
    q.ambient[0].socket="not_a_socket"
    invalid(q,"unknown source socket")
    q=profile.duplicate(true)
    q.ambient[1].target_socket="not_a_socket"
    invalid(q,"unknown target socket")
    q=profile.duplicate(true)
    q.ambient[1].erase("target_socket")
    invalid(q,"target anchor without target socket")
    q=profile.duplicate(true)
    binding(q,"aimed_beam").erase("target_socket")
    invalid(q,"aimed beam without target socket")
    q=profile.duplicate(true)
    binding(q,"aimed_tendril").erase("target_socket")
    invalid(q,"aimed tendril without target socket")
    q=profile.duplicate(true)
    binding(q,"aimed_beam").preset.layers[0].anchor="target"
    invalid(q,"target anchor aims at itself")
    q=profile.duplicate(true)
    binding(q,"ribbon_trail").preset.layers[0].follow=true
    invalid(q,"trail follow")
    q=profile.duplicate(true)
    q.ambient[0].preset.layers[0].unexpected=true
    invalid(q,"unknown layer key")
    q=profile.duplicate(true)
    q.ambient[0].preset.layers[0].emitter.unexpected=true
    invalid(q,"unknown emitter key")
    q=profile.duplicate(true)
    q.ambient[1].id=q.ambient[0].id
    invalid(q,"duplicate binding id")
    q=profile.duplicate(true)
    q.ambient[0].preset.layers[0].anchor="hand"
    invalid(q,"unmapped Composer anchor")
    q=profile.duplicate(true)
    q.ambient[0].preset.layers[0].collision=true
    invalid(q,"ambient collision")
    q=profile.duplicate(true)
    q.ambient[0].preset.layers[0].emitter.rate=65
    invalid(q,"emitter over budget")
    q=profile.duplicate(true)
    q.ambient[0].preset.layers[0].emitter.shape="unknown"
    invalid(q,"bad emitter shape")
    q=profile.duplicate(true)
    q.ambient[0].playback.period=0.0
    invalid(q,"zero loop period")
    q=profile.duplicate(true)
    q.ambient[0].playback.period=.2
    invalid(q,"excess overlap")
    q=profile.duplicate(true)
    q.ambient[0].transform.scale=4.1
    invalid(q,"scale outside range")
    q=profile.duplicate(true)
    q.ambient[0].transform.offset=[0,0]
    invalid(q,"malformed transform")
    q=profile.duplicate(true)
    q.ambient[0].preset.layers[0].size=INF
    invalid(q,"nonfinite size")
    q=only(profile,"origin_sparks")
    var template:Dictionary=q.ambient[0]
    q.ambient=[]
    for i in 32:
        var copy:Dictionary=template.duplicate(true)
        copy.id="excess_"+str(i)
        copy.enabled=false
        q.ambient.append(copy)
    invalid(q,"aggregate overlap including disabled bindings")
    q=legacy.duplicate(true)
    q.ambient[0].preset.layers[0].glow=.5
    invalid(q,"schema1 glow remains rejected")
    q=legacy.duplicate(true)
    q.ambient[0].target_socket="hand_far"
    invalid(q,"schema1 new field remains rejected")
    q=profile.duplicate(true)
    q.schema=1
    invalid(q,"modern preset on legacy schema")
    var r=Runtime.new()
    check(not r.configure(profile,"wrong_id"),"character mismatch")
    check(not r.configure(profile,"control",30),"wrong simulation rate")
    var bytes:PackedByteArray=var_to_bytes(profile)
    check(r.configure(profile,"control"),"strict configure")
    check(var_to_bytes(profile)==bytes,"configure source immutable")
    var prior:PackedByteArray=var_to_bytes([r.data,r.compiled,r.enabled])
    check(not r.configure(q,"control") and prior==var_to_bytes([r.data,r.compiled,r.enabled]),"invalid configure atomic")
    for a in profile.ambient:
        if not r.compiled.has(a.id):check(false,"compiled "+a.id);continue
        var source:Dictionary=a.preset.layers[0]
        var scaled:Dictionary=r.compiled[a.id].layers[0]
        var scale:float=float(a.transform.scale)
        check(P.valid(r.compiled[a.id]),"scaled preset valid "+a.id)
        for key in ["size","end_size","speed","end_speed","x","y","gravity"]:
            check(close_num(scaled[key],float(source[key])*scale),"scaled "+a.id+"/"+key)
        for key in ["duration","start","angle","spread","alpha","end_alpha","glow","count","follow","anchor"]:
            check(scaled[key]==source[key],"dimensionless "+a.id+"/"+key)
        if source.has("emitter"):
            check(close_num(scaled.emitter.radius,float(source.emitter.radius)*scale),"scaled emitter radius "+a.id)
            for key in ["rate","life","life_jitter","shape"]:
                check(scaled.emitter[key]==source.emitter[key],"emitter invariant "+a.id+"/"+key)
        if source.has("trail"):
            for key in ["break_distance","jitter"]:
                check(close_num(scaled.trail[key],float(source.trail[key])*scale),"scaled trail "+key)
            for key in ["rate","life","style"]:
                check(scaled.trail[key]==source.trail[key],"trail invariant "+key)
        if source.has("organic"):
            for key in ["length","wave"]:
                check(close_num(scaled.organic[key],float(source.organic[key])*scale),"scaled organic "+key)
            for key in ["arms","frequency","taper","pulse","stretch","aim"]:
                check(scaled.organic[key]==source.organic[key],"organic invariant "+key)
        if source.has("field"):
            for key in ["thickness","length"]:
                check(close_num(scaled.field[key],float(source.field[key])*scale),"scaled field "+key)
            for key in ["aspect","rotation","distortion","aim"]:
                check(scaled.field[key]==source.field[key],"field invariant "+key)
        for channel in source.get("curves",{}):
            for i in source.curves[channel].size():
                check(close_num(scaled.curves[channel][i][0],source.curves[channel][i][0]),"curve time invariant "+channel)
                var factor:float=scale if channel in ["size","speed"] else 1.0
                check(close_num(scaled.curves[channel][i][1],float(source.curves[channel][i][1])*factor),"curve value "+channel)
    # Scaling must clamp even if a maximal aggregate would fail admission.
    for a in profile.ambient:
        check(P.valid(F.scaled(a.preset,4.0)),"scaled clamp valid "+a.id)
    var edge:Dictionary=binding(profile,"ribbon_trail").preset.duplicate(true)
    edge.layers[0].size=80.0
    edge.layers[0].trail.break_distance=120.0
    edge.layers[0].trail.jitter=12.0
    edge=F.scaled(edge,4.0)
    check(edge.layers[0].size==80.0 and edge.layers[0].trail.break_distance==120.0 and edge.layers[0].trail.jitter==12.0,"scale clamps trail geometry")
    check(var_to_bytes(profile)==bytes,"scaling source immutable")

## Solved-socket fixtures, not a second rig or simulation. Stable IDs,
## moving emission origin and separately moving target; actor positions
## are disjoint so accidental cross-actor provider reuse is visible.
func sockets(tick:int,slot:int,corrected:bool=false,static_source:bool=false,target_mode:int=0)->Dictionary:
    var x:float=(-105.0 if slot==0 else 75.0)+(0.0 if static_source else float(tick)*.25)
    var y:float=-100.0+(0.0 if static_source else float(tick%7)*.15)
    if corrected and tick>=48:
        x+=12.0
        y-=7.0
    var base:=Vector3(x,y,0)
    var result:Dictionary={}
    for id in S.JOINTS+S.DERIVED:
        result[id]={"position":base,"basis":Basis.IDENTITY}
    result.head.position=base+Vector3(0,-17,0)
    result.shoulder_near.position=base+Vector3(-8,3,3)
    result.shoulder_surface_near.position=base+Vector3(-8,2,3)
    result.shoulder_surface_far.position=base+Vector3(8,2,-3)
    result.hand_near.position=base+Vector3(5,8,3)
    result.hand_far.position=base+Vector3(52 if target_mode==0 else 5,8 if target_mode==0 else -40,-3)
    return result

func new_runtime(profile:Dictionary,scalar:bool=false):
    var r=Runtime.new()
    if not r.configure(profile,"control"):
        check(false,"runtime configure "+profile.id)
        return null
    if scalar:r.renderer.enable_acceleration(false)
    return r

func record_range(r,slot:int,start:int,end:int,corrected:bool=false,static_source:bool=false,target_mode:int=0)->void:
    for t in range(start,end+1):r.record(t,sockets(t,slot,corrected,static_source,target_mode))

func snapshot(r,tick:int,pass_id:String)->Dictionary:
    var painter=Painter.new(W,H)
    painter.track_bounds=true
    var calls:int=r.renderer.batch.accelerated_calls+r.renderer.bolt.accelerated_calls
    var rejects:int=r.renderer.batch.rejected_calls+r.renderer.bolt.rejected_calls
    r.draw(painter,pass_id,tick,ORIGIN,FLOOR_Y)
    var result:Dictionary={"color":painter.rgba_bytes(),"light":painter.rgba_bytes(true),
        "color_count":painter.color.size()-painter.color.count(0),"light_count":painter.light.size()-painter.light.count(0),
        "particles":r.particles,"windows":r.active_windows,"calls":r.renderer.batch.accelerated_calls+r.renderer.bolt.accelerated_calls-calls,
        "rejects":r.renderer.batch.rejected_calls+r.renderer.bolt.rejected_calls-rejects,"painter":painter}
    check(result.rejects==0,"native rejection "+pass_id)
    check(r.renderer.batch.pending_configs.is_empty() and not r.renderer.batch.recording,"finished pass "+pass_id)
    return result

func equal_pixels(a:Dictionary,b:Dictionary)->bool:
    return a.color==b.color and a.light==b.light and a.particles==b.particles and a.windows==b.windows

func pair_snapshot(r,tick:int)->Array:
    return [snapshot(r,tick,PASSES[0]),snapshot(r,tick,PASSES[1])]

func equal_pair(a:Array,b:Array)->bool:
    return equal_pixels(a[0],b[0]) and equal_pixels(a[1],b[1])

func opaque_canvas()->Image:
    var im:=Image.create(W*SCALE,H*SCALE,false,Image.FORMAT_RGBA8)
    im.fill(BG)
    return im

func capture(view,frame:Dictionary,label:String)->void:
    if output.is_empty():return
    var im:Image=opaque_canvas()
    view.composite(im,frame.painter)
    check(im.save_png(output.path_join(label+".png"))==OK,"save "+label)

func history_and_parity(profile:Dictionary,view)->void:
    var r=new_runtime(profile)
    var scalar=new_runtime(profile,true)
    if r==null or scalar==null:return
    native_available=r.renderer.accelerated
    check(native_available,"native raster available")
    var expected:Dictionary={}
    var last_tick:int=96
    var sample_ticks=[36,48,72,84,96]
    for t in range(last_tick+1):
        var pose:Dictionary=sockets(t,0)
        r.record(t,pose)
        scalar.record(t,pose)
        if not t in sample_ticks:continue
        var a:Array=pair_snapshot(r,t)
        var b:Array=pair_snapshot(scalar,t)
        check(equal_pair(a,b),"native/scalar exact tick "+str(t))
        for i in 2:
            check(a[i].color_count>0 and a[i].light_count>0 and a[i].windows>0,"visible pass "+str(t)+"/"+PASSES[i])
            if native_available:check(a[i].calls>0,"real native batch "+PASSES[i])
            check(b[i].calls==0,"real scalar backend "+PASSES[i])
        expected[t]=a
    check(equal_pair(pair_snapshot(r,last_tick),expected[last_tick]),"same tick deterministic")
    var origin_before:Dictionary=r.sample("aimed_beam",float(last_tick)/60.0)
    var target_before:Dictionary=r.sample("aimed_beam",float(last_tick)/60.0,"target")
    var expected_source:Dictionary=S.transform(sockets(last_tick,0).hand_near,binding(profile,"aimed_beam").transform)
    check(not origin_before.is_empty() and Vector3(origin_before.position)==Vector3(expected_source.position),"transformed origin sample")
    check(not target_before.is_empty() and Vector3(target_before.position)==Vector3(sockets(last_tick,0).hand_far.position),"raw target sample")
    r.record(last_tick,sockets(last_tick,0,false,false,1))
    var moved_target:Array=pair_snapshot(r,last_tick)
    check(equal_pixels(moved_target[0],expected[last_tick][0]),"target-only correction leaves behind exact")
    check(not equal_pixels(moved_target[1],expected[last_tick][1]),"target-only same tick correction changes front")
    check(r.sample("aimed_beam",float(last_tick)/60.0)==origin_before,"target correction leaves origin history")
    r.record(last_tick,sockets(last_tick,0))
    check(equal_pair(pair_snapshot(r,last_tick),expected[last_tick]),"same tick correction restore exact")
    # Rewind before loop boundary; ensure discarded future history cannot
    # survive, then replay identical and corrected socket streams.
    for t in range(48,last_tick+1):
        r.record(t,sockets(t,0))
        if t in sample_ticks:check(equal_pair(pair_snapshot(r,t),expected[t]),"rollback replay exact "+str(t))
    var fresh=new_runtime(profile)
    if fresh==null:return
    record_range(fresh,0,0,last_tick,true)
    record_range(r,0,48,last_tick,true)
    var corrected:Array=pair_snapshot(r,last_tick)
    check(equal_pair(corrected,pair_snapshot(fresh,last_tick)),"corrected rollback matches clean replay")
    check(not equal_pair(corrected,expected[last_tick]),"correction changes actual render")
    var middle:Dictionary=r.sample("aimed_beam",95.5/60.0,"target")
    var a95:Vector3=sockets(95,0,true).hand_far.position
    var a96:Vector3=sockets(96,0,true).hand_far.position
    check(not middle.is_empty() and Vector3(middle.position).distance_to(a95.lerp(a96,.5))<.0001,"interpolated target history")
    capture(view,corrected[0],"corrected-behind")
    capture(view,corrected[1],"corrected-front")
    metrics.replay_ticks=sample_ticks
    metrics.native_available=native_available

func individual(profile:Dictionary,view)->void:
    for a in profile.ambient:
        var r=new_runtime(only(profile,a.id))
        if r==null:continue
        record_range(r,0,0,42)
        var visible:Dictionary=snapshot(r,42,a.render_pass)
        check(visible.color_count>0 and visible.light_count>0,"individual visible "+a.id)
        check(visible.windows>0,"individual window "+a.id)
        var other:String=PASSES[1] if a.render_pass==PASSES[0] else PASSES[0]
        var blank:Dictionary=snapshot(r,42,other)
        check(blank.color_count==0 and blank.light_count==0 and blank.windows==0,"isolated render pass "+a.id)
        check(r.set_enabled(a.id,false),"disable "+a.id)
        blank=snapshot(r,42,a.render_pass)
        check(blank.color_count==0 and blank.light_count==0 and blank.windows==0,"disabled empty "+a.id)
        r.set_enabled(a.id,true)
        check(equal_pixels(snapshot(r,42,a.render_pass),visible),"reenable exact "+a.id)
        capture(view,visible,a.id)
        metrics[a.id]={"color_pixels":visible.color_count,"light_pixels":visible.light_count,"particles":visible.particles,"windows":visible.windows}
        if a.id=="ribbon_trail":
            var static_r=new_runtime(only(profile,a.id))
            if static_r!=null:
                record_range(static_r,0,0,42,false,true)
                # Source is exactly stationary, so the trail cannot invent a segment.
                var static_image:Dictionary=snapshot(static_r,42,a.render_pass)
                check(static_image.color_count==0 and static_image.light_count==0,"static anchor has no trail")
        if a.has("target_socket"):
            var moved=new_runtime(only(profile,a.id))
            if moved!=null:
                record_range(moved,0,0,42,false,false,1)
                check(not equal_pixels(snapshot(moved,42,a.render_pass),visible),"target socket changes "+a.id)
            var missing:Dictionary=sockets(42,0)
            missing.erase(a.target_socket)
            r.record(42,missing)
            var absent:Dictionary=snapshot(r,42,a.render_pass)
            check(a.target_socket in r.missing and absent.color_count==0 and absent.light_count==0,"missing target no fabricated geometry "+a.id)
            var exact:Dictionary=r.sample(a.id,41./60.,"target")
            var expected_target:Vector3=sockets(41,0)[a.target_socket].position
            check(not exact.is_empty() and Vector3(exact.position)==expected_target,"exact tick independent of missing next "+a.id)
            check(r.sample_position(a.id,41./60.,Vector3.INF,"target")==expected_target,"exact position independent of missing next "+a.id)
            check(r.sample(a.id,41.5/60.,"target").is_empty(),"fractional sample rejects missing neighbor "+a.id)
            r.record(42,sockets(42,0))
            check(equal_pixels(snapshot(r,42,a.render_pass),visible),"correct missing target same tick "+a.id)
        if a.id=="ribbon_trail":
            check(snapshot(r,41,a.render_pass).color_count==0,"stale tick no modern draw")
            r.record(60,sockets(60,0))
            check(snapshot(r,60,a.render_pass).color_count==0,"gap does not fabricate trail history")

func all_types(profile:Dictionary)->void:
    var tested:int=0
    for kind in P.TYPES:
        var q:Dictionary=only(profile,"origin_sparks")
        var a:Dictionary=q.ambient[0]
        a.id="type_"+kind
        a.transform.scale=1.0
        a.target_socket="hand_far"
        a.playback={"mode":"one_shot","phase":0.0,"period":0.0}
        var l:Dictionary=P.layer(kind)
        l.anchor="origin"
        l.follow=kind!="trail"
        l.collision=false
        l.duration=.9
        l.size=4.0
        l.end_size=6.0
        l.count=2
        l.angle=0.0
        l.gravity=0.0
        l.glow=.2
        if kind=="trail":
            l.trail.rate=16.0
            l.trail.life=.3
        if kind in P.ORGANIC_TYPES:
            l.organic.arms=1.0
            l.organic.length=12.0
            l.organic.wave=2.0
        if kind in P.FIELD_TYPES:
            l.field.length=20.0
            l.field.thickness=1.0
        a.preset={"schema":1,"name":kind,"seed":1189,"layers":[l]}
        var n=new_runtime(q)
        var s=new_runtime(q,true)
        if n==null or s==null:continue
        record_range(n,0,0,27)
        record_range(s,0,0,27)
        var actual:Dictionary=snapshot(n,27,a.render_pass)
        var reference:Dictionary=snapshot(s,27,a.render_pass)
        check(actual.color_count>0 or actual.light_count>0,"type visible "+kind)
        check(equal_pixels(actual,reference),"type native/scalar parity "+kind)
        if n.renderer.accelerated:check(actual.calls>0,"type actual acceleration "+kind)
        check(reference.calls==0,"type scalar "+kind)
        tested+=1
    metrics.types_tested=tested
    check(tested==P.TYPES.size(),"all Composer type families tested")

func additive(view)->void:
    # Glow-only buffer: no color coverage. The real view compositor must
    # process light outside any color crop, not merely test painter.light.
    var p=Painter.new(W,H)
    p.track_bounds=true
    p.glow(72,70,12,0xff4080ff,.8)
    check(p.color.count(0)==p.color.size() and p.light.count(0)<p.light.size(),"light-only fixture")
    var im:Image=opaque_canvas()
    var before:PackedByteArray=im.get_data()
    var oracle:PackedByteArray=before.duplicate()
    for i in p.light.size():
        var value:int=p.light[i]
        if (value&0xffffff)==0:continue
        var x:int=i%W
        var y:int=floori(float(i)/W)
        for dy in SCALE:
            for dx in SCALE:
                var at:int=((y*SCALE+dy)*(W*SCALE)+x*SCALE+dx)*4
                for channel in 3:oracle[at+channel]=mini(255,int(oracle[at+channel])+((value>>(8*channel))&255))
                oracle[at+3]=255
    view.composite(im,p)
    check(im.get_data()!=before,"additive light visible on final image")
    check(im.get_data()==oracle,"exact saturating additive RGB, including light-only coverage")
    if ClassDB.class_exists("PixelFXRaster"):
        check(view.light_native_used,"real native light compositor")
    # The exposed scalar switch must render the same light contribution.
    var scalar_image:Image=opaque_canvas()
    view.native_light_compositor_enabled=false
    view.composite(scalar_image,p)
    view.native_light_compositor_enabled=true
    check(scalar_image.get_data()==im.get_data(),"light compositor scalar/native parity")
    if not output.is_empty():check(im.save_png(output.path_join("light-only.png"))==OK,"save light only")

func legacy_oracle(legacy:Dictionary,view)->void:
    if legacy.is_empty():return
    var a:Dictionary=binding(legacy,"head_haze")
    if a.is_empty():check(false,"legacy default head haze");return
    var r=new_runtime(only(legacy,"head_haze"))
    if r==null:return
    var tick:int=36
    record_range(r,0,0,tick)
    var actual:Dictionary=snapshot(r,tick,a.render_pass)
    var reference=Renderer.new()
    reference.enable_acceleration(false)
    var p=Painter.new(W,H)
    var preset:Dictionary
    # The legacy head haze at scale 1 and tick 36 is one origin-only
    # cycle. Independent direct Composer call, exact old seed contract.
    preset=a.preset.duplicate(true)
    preset.seed=RNG.hash32([int(preset.seed),str(a.id).hash(),0])&0x7fffffff
    var provider:Callable=func(_name:String,t:float)->Vector2:
        var f:float=clampf(t*60.0,0.0,float(tick))
        var lo:int=floori(f)
        var hi:int=mini(tick,lo+1)
        var sa:Dictionary=S.transform(sockets(lo,0)[a.socket],a.transform)
        var sb:Dictionary=S.transform(sockets(hi,0)[a.socket],a.transform)
        return S.project(Vector3(sa.position).lerp(Vector3(sb.position),f-float(lo)),ORIGIN)
    reference.render(p,preset,float(tick)/60.0,{},FLOOR_Y,provider,false)
    check(actual.color==p.rgba_bytes() and actual.light==p.rgba_bytes(true) and actual.particles==reference.particles,"legacy default head haze exact direct Composer oracle")
    capture(view,actual,"legacy-head-haze")
    var full=new_runtime(legacy)
    if full==null:return
    record_range(full,0,0,42)
    var pair:Array=pair_snapshot(full,42)
    check(pair[0].color_count>0 and pair[1].color_count>0 and pair[0].light_count==0 and pair[1].light_count==0,"legacy defaults remain visible and nonadditive")
    check(not full.attachments(42).is_empty(),"legacy wing pair retained")

func actor_passes(profile:Dictionary,view)->void:
    if not view.has_method("configure_sidecar"):
        check(false,"View.configure_sidecar missing")
        return
    var configured:bool=view.configure_sidecar(profile)
    check(configured,"View configure_sidecar schema2")
    if not configured:return
    view.configure_camera(0.0,SCALE,H*SCALE,int(FLOOR_Y*SCALE))
    record_range(view.fx,0,0,42)
    record_range(view.fx_secondary,1,0,42)
    view.decorated=true
    view.world_tick=42
    var old_primary=view.fx
    var old_secondary=view.fx_secondary
    var bad:Dictionary=profile.duplicate(true)
    bad.ambient[0].socket="invalid"
    check(not view.configure_sidecar(bad) and is_same(view.fx,old_primary) and is_same(view.fx_secondary,old_secondary) and view.world_tick==42,"invalid view selection preserves both actors and history")
    var combined:Image=opaque_canvas()
    view.draw_pass(combined,"behind_body")
    var behind:PackedByteArray=combined.get_data()
    check(behind!=opaque_canvas().get_data(),"both actor behind pass visible")
    # Opaque proxy body rectangles isolate pass ownership. Actual effect
    # pixels are produced by Godot; this is not a visual body-render gate.
    combined.fill_rect(Rect2i(160,160,140,90),Color("#566777"))
    combined.fill_rect(Rect2i(520,160,140,90),Color("#765c50"))
    var bodies:PackedByteArray=combined.get_data()
    view.draw_pass(combined,"front_body")
    check(combined.get_data()!=bodies,"both actor front pass visible")
    var full:PackedByteArray=combined.get_data()
    var repeat:Image=opaque_canvas()
    view.draw_pass(repeat,"behind_body")
    repeat.fill_rect(Rect2i(160,160,140,90),Color("#566777"))
    repeat.fill_rect(Rect2i(520,160,140,90),Color("#765c50"))
    view.draw_pass(repeat,"front_body")
    check(repeat.get_data()==full,"two actors same tick exact")
    for a in profile.ambient:view.fx_secondary.set_enabled(a.id,false)
    var one:Image=opaque_canvas()
    view.draw_pass(one,"behind_body")
    one.fill_rect(Rect2i(160,160,140,90),Color("#566777"))
    one.fill_rect(Rect2i(520,160,140,90),Color("#765c50"))
    view.draw_pass(one,"front_body")
    check(one.get_data()!=full,"secondary actor independently disabled")
    for a in profile.ambient:view.fx_secondary.set_enabled(a.id,true)
    var restored:Image=opaque_canvas()
    view.draw_pass(restored,"behind_body")
    restored.fill_rect(Rect2i(160,160,140,90),Color("#566777"))
    restored.fill_rect(Rect2i(520,160,140,90),Color("#765c50"))
    view.draw_pass(restored,"front_body")
    check(restored.get_data()==full,"secondary actor restore exact")
    if not output.is_empty():
        check(combined.save_png(output.path_join("two-actors-passes.png"))==OK,"capture two actors")
        check(one.save_png(output.path_join("one-actor-passes.png"))==OK,"capture one actor")
    metrics.two_actor_windows=view.window_count

func unified_image(profile:Dictionary)->void:
    # Real Unified combat bodies and real presentation seam, only a short
    # deterministic sequence. No external visual mockup or separate engine.
    var v=UnifiedView.new()
    v.extended=true
    v.character_enabled=true
    v.character_decorate=true
    v.character_ready=v.character_view.setup()
    check(v.character_ready,"Unified character setup")
    if not v.character_ready:return
    check(v.character_view.configure_sidecar(profile),"Unified modern sidecar")
    if v.character_view.sidecar.id!=profile.id:return
    var w=World.new(96.0)
    var im:Image
    for i in 30:
        w.step({"forward":true} if i<12 else {},{})
        var before:PackedByteArray=w.save()
        im=v.render(w)
        check(im!=null and not im.is_empty(),"Unified modern render")
        check(before==w.save(),"Unified presentation preserves gameplay bytes")
        if im==null:return
    var reference:PackedByteArray=im.get_data()
    var repeat:Image=v.render(w,false)
    check(repeat!=null and repeat.get_data()==reference,"Unified same tick deterministic")
    v.character_decorate=false
    var disabled:Image=v.render(w,false)
    check(disabled!=null and disabled.get_data()!=reference,"Unified real characters VFX toggle")
    if not output.is_empty():
        check(im.save_png(output.path_join("unified-modern.png"))==OK,"capture Unified actual bodies")
        if disabled!=null:check(disabled.save_png(output.path_join("unified-disabled.png"))==OK,"capture Unified disabled")

func _run()->void:
    var fixture:String=DEFAULT_FIXTURE
    var args:PackedStringArray=OS.get_cmdline_user_args()
    var skip_next:bool=false
    for i in args.size():
        if skip_next:
            skip_next=false
            continue
        var arg:String=args[i]
        if arg.begins_with("--profile="):fixture=arg.trim_prefix("--profile=")
        elif arg=="--profile" and i+1<args.size():
            fixture=args[i+1]
            skip_next=true
        elif arg.begins_with("--output="):output=arg.trim_prefix("--output=")
        elif arg=="--output" and i+1<args.size():
            output=args[i+1]
            skip_next=true
        elif not arg.begins_with("--") and output.is_empty():output=arg
    if not output.is_empty():check(DirAccess.make_dir_recursive_absolute(output)==OK,"output directory")
    var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(fixture))
    if not raw is Dictionary:
        check(false,"cannot read fixture "+fixture)
        _finish()
        return
    var profile:Dictionary=raw
    var legacy:Dictionary=F.load_profile(LEGACY)
    check(not legacy.is_empty(),"load legacy default")
    if legacy.is_empty():
        _finish()
        return
    check(F.load_profile(fixture)==profile,"load schema2 fixture")
    validate(profile,legacy)
    if not F.problem(profile).is_empty():
        _finish()
        return
    var view=View.new()
    check(view.setup(),"Character View setup")
    if not view.has_method("configure_sidecar") or not view.configure_sidecar(profile):
        check(false,"View configure_sidecar unavailable")
        _finish()
        return
    view.configure_camera(0.0,SCALE,H*SCALE,int(FLOOR_Y*SCALE))
    individual(profile,view)
    history_and_parity(profile,view)
    additive(view)
    legacy_oracle(legacy,view)
    actor_passes(profile,view)
    all_types(profile)
    unified_image(profile)
    _finish()

func _finish()->void:
    metrics.checks=checks
    metrics.failures=failures
    print("CHARACTER_VFX_MODERN ",JSON.stringify(metrics))
    print("CHARACTER_VFX_MODERN_FAILURES ",failures.size())
    quit(0 if failures.is_empty() else 1)
