extends SceneTree
## Native capture of only changed 0.10 mechanics. All inputs go through
## spatial_world.step; no seeded actor state, fake contacts or visual overlays.
const W=preload("res://lab/unified_motion/spatial_world.gd")
const V=preload("res://lab/unified_010/view.gd")
const Punch=preload("res://lab/training_punch.gd")
const CASES:Dictionary={"g20_bridge":[22.,90],"hook_bridge":[52.,90],"full_body_chain":[26.,105],"low_rehit":[26.,155]}

class ObservedWorld extends W:
    var low_contacts:Array=[]
    func outcome(e:Dictionary,stun:int)->void:
        if e.attack==LowAction:
            low_contacts.append({"event":e.duplicate(true),"phase":presentation_phase(e.target),"tip":tip(e.attacker,e.anchor),"center":center(e.target)})
        super.outcome(e,stun)

var failures:Array[String]=[]
var results:Dictionary={}
var out:String=""
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg);print("FAIL ",msg)
func stats(a:Array)->Dictionary:
    if a.is_empty():return {}
    a.sort()
    return {"n":a.size(),"p50_us":a[ceili(a.size()*.5)-1],"p95_us":a[ceili(a.size()*.95)-1],"p99_us":a[ceili(a.size()*.99)-1],"max_us":a[-1]}
func docs()->Dictionary:
    var d:Dictionary={}
    for i in 3:d[i+1]=Punch.default_doc(Punch.IDS[i])
    return d
