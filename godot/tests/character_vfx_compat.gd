extends SceneTree
const V=preload("res://lab/character_vfx/view.gd")
const S=preload("res://lab/character_vfx/sockets.gd")
const F=preload("res://lab/character_vfx/profile.gd")
const R=preload("res://lab/character_vfx/runtime.gd")
const B=preload("res://lab/character_vfx/bridge.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const P=preload("res://lab/character_lab/profile.gd")
const Neutral=preload("res://lab/body_weighted_057.gd")
const Idle=preload("res://lab/spatial_lab/spatial_idle_013.gd")
const Training=preload("res://lab/training_control.gd")
const W=preload("res://lab/aura_study_003/world.gd")
const T=preload("res://lab/aura_study_003/trace.gd")
const G=preload("res://lab/aura_study_003/fist_geometry.gd")
var v=V.new()
var failures:Array[String]=[]
var metrics:Dictionary={}
var out:String=""
var frames:int=0
var overlap:int=0
var bad_depth:int=0
var near_visible:int=0
var far_visible:int=0
var max_windows:int=0
var max_particles:int=0
var crop_checks:int=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)
func stats(a:Array)->Dictionary:
    if a.is_empty():return {}
    a.sort()
    return {"p50_us":a[int(floor((a.size()-1)*.5))],"p95_us":a[int(ceil(a.size()*.95))-1],"p99_us":a[int(ceil(a.size()*.99))-1],"max_us":a.back()}
func capture(im:Image,name:String,t:int)->void:
    check(im!=null,"render "+v.last_error)
    if im==null:return
    check(im.save_png(out.path_join("%s-%03d.png"%[name,t]))==OK,"capture")
    frames+=1
    max_windows=maxi(max_windows,v.window_count)
    max_particles=maxi(max_particles,v.particles)
func validation()->void:
    check(F.problem(v.sidecar).is_empty(),"valid sidecar")
    for id in ["control","lean","broad","lean-layered"]:
        var p:Dictionary=P.load_profile("res://lab/character_lab/profiles/"+id+".json")
        check(not p.is_empty() and P.problem(p).is_empty(),"legacy "+id)
        var r=FK.new()
        var pose:Dictionary=Neutral.stance()
        r.evaluate_spatial(pose,FK.QUARTER)
        var before:PackedByteArray=var_to_bytes([r.joint_xyz,r.joint_basis,p])
        var prepared:Dictionary=v.bridge.prepare(r,pose,p)
        check(not prepared.is_empty(),"legacy bridge "+id)
        if not prepared.is_empty():
            check(prepared.parts==v.bridge.body.make(r,pose,p),"exact baseline mesh "+id)
            check(prepared.sockets.head.position==prepared.rig.point3("head"),"socket exact "+id)
        check(before==var_to_bytes([r.joint_xyz,r.joint_basis,p]),"rig and profile immutable")
    var x:Dictionary=v.sidecar.duplicate(true)
    x.ambient[0].socket="missing"
    check(not F.problem(x).is_empty(),"reject unknown socket")
    x=v.sidecar.duplicate(true)
    x.ambient[0].playback.period=0.
    check(not F.problem(x).is_empty(),"reject invalid period")
    x=v.sidecar.duplicate(true)
    x.ambient[1].id=x.ambient[0].id
    check(not F.problem(x).is_empty(),"reject duplicate id")
    x=v.sidecar.duplicate(true)
    x.ambient[0].preset.layers[0].glow=.5
    check(not F.problem(x).is_empty(),"unsupported light rejected")
    var r=R.new()
    check(not r.configure(v.sidecar,"another"),"reject profile mismatch")
func depth(prepared:Dictionary,tick:int)->void:
    v.fx.record(tick,prepared.sockets)
    var wings:Array=v.fx.attachments(tick)
    check(not wings.is_empty(),"wing mesh")
    check(prepared.parts.size()+wings.size()<=512,"primitive budget")
    var cfg:Dictionary=v.cfg_for(Vector3(prepared.sockets.hips.position).x,v.player_profile,true)
    cfg.outline=0
    var a:Dictionary=v.raster.render(cfg,prepared.parts)
    var b:Dictionary=v.raster.render(cfg,wings)
    var both:Array=prepared.parts.duplicate()
    both.append_array(wings)
    var c:Dictionary=v.raster.render(cfg,both)
    check(a.get("ok",false) and b.get("ok",false) and c.get("ok",false),"depth render")
    if not c.get("ok",false) or not a.get("ok",false) or not b.get("ok",false):return
    for i in c.part.size():
        if c.part[i]==100:near_visible+=1
        if c.part[i]==101:far_visible+=1
        if a.part[i]<=0 or b.part[i]<=0 or absf(a.depth[i]-b.depth[i])<.0001:continue
        overlap+=1
        if c.part[i]!=(a.part[i] if a.depth[i]>b.depth[i] else b.part[i]):bad_depth+=1
