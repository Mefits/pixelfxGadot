extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const View=preload("res://lab/unified_010/view.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)
func make(gap:float):
    return W.new(gap,true,2,true,1,{},false,{},[{},{}],true,true)
func trace(id:String,run_ticks:int,gap:float,slot:int,opponent:int=-1,validate:bool=false,out:String="")->Dictionary:
    var w=make(gap)
    var reference=make(gap) if validate else null
    var states:Array=[]
    var inputs:Array=[]
    var events:Array=[]
    var start:int=-1
    var speed:float=0.
    var travel:Array=[]
    var max_world_step:float=0.
    var bridge:Dictionary={}
    var min_gap:float=INF
    var old:Dictionary={}
    var view=View.new() if not out.is_empty() else null
    if view!=null:
        view.extended=true
        check(DirAccess.make_dir_recursive_absolute(out)==OK,"capture dir")
    var total:int=run_ticks+95
    for t in total:
        var pair:Array=[{},{}]
        if t<=run_ticks:pair[slot]={"forward":true,"sprint":true}
        if t==run_ticks:
            speed=w.walkers[slot].ground_speed
            pair[slot].action=id
        if opponent>=0 and t>=run_ticks+opponent:pair[1-slot]={"forward":true,"sprint":true}
        if validate:states.append(w.save());inputs.append(pair)
        for joint in w.players[slot].rig.points:old[joint]=w.point(slot,joint)
        w.step(pair[0],pair[1])
        if validate:events.append(w.events.duplicate(true))
        if t==run_ticks and not w.spatial_active(slot):
            return {"id":id,"run":run_ticks,"gap":gap,"speed":speed,"start":-1,"reject":w.bridge_reject[slot]}
        if t==run_ticks:
            start=t
            travel=w.spatial_slots[slot].seed.get("entry_travel",[])
            bridge={"step":w.bridge_cache[slot].max_step,"anchor":w.bridge_cache[slot].anchor_error,"bone":w.bridge_cache[slot].bone_error}
        if t>=run_ticks and t<run_ticks+travel.size():
            for joint in old:max_world_step=maxf(max_world_step,Vector2(old[joint]).distance_to(w.point(slot,joint)))
        if reference!=null and t<run_ticks+travel.size():
            var ref:Array=pair.duplicate(true)
            if t==run_ticks:ref[slot]={}
            reference.step(ref[0],ref[1])
            check(absf(w.root_x(slot)-reference.root_x(slot))<.0001,"exact original braking root trajectory")
        min_gap=minf(min_gap,w.root_x(1)-w.root_x(0))
        if view!=null:
            var before:PackedByteArray=w.save()
            var im:Image=view.render(w)
            check(im!=null and im.save_png(out.path_join("frame-%03d.png"%t))==OK,"native moving frame")
            check(before==w.save(),"render read only")
    if validate:
        check(speed>=100. and start==run_ticks and travel.size()>1 and travel[0]>0.,"direct sprint entry before stopping")
        check(not bridge.is_empty() and bridge.step<12. and bridge.anchor<.001 and bridge.bone<.0001 and max_world_step<14.,"bounded moving pose/support")
        check(min_gap>=w.PUSH_GAP-.0001,"pushbox preserved")
        check(w.contacts.size()==1 and w.contacts[0].tick==start+w.spatial_clips[id].marker,"unchanged relative strike marker")
        var final:PackedByteArray=w.save()
        for at in [run_ticks,run_ticks+4,run_ticks+12,run_ticks+25,run_ticks+65]:
            var fresh=make(gap)
            fresh.restore(states[at])
            for t in range(at,total):
                fresh.step(inputs[t][0],inputs[t][1])
                check(fresh.events==events[t],"moving replay events")
                check(fresh.save()==(states[t+1] if t<total-1 else final),"moving replay bytes")
    return {"id":id,"run":run_ticks,"gap":gap,"slot":slot,"opponent":opponent,"speed":speed,"start":start,"travel":travel,"bridge":bridge,"world_step":max_world_step,"min_gap":min_gap,"contacts":w.contacts,"hp":w.actors[1-slot].hp}
func corridor(id:String,run_ticks:int,gap:float,slot:int,validate:bool=false)->Dictionary:
    var w=make(gap)
    var started:bool=false
    var cancelled:int=-1
    var min_gap:float=INF
    var states:Array=[]
    var inputs:Array=[]
    var events:Array=[]
    for t in run_ticks+65:
        var pair:Array=[{},{}]
        if t<=run_ticks:pair[slot]={"forward":true,"sprint":true}
        if t==run_ticks:pair[slot].action=id
        if t<=run_ticks+24:pair[1-slot]={"forward":true,"sprint":true}
        if validate:states.append(w.save());inputs.append(pair)
        w.step(pair[0],pair[1])
        if validate:events.append(w.events.duplicate(true))
        if t==run_ticks:started=w.spatial_slots[slot].get("seed",{}).has("entry_travel")
        if t>=run_ticks and cancelled<0 and w.spatial_slots[slot].get("recover",false):cancelled=t
        min_gap=minf(min_gap,w.root_x(1)-w.root_x(0))
    if validate:
        check(started and cancelled>run_ticks and cancelled<run_ticks+w.spatial_clips[id].marker,"moving corridor cancelled before contact")
        check(w.contacts.is_empty() and w.actors[slot].hp==100 and w.actors[1-slot].hp==100,"corridor cancellation produces no fake hit")
        check(min_gap>=w.PUSH_GAP-.0001 and not w.spatial_active(slot),"corridor preserves pushbox and recovers")
        var final:PackedByteArray=w.save()
        var fresh=make(gap)
        fresh.restore(states[cancelled-1])
        for t in range(cancelled-1,inputs.size()):
            fresh.step(inputs[t][0],inputs[t][1])
            check(fresh.events==events[t],"corridor replay events")
            check(fresh.save()==(states[t+1] if t<inputs.size()-1 else final),"corridor replay bytes")
    return {"id":id,"gap":gap,"slot":slot,"started":started,"cancelled":cancelled,"min_gap":min_gap,"contacts":w.contacts}
func run()->void:
    var args:=OS.get_cmdline_user_args()
    var out:String=args[0] if not args.is_empty() else ""
    var results:Array=[]
    var corridors:Array=[]
    for id in W.SPATIAL_ACTIONS:
        var found:Dictionary={}
        for run_ticks in range(20,35):
            var r:Dictionary=trace(id,run_ticks,150.,0)
            print("MOVING_PROBE ",JSON.stringify(r))
            if r.start>=0 and not r.travel.is_empty() and r.contacts.size()==1:
                found=r
                break
        check(not found.is_empty(),"compatible full-speed entry "+id)
        if found.is_empty():continue
        for slot in 2:
            results.append(trace(id,found.run,150.,slot,-1,true,out.path_join(id) if slot==0 and not out.is_empty() else ""))
        # A real hit is optional in the distant support fixture; explore
        # an opponent approaching only after the root corridor settles.
        var hit:Dictionary={}
        for gap in [60.,65.,70.,75.,80.]:
            for opponent in [4,8,12,16,18,20]:
                var r:Dictionary=trace(id,found.run,gap,0,opponent)
                if r.start>=0 and r.contacts.size()==1 and r.contacts[0].result=="hit":
                    hit=r
                    break
            if not hit.is_empty():break
        if not hit.is_empty():
            for slot in 2:results.append(trace(id,hit.run,hit.gap,slot,hit.opponent,true,out.path_join(id+"_hit") if slot==0 and not out.is_empty() else ""))
        check(id!="spatial_hook" or not hit.is_empty(),"qualified moving Hook contact retained")
        var blocked:Dictionary={}
        for gap in ([106.,107.,108.,109.,110.] if id=="spatial_g20" else [72.,73.,74.,75.,76.]):
            var r:Dictionary=corridor(id,found.run,gap,0)
            if r.started and r.cancelled>=0:
                blocked=r
                break
        if not blocked.is_empty():
            for slot in 2:corridors.append(corridor(id,found.run,blocked.gap,slot,true))
        else:print("CORRIDOR_NOT_QUALIFIED ",id)
    print("WORKSHOP_SPATIAL_MOVING ",JSON.stringify({"cases":results,"corridors":corridors,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
