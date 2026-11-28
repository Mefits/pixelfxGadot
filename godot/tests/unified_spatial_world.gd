extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const Parent=preload("res://lab/unified_motion/workshop_world.gd")
const Studio=preload("res://lab/hybrid_studio.gd")
var failures:Array=[]
var results:Array=[]
var native_count:int=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)
func trace(action:String,gap:float,mirror:bool=false,block:bool=false,replay:bool=false,run_target:bool=false)->Dictionary:
    var w=W.new(gap,true,2,true,1,{},false,{},[{},{}],true,true)
    var slot:int=1 if mirror else 0
    var target:int=1-slot
    var states:Array=[]
    var commands:Array=[]
    var events:Array=[]
    var entry_jump:float=0.
    var exit_jump:float=0.
    var previous_points:Dictionary={}
    var previously_spatial:bool=false
    var joint_ids:Array=w.players[slot].rig.points.keys()
    for id in joint_ids:previous_points[id]=w.point(slot,id)-Vector2(w.root_x(slot),w.actors[slot].y)
    var raster=ClassDB.instantiate("PixelFXBodyRaster") if ClassDB.class_exists("PixelFXBodyRaster") else null
    for t in 90:
        var pair:Array=[{},{}]
        if t==0:pair[slot]={"action":action}
        pair[target]={"guard":block,"forward":run_target and t>=10,"sprint":run_target and t>=10}
        states.append(w.save())
        commands.append(pair)
        w.step(pair[0],pair[1])
        events.append(w.events.duplicate(true))
        var active:bool=w.spatial_active(slot)
        var step_distance:float=0.
        for id in joint_ids:
            var p:Vector2=w.point(slot,id)-Vector2(w.root_x(slot),w.actors[slot].y)
            step_distance=maxf(step_distance,p.distance_to(previous_points[id]))
            previous_points[id]=p
        if active and not previously_spatial:entry_jump=maxf(entry_jump,step_distance)
        if previously_spatial and not active:exit_jump=maxf(exit_jump,step_distance)
        previously_spatial=active
        if w.spatial_active(slot):
            var s:Dictionary=w.spatial_slots[slot]
            var clip=w.spatial_clips[s.id]
            var before:PackedByteArray=w.save()
            var sample:Dictionary=w.spatial_sample(slot)
            var q3:Vector3=sample.xyz.foot_near
            var p:=Vector2(q3.x,q3.y)
            check(w.tip(slot,"foot_near")==Vector2(w.root_x(slot)+p.x*w.facing(slot),p.y+w.actors[slot].y),"same projected tip")
            if s.age in [clip.marker-1,clip.marker,clip.marker+1]:
                check(sample==clip.frames[s.age],"original source sweep unchanged")
            if s.age==clip.marker and raster!=null and not w.events.is_empty():
                var cfg:Dictionary=Studio.CFG.duplicate(true)
                cfg.width=600
                cfg.height=360
                cfg.origin=[300,300]
                cfg.density=3
                var q:Dictionary=raster.render(cfg,w.spatial_parts(slot))
                check(q.get("ok",false),"native spatial raster")
                if q.get("ok",false):native_count+=1
            check(w.save()==before,"read-only geometry")
    var final:PackedByteArray=w.save()
    if replay:
        for at in [0,8,19,40,55,70]:
            w.restore(states[at])
            for t in range(at,90):
                w.step(commands[t][0],commands[t][1])
                check(w.events==events[t],"replay events")
                if t<89:check(w.save()==states[t+1],"replay state")
            check(w.save()==final,"replay final")
    check(w.contacts.size()==1,"single world contact "+action)
    var ev:Dictionary=w.contacts[0] if not w.contacts.is_empty() else {}
    return {"action":action,"gap":gap,"mirror":mirror,"block":block,"run_target":run_target,"hp":w.actors[target].hp,"event":ev,"entry_max_joint_delta":entry_jump,"exit_max_joint_delta":exit_jump}
func run()->void:
    for action in W.SPATIAL_ACTIONS:
        var hook:bool=action=="spatial_hook"
        var hit_gap:float=52. if hook else 22.
        var hit:Dictionary=trace(action,hit_gap,false,false,true,hook)
        var mirrored:Dictionary=trace(action,hit_gap,true,false,true,hook)
        var miss:Dictionary=trace(action,90.,false,false,true)
        check(hit.hp==82 and hit.event.result=="hit","actual hit "+action)
        check(mirrored.hp==82 and mirrored.event.result=="hit" and is_equal_approx(hit.event.distance,mirrored.event.distance),"mirror "+action)
        check(miss.hp==100 and miss.event.result=="miss","actual miss "+action)
        check(hit.event.tick==(40 if hook else 19),"original marker timing")
        results.append_array([hit,mirrored,miss])
    var blocked:Dictionary=trace("spatial_g20",22.,false,true,true)
    check(blocked.hp==100 and blocked.event.result=="block","actual block")
    results.append(blocked)
    var disabled=W.new(26.)
    var parent=Parent.new(26.)
    for t in 50:
        var c:Dictionary={"action":"jab"} if t==8 else {}
        disabled.step(c,{})
        parent.step(c,{})
        check(bytes_to_var(disabled.save())[1]==parent.save(),"opt-out exact parent")
    print("SPATIAL_WORLD_PROBE ",JSON.stringify({"results":results,"native":native_count,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