func trace(id:String)->Dictionary:
    var spec:Array=CASES[id]
    var spatial:bool=id in ["g20_bridge","hook_bridge"]
    var w=ObservedWorld.new(spec[0],true,2,true,1,{},id=="low_rehit",{},[{},{}],true,spatial)
    if id=="full_body_chain":check(w.configure_training(docs()),"real training documents")
    var v=V.new()
    v.extended=true
    v.reset()
    check(v.raster!=null and v.native_aura!=null,"native classes")
    var folder:String=out.path_join(id) if not out.is_empty() else ""
    if not folder.is_empty():check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory "+id)
    var sim:Array=[]
    var draw:Array=[]
    var png:Array=[]
    var commands:Array=[]
    var phases:Array=[]
    var last_phase:String=w.presentation_phase(1)
    var stage:int=1
    var frames:int=0
    var bridge_frames:int=0
    var entry:float=0.
    var exit:float=0.
    var was_spatial:bool=false
    var prev:Dictionary={}
    var bridge_metrics:Dictionary={}
    var relaunch_peak:float=0.
    var recovered:bool=false
    var min_gap:float=INF
    for joint in w.players[0].rig.points:prev[joint]=w.point(0,joint)-Vector2(w.root_x(0),w.actors[0].y)
    for t in int(spec[1]):
        var a:Dictionary={}
        var b:Dictionary={}
        match id:
            "g20_bridge","hook_bridge":
                if t==0:a.action="spatial_g20" if id=="g20_bridge" else "spatial_hook"
                if id=="hook_bridge" and t>=10:b={"forward":true,"sprint":true}
            "full_body_chain":
                if t==0:a.action="workshop_combo_1"
                elif stage<3 and w.actors[0].result=="hit" and w.actors[0].remaining>0 and w.freeze==0:
                    stage+=1
                    a.action="workshop_combo_"+str(stage)
            "low_rehit":
                var route:Dictionary={8:"launch",22:"chase",26:"air_cross",35:"air_pulse",44:"slam",61:W.LowAction}
                if route.has(t):a.action=route[t]
                if t in [59,60]:a={"forward":true,"sprint":true}
                if t>=125:b.back=true
        if not a.is_empty() or not b.is_empty():commands.append({"tick":t,"left":a,"right":b})
        var start:int=Time.get_ticks_usec()
        w.step(a,b)
        sim.append(Time.get_ticks_usec()-start)
        min_gap=minf(min_gap,w.root_x(1)-w.root_x(0))
        var phase:String=w.presentation_phase(1)
        if phase!=last_phase:
            phases.append([t,phase])
            last_phase=phase
        if id=="low_rehit" and t>=74:
            relaunch_peak=maxf(relaunch_peak,-float(w.actors[1].y))
            if t>74 and not w.airborne(1) and w.actors[1].stun==0 and phase=="NORMAL":recovered=true
        if spatial:
            var active:bool=w.spatial_active(0)
            var delta:float=0.
            for joint in prev:
                var p:Vector2=w.point(0,joint)-Vector2(w.root_x(0),w.actors[0].y)
                delta=maxf(delta,p.distance_to(prev[joint]))
                prev[joint]=p
            if active and not was_spatial:entry=delta
            if was_spatial and not active:exit=delta
            was_spatial=active
            if active:
                var s:Dictionary=w.spatial_slots[0]
                var clip=w.spatial_clips[s.id]
                check(s.bridge,"stationary bridge accepted "+id)
                if s.bridge:
                    var c:Dictionary=w.bridge_cache[0]
                    bridge_metrics={"max_step":c.max_step,"anchor_error":c.anchor_error,"bone_error":c.bone_error}
                    if c.samples.has(s.age):bridge_frames+=1
                if s.age in [clip.marker-1,clip.marker,clip.marker+1]:
                    check(w.spatial_sample(0)==clip.frames[s.age],"unchanged strike sweep "+id)
        if not folder.is_empty():
            var before:PackedByteArray=w.save()
            start=Time.get_ticks_usec()
            var im:Image=v.render(w)
            draw.append(Time.get_ticks_usec()-start)
            check(im!=null,"native frame "+id)
            check(before==w.save(),"render read only "+id)
            if im!=null:
                start=Time.get_ticks_usec()
                check(im.save_png(folder.path_join("frame-%03d.png"%t))==OK,"PNG "+id)
                png.append(Time.get_ticks_usec()-start)
                frames+=1
    var hp:Array=[w.actors[0].hp,w.actors[1].hp]
    if spatial:
        check(bridge_frames>0 and entry<2. and exit<5. and not bridge_metrics.is_empty(),"bounded spatial transition "+id)
        if not bridge_metrics.is_empty():
            check(bridge_metrics.max_step<12. and bridge_metrics.anchor_error<.001 and bridge_metrics.bone_error<.0001,"spatial support "+id)
        check(w.contacts.size()==1 and w.contacts[0].result=="hit" and w.contacts[0].tick==(19 if id=="g20_bridge" else 40) and hp==[100,82],"original real contact "+id)
    elif id=="full_body_chain":
        check(stage==3 and w.links.size()==2 and w.contacts.size()==3 and hp==[100,78],"actual three authored actions")
        check(w.contacts.map(func(e):return e.attack)==["workshop_combo_1_0","workshop_combo_2_0","workshop_combo_3_0"],"full-body marker identity")
        check(w.contacts.map(func(e):return e.result)==["hit","hit","miss"],"honest third miss")
        check(w.contacts.map(func(e):return e.tick)==[19,26,42],"authored marker timings")
    elif id=="low_rehit":
        check(hp==[100,49] and w.low_contacts.size()==1 and recovered and relaunch_peak>0.,"real low rehit and recovery")
        if w.low_contacts.size()==1:
            var low:Dictionary=w.low_contacts[0]
            check(low.phase=="DOWN" and low.event.result=="hit" and low.event.tick==74,"low marker during DOWN")
            check(low.event.distance<=w.RADIUS and Vector2(low.event.point).distance_to(low.tip)<.0001,"actual FK strike")
        check(w.knockdown_log==[[50,1,"slam"],[58,1,"land"],[74,1,"ground_relaunch"]],"real slam and relaunch log")
        check(w.landings.has([101,1]),"actual second landing")
    check(min_gap>=w.PUSH_GAP-.0001,"legal pushbox "+id)
    if not folder.is_empty():check(frames==spec[1],"complete capture "+id)
    return {"frames":frames,"ticks":spec[1],"hp":hp,"contacts":w.contacts,"links":w.links,"commands":commands,"phases":phases,"knockdown_log":w.knockdown_log,"landings":w.landings,"low_contacts":w.low_contacts,"relaunch_peak":relaunch_peak,"recovered":recovered,"entry":entry,"exit":exit,"bridge_frames":bridge_frames,"bridge_metrics":bridge_metrics,"min_gap":min_gap,"simulation":stats(sim),"cpu_render":stats(draw),"png":stats(png),"final_state_sha256":w.save().hex_encode().sha256_text()}
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty():out=args[0]
    if not out.is_empty() and (not ClassDB.class_exists("PixelFXBodyRaster") or not ClassDB.class_exists("PixelFXAuraRaster")):
        push_error("Native classes missing")
        quit(1)
        return
    var selected:Array=CASES.keys()
    if args.size()>1:
        if not CASES.has(args[1]):push_error("Unknown capture case");quit(2);return
        selected=[args[1]]
    for id in selected:
        results[id]=trace(id)
        print("CHANGED_MEDIA_CASE ",id," ",JSON.stringify(results[id]))
    if not out.is_empty():
        var f:=FileAccess.open(out.path_join("metrics.json"),FileAccess.WRITE)
        check(f!=null,"metrics file")
        if f!=null:f.store_string(JSON.stringify({"cases":results,"failures":failures},"\t"));f.close()
    print("CHANGED_MEDIA_FAILURES ",JSON.stringify(failures))
    quit(0 if failures.is_empty() else 1)
