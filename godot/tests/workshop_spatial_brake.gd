extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const View=preload("res://lab/unified_010/view.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)

func make():
    return W.new(150.,true,2,true,1,{},false,{},[{},{}],true,true)

func trace(id:String,slot:int,forward:bool,out:String="")->Dictionary:
    var w=make()
    var reference=make()
    var states:Array=[]
    var inputs:Array=[]
    var events:Array=[]
    var start:int=-1
    var stopped:int=-1
    var speed:float=0.
    var entry:float=0.
    var max_step:float=0.
    var previous:Dictionary={}
    var prev_x:float=0.
    var view=View.new() if not out.is_empty() else null
    if view!=null:
        view.extended=true
        check(DirAccess.make_dir_recursive_absolute(out)==OK,"capture directory")
    var frames:int=0
    for t in 125:
        var cmd:Array=[{},{}]
        var ref:Array=[{},{}]
        if t<22:
            cmd[slot]={"forward":forward,"back":not forward,"sprint":true}
            ref[slot]=cmd[slot].duplicate()
        if t==22:
            speed=w.walkers[slot].ground_speed
            cmd[slot]={"action":id}
        for joint in w.players[slot].rig.points:
            previous[joint]=w.point(slot,joint)-Vector2(w.root_x(slot),w.actors[slot].y)
        prev_x=w.root_x(slot)
        states.append(w.save());inputs.append(cmd)
        w.step(cmd[0],cmd[1])
        events.append(w.events.duplicate(true))
        if start<0 and w.spatial_active(slot):
            start=t
            check(absf(w.root_x(slot)-prev_x)<.0001,"no root snap after natural brake")
            check(w.spatial_slots[slot].bridge,"accepted real bridge")
            max_step=w.bridge_cache[slot].max_step
            for joint in previous:
                var now:Vector2=w.point(slot,joint)-Vector2(w.root_x(slot),w.actors[slot].y)
                entry=maxf(entry,now.distance_to(previous[joint]))
        if start<0:
            reference.step(ref[0],ref[1])
            check(w.players[slot].final_pose==reference.players[slot].final_pose and w.root_x(slot)==reference.root_x(slot),"braking matches original motor")
            if t>=22 and absf(w.walkers[slot].ground_speed)<.01 and stopped<0:stopped=t
        if view!=null:
            var before:PackedByteArray=w.save()
            var im:Image=view.render(w)
            check(im!=null and im.save_png(out.path_join("frame-%03d.png"%t))==OK,"brake native PNG")
            check(before==w.save(),"brake render read only")
            frames+=1
    check(absf(speed)>100. and stopped>=22 and start>stopped and start<=stopped+2,"actual sprint then attack without idle")
    check(entry<.001 and max_step<12.,"bounded brake entry")
    check(w.contacts.size()==1 and w.contacts[0].tick==start+w.spatial_clips[id].marker and w.contacts[0].result=="miss","unmodified real marker at distant target")
    var final:PackedByteArray=w.save()
    for at in [22,30,40,50,85]:
        var fresh=make()
        fresh.restore(states[at])
        for t in range(at,125):
            fresh.step(inputs[t][0],inputs[t][1])
            check(fresh.events==events[t],"brake replay events")
            check(fresh.save()==(states[t+1] if t<124 else final),"brake replay state")
    return {"id":id,"slot":slot,"forward":forward,"speed":speed,"stopped":stopped,"started":start,"entry":entry,"step":max_step,"contacts":w.contacts,"reject":w.bridge_reject[slot],"captured_frames":frames}

func run()->void:
    var args:=OS.get_cmdline_user_args()
    var out:String=args[0] if not args.is_empty() else ""
    var cases:Array=[]
    for id in W.SPATIAL_ACTIONS:
        for slot in 2:
            for forward in [true,false]:
                var folder:String=out.path_join(id+"_brake") if not out.is_empty() and slot==0 and forward else ""
                cases.append(trace(id,slot,forward,folder))
    print("WORKSHOP_SPATIAL_BRAKE ",JSON.stringify({"cases":cases,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
