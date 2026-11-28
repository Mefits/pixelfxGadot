extends SceneTree
const W=preload("res://lab/unified_motion/workshop_world.gd")
const V=preload("res://lab/unified_010/view.gd")
const Clip=preload("res://lab/unified_motion/workshop_attack_clip.gd")
var failures:Array=[]
var out:String=""
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg);print("FAIL ",msg)

func exercise(edge:int,slot:int,gap:float,block:bool=false,edited:bool=false,capture:bool=false)->Dictionary:
    var w=W.new(gap)
    if edited:w.configure_workshop_attacks([{"prep_ticks":16,"strike_ticks":6,"reach_scale":.8},{"prep_ticks":16,"strike_ticks":6,"reach_scale":.8}])
    var clip=Clip.new()
    check(clip.bake(w.walkers[slot],w.kick_settings[int(edge==2048)],edge==2048,w.walkers[slot].x+maxf(0.,(gap-w.Air.GAP)*.5)),"source bake")
    var view=V.new()
    view.extended=true
    var states:Array=[]
    var ages:Array=[]
    for t in 90:
        states.append(w.save())
        var a:Dictionary={"edge":edge} if t==0 else {}
        var b:Dictionary={"guard":block}
        w.step(a if slot==0 else b,b if slot==0 else a)
        if not w.kick_active[slot].is_empty():
            var k:Dictionary=w.kick_active[slot]
            var age:int=k.age
            ages.append(age)
            check(w.players[slot].final_pose==clip.frames[age].pose,"original pose")
            var q:Vector2=clip.frames[age].tip
            var expected:=Vector2(w.root_x(slot)+q.x*w.facing(slot),q.y+w.actors[slot].y)
            check(w.tip(slot,clip.anchor).distance_to(expected)<.0001,"actual projected contact")
        if capture and not out.is_empty() and t<65:
            var im:Image=view.render(w)
            check(im!=null,"native render")
            if im!=null:im.save_png(out.path_join("kick-%d-%03d.png"%[edge,t]))
    var final:PackedByteArray=w.save()
    check(w.contacts.size()==1,"one marker")
    var ev:Dictionary=w.contacts[0] if not w.contacts.is_empty() else {}
    check(ev.get("tick",-1)==clip.marker-1,"actual F4 marker time")
    if gap>=100.:check(ev.get("result")=="miss","distant miss")
    if ev.get("result")=="hit":check(w.actors[1-slot].hp==82,"one Combat damage")
    elif ev.get("result")=="block":check(w.actors[1-slot].hp==100,"block no damage")
    for at in [0,5,clip.marker-1,clip.marker+3,clip.frames.size()]:
        var fresh=W.new(gap)
        fresh.restore(states[at])
        for t in range(at,90):
            var a:Dictionary={"edge":edge} if t==0 else {}
            var b:Dictionary={"guard":block}
            fresh.step(a if slot==0 else b,b if slot==0 else a)
            check(fresh.save()==(states[t+1] if t<89 else final),"fresh replay")
    return {"slot":slot,"gap":gap,"edited":edited,"hp":w.actors[1-slot].hp,"marker":clip.marker,"event":ev}

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty():out=args[0];DirAccess.make_dir_recursive_absolute(out)
    var cases:Array=[]
    for edge in [1024,2048]:
        for gap in [18.,28.,38.,48.,120.]:
            cases.append(exercise(edge,0,gap,false,false,gap==38.))
        cases.append(exercise(edge,1,38.))
        cases.append(exercise(edge,0,38.,true))
        cases.append(exercise(edge,0,38.,false,true))
    print("WORKSHOP_COMBAT_KICKS ",JSON.stringify({"cases":cases,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
