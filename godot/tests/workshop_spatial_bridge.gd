extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const View=preload("res://lab/unified_010/view.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Entry=preload("res://lab/spatial_lab/spatial_motion_entry.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)

func trace(id:String,slot:int,visual:bool=false,out:String="")->Dictionary:
    var hook:bool=id=="spatial_hook"
    var gap:float=52. if hook else 22.
    var w=W.new(gap,true,2,true,1,{},false,{},[{},{}],true,true)
    var view=View.new()
    view.extended=true
    var states:Array=[]
    var inputs:Array=[]
    var events:Array=[]
    var prev:Dictionary={}
    var active:bool=false
    var entry:float=0.
    var exit:float=0.
    var transition_step:float=0.
    var bridge_ok:bool=false
    var anchor_error:float=0.
    var bone_error:float=0.
    var count:int=0
    for joint in w.players[slot].rig.points:prev[joint]=w.point(slot,joint)-Vector2(w.root_x(slot),w.actors[slot].y)
    for t in 90:
        var pair:Array=[{},{}]
        if t==0:pair[slot]={"action":id}
        # RUN_SPEED is now 128 (the previous 111 profile reached a slightly
        # different contact phase). Keep the original gap/radius/marker and
        # delay the target's sprint by one tick for the same real Hook hit.
        pair[1-slot]={"forward":hook and t>=11,"sprint":hook and t>=11}
        states.append(w.save());inputs.append(pair)
        w.step(pair[0],pair[1])
        events.append(w.events.duplicate(true))
        var now:bool=w.spatial_active(slot)
        var delta:float=0.
        for joint in prev:
            var p:Vector2=w.point(slot,joint)-Vector2(w.root_x(slot),w.actors[slot].y)
            delta=maxf(delta,p.distance_to(prev[joint]))
            prev[joint]=p
        if now and not active:entry=delta
        if active and not now:exit=delta
        active=now
        if now:
            var s:Dictionary=w.spatial_slots[slot]
            var clip=w.spatial_clips[id]
            bridge_ok=bool(s.bridge)
            if bridge_ok:
                var c:Dictionary=w.bridge_cache[slot]
                anchor_error=maxf(anchor_error,c.anchor_error)
                bone_error=maxf(bone_error,c.bone_error)
                transition_step=maxf(transition_step,c.max_step)
                if c.samples.has(s.age):
                    count+=1
                    var q:Dictionary=w.spatial_sample(slot)
                    var rig=FK.new()
                    Entry.write_exact(rig,q)
                    for joint in rig.ids_in_order():
                        var parent:String=rig.parent_id(joint)
                        if not parent.is_empty():check(absf(rig.point3(joint).distance_to(rig.point3(parent))-rig.rest_offset_xyz(joint).length())<.0001,"bridge bone lengths")
            if s.age in [clip.marker-1,clip.marker,clip.marker+1]:check(w.spatial_sample(slot)==clip.frames[s.age],"exact original strike sweep")
        if visual:
            var before:PackedByteArray=w.save()
            var im:Image=view.render(w)
            check(im!=null and im.save_png(out.path_join("frame-%03d.png"%t))==OK,"native frame")
            check(w.save()==before,"read only render")
    check(bridge_ok and count>0,"bridge accepted "+id)
    check(entry<2. and exit<5. and transition_step<12.,"bounded continuous transition "+id)
    check(anchor_error<.001 and bone_error<.0001,"support and length constraints")
    check(w.contacts.size()==1 and w.contacts[0].result=="hit" and w.actors[1-slot].hp==82,"original hit")
    var final:PackedByteArray=w.save()
    for at in [0,4,10,22,54,65,75]:
        var fresh=W.new(gap,true,2,true,1,{},false,{},[{},{}],true,true)
        fresh.restore(states[at])
        for t in range(at,90):
            fresh.step(inputs[t][0],inputs[t][1])
            check(fresh.events==events[t],"bridge replay event")
            check(fresh.save()==(states[t+1] if t<89 else final),"bridge replay bytes")
    return {"id":id,"slot":slot,"bridge":bridge_ok,"entry":entry,"exit":exit,"transition_step":transition_step,"anchor_error":anchor_error,"bone_error":bone_error,"contacts":w.contacts,"bridge_frames":count}

func run()->void:
    var args:=OS.get_cmdline_user_args()
    var out:String=args[0] if not args.is_empty() else ""
    var results:Array=[]
    for id in W.SPATIAL_ACTIONS:
        for slot in 2:
            var folder:String=out.path_join(id) if not out.is_empty() else ""
            if not folder.is_empty() and slot==0:DirAccess.make_dir_recursive_absolute(folder)
            results.append(trace(id,slot,not folder.is_empty() and slot==0,folder))
    print("WORKSHOP_SPATIAL_BRIDGE ",JSON.stringify({"cases":results,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