func turn()->void:
    v.reset()
    var r=FK.new()
    var idle=Idle.new()
    idle.mode=3
    idle.setup(Training.new().walker.pose)
    var costs:Array=[]
    var hash_at:PackedByteArray
    for t in 120:
        var a:Dictionary=idle.idle(t)
        check(a.accepted,"idle pose")
        var pose:Dictionary=idle.pose.duplicate(true)
        # A spatial turn plus authored idle motion and moving root.
        pose.root[0]+=8.*sin(float(t)*TAU/120.)
        r.evaluate_spatial(pose,roundi(float(t)*FK.TURN/120.))
        var before:PackedByteArray=var_to_bytes([r.joint_xyz,r.joint_basis])
        var stamp:int=Time.get_ticks_usec()
        var prepared:Dictionary=v.bridge.prepare(r,pose,v.player_profile)
        var im:Image=v.render(prepared,t)
        costs.append(Time.get_ticks_usec()-stamp)
        if im==null:check(false,"turn "+v.last_error);return
        check(before==var_to_bytes([r.joint_xyz,r.joint_basis]),"render rig immutable")
        check(v.fx.missing.is_empty(),"all sockets")
        for e in v.sidecar.ambient:
            var expected:Dictionary=S.transform(prepared.sockets[e.socket],e.transform)
            var actual:Dictionary=v.fx.sample(e.id,float(t)/60.)
            check(not actual.is_empty() and Vector3(actual.position).distance_to(expected.position)<.0001,"current socket "+e.id)
        if t%15==0:depth(prepared,t)
        if t%15==0:
            v.crop_raster=false
            var full:Image=v.render(prepared,t)
            v.crop_raster=true
            check(full!=null and full.get_data()==im.get_data(),"crop pixel parity")
            crop_checks+=1
        if t==90:
            hash_at=im.get_data()
            var repeat:Image=v.render(prepared,t)
            check(repeat!=null and repeat.get_data()==hash_at,"same tick exact raster")
            var wings:Array=v.fx.attachments(t)
            check(wings!=v.fx.attachments(t+10),"independent wing animation")
            var off:Dictionary=v.sidecar.duplicate(true)
            v.smoke_on=false
            v.wings_on=false
            var disabled:Image=v.render(prepared,t)
            check(disabled!=null and disabled.get_data()!=hash_at and v.fx.attachments(t).is_empty() and v.particles==0,"all decorative off")
            v.smoke_on=true
            v.wings_on=true
            v.sidecar.ambient[1].enabled=false
            var partial:Image=v.render(prepared,t)
            check(partial!=null and partial.get_data()!=hash_at and not v.fx.enabled["shoulder_near_haze"] and v.fx.enabled["head_haze"],"individual disable")
            v.sidecar=off
            var again:Image=v.render(prepared,t)
            check(again!=null and again.get_data()==hash_at,"toggle restore exact")
            capture(disabled,"off",0)
        capture(im,"turn",t)
    check(overlap>0 and bad_depth==0 and near_visible>0 and far_visible>0,"native shared depth ownership")
    check(max_windows>=4,"overlapping emitter windows")
    metrics.turn={"cost":stats(costs),"overlap_pixels":overlap,"depth_errors":bad_depth,"near_visible":near_visible,"far_visible":far_visible}
func combat(variant:int,scenario:String,capturing:bool)->void:
    v.reset()
    var gap:float=96. if scenario=="miss" else 52.
    var world=W.new(gap,variant)
    var control=W.new(gap,variant)
    var costs:Array=[]
    var sim:Array=[]
    var bridge_cost:Array=[]
    var body_cost:Array=[]
    var smoke_cost:Array=[]
    var fist_cost:Array=[]
    var replay_images:Dictionary={}
    var saves:Array=[]
    var last_geo:Dictionary={}
    var frozen_geo:int=0
    var hit_tick:int=-1
    var start_x:float=world.root_x(1)
    var max_flight:float=0.
    for t in T.TICKS:
        saves.append(world.save())
        var pair:Array=T.commands(t,scenario)
        var stamp:int=Time.get_ticks_usec()
        world.step(pair[0],pair[1])
        sim.append(Time.get_ticks_usec()-stamp)
        control.step(pair[0],pair[1])
        check(world.save()==control.save(),"unchanged authoritative state")
        for e in world.events:
            if e.attack==W.ATTACK and e.result=="hit":hit_tick=t
        max_flight=maxf(max_flight,-float(world.actors[1].y))
        if capturing:
            var before:PackedByteArray=world.save()
            stamp=Time.get_ticks_usec()
            var im:Image=v.render_world(world)
            costs.append(Time.get_ticks_usec()-stamp)
            bridge_cost.append(v.bridge_us)
            body_cost.append(v.body_us)
            smoke_cost.append(v.smoke_us)
            fist_cost.append(v.fist_us)
            check(before==world.save(),"presentation cannot write state")
            if im==null:check(false,"combat render "+v.last_error);return
            if t>=24 and t<=40:replay_images[t]=im.get_data()
            if t==19:
                v.crop_raster=false
                var full:Image=v.render_world(world)
                v.crop_raster=true
                check(full!=null and full.get_data()==im.get_data(),"combat crop pixel parity")
                crop_checks+=1
                v.ability_on=false
                var no_fist:Image=v.render_world(world)
                check(no_fist!=null and before==world.save(),"ability visual toggle state parity")
                if not v.last_ability.geometry.is_empty() and float(v.last_ability.geometry.g)>=.025:
                    check(no_fist.get_data()!=im.get_data(),"ability visual toggle")
                v.ability_on=true
            var geo:Dictionary=v.last_ability.geometry
            if not geo.is_empty():
                var wrist:Vector3=v.last_ability.socket_pose.position
                check(Vector2(wrist.x,wrist.y).distance_to(geo.wrist)<.001,"fist socket matches authoritative geometry")
                if world.freeze>0 and not last_geo.is_empty() and geo==last_geo:frozen_geo+=1
            last_geo=geo
            capture(im,G.TIMINGS[variant].name+"_"+scenario,t)
    var final:PackedByteArray=world.save()
    var hp:int=world.actors[1].hp
    var contacts:Array=world.contacts.duplicate(true)
    var travel:float=world.root_x(1)-start_x
    if scenario=="hit":
        check(hp==76 and contacts.size()==1 and hit_tick>=0,"one authoritative hit")
        check(world.frozen_ticks==G.TIMINGS[variant].freeze and world.impulses.size()==1 and max_flight>5. and travel>35. and world.landings.size()==1,"hitstop launch land")
        check(frozen_geo>=G.TIMINGS[variant].freeze-1,"frozen geometry")
    elif scenario=="miss":check(hp==100 and world.impulses.is_empty(),"miss")
    elif scenario=="block":check(hp==100 and world.impulses.is_empty(),"block")
    # Rebuild corrected presentation history and compare selected replay images.
    world.restore(saves[24])
    # Preserve the valid prefix, truncate/rewrite corrected socket history.
    # The original replay must match both presentation pixels and game state.
    for t in range(24,T.TICKS):
        var pair:Array=T.commands(t,scenario)
        world.step(pair[0],pair[1])
        if capturing and t<=40:
            var im:Image=v.render_world(world)
            check(im!=null and im.get_data()==replay_images[t],"rollback presentation exact")
    check(world.save()==final,"rollback state exact")
    metrics[G.TIMINGS[variant].name+"_"+scenario]={"hp":hp,"hit_tick":hit_tick,"travel":travel,"peak":max_flight,"freeze":world.frozen_ticks,"contacts":contacts,"sim":stats(sim),"render_with_bridge":stats(costs),"bridge":stats(bridge_cost),"body_wings":stats(body_cost),"smoke":stats(smoke_cost),"fist":stats(fist_cost)}
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1 or not v.setup():push_error("native body, aura and valid sidecar required");quit(2);return
    out=args[0]
    DirAccess.make_dir_recursive_absolute(out)
    validation()
    turn()
    for i in 3:combat(i,"hit",true)
    combat(1,"miss",false)
    combat(1,"block",false)
    metrics.frames=frames
    metrics.max_particles=max_particles
    metrics.max_windows=max_windows
    metrics.max_primitives=v.last_parts
    metrics.crop_checks=crop_checks
    metrics.failures=failures
    var file:=FileAccess.open(out.path_join("character_vfx_metrics.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(metrics))
    file.close()
    print("CHARACTER_VFX_COMPAT ",JSON.stringify(metrics))
    quit(0 if failures.is_empty() else 1)
