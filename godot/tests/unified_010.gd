extends SceneTree
const W=preload("res://lab/unified_010/world.gd")
const V=preload("res://lab/unified_010/view.gd")
const P=preload("res://lab/unified_motion/knockdown_world.gd")
const Asset=preload("res://lab/authoring/asset.gd")
var failures:Array[String]=[]
var out:String=""
var metrics:Dictionary={}
func _initialize():call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)
func p95(a:Array)->int:
    if a.is_empty():return 0
    a.sort()
    return a[mini(a.size()-1,floori(a.size()*.95))]
func pair(t:int,kind:String)->Array:
    var a:Dictionary={}
    var b:Dictionary={}
    if kind=="fall":
        var actions:Dictionary={8:"launch",22:"chase",26:"air_cross",35:"air_pulse",44:"slam"}
        if actions.has(t):a.action=actions[t]
    elif kind=="style":
        if t==8:a.action="cross"
        if t==50:a.action="jab"
    elif kind=="jump":
        if t<12:a.forward=true
        if t in [12,25]:a.edge=256
        if t>=12 and t<32:a.back=true
    elif kind=="mixed":
        if t==4:a.edge=32
        if t==40:a.edge=64
        if t==75:a.edge=128
        if t==112:a.edge=512
        if t in [10,20]:b.edge=256
        if t>30 and t<38:b.forward=true
    else:
        if t==12:a.edge=512
        if kind=="block":b.guard=true
        if kind=="trade" and t==12:b.edge=512
    return [b,a] if kind=="mirror" else [a,b]
func trace(kind:String,gap:float,cap:bool=false)->Dictionary:
    var w=W.new(gap,true,2,true,1,{},kind=="fall")
    var v=V.new()
    v.reset()
    v.stylized=kind=="style"
    var states:Array=[]
    var events:Array=[]
    var sim:Array=[]
    var draw:Array=[]
    var png:Array=[]
    var peak:float=0.
    var pixel_changes:int=0
    var initial:float=w.root_x(1)
    var n:int=140 if kind=="fall" else 150 if kind=="mixed" else (75 if kind=="jump" else 115)
    for t in n:
        states.append(w.save())
        var cmd:Array=pair(t,kind)
        var start:int=Time.get_ticks_usec()
        w.step(cmd[0],cmd[1])
        sim.append(Time.get_ticks_usec()-start)
        events.append(w.events.duplicate(true))
        peak=maxf(peak,-float(w.actors[1].y))
        if cap:
            var saved:PackedByteArray=w.save()
            start=Time.get_ticks_usec()
            var before_smear:int=v.smear_count
            var im:Image=v.render(w)
            draw.append(Time.get_ticks_usec()-start)
            check(im!=null,"native render "+kind)
            if t%10==0 or v.smear_count>before_smear:
                v.enabled=false
                var off:Image=v.render(w)
                check(off!=null,"FX off "+kind)
                if kind=="style" and v.smear_count>before_smear and im!=null and off!=null:
                    if im.get_data()!=off.get_data():
                        pixel_changes+=1
                        if pixel_changes==1:off.save_png(out.path_join("style-off-comparison.png"));im.save_png(out.path_join("style-on-comparison.png"))
                v.enabled=true
            check(saved==w.save(),"read-only renderer "+kind)
            if im!=null:
                start=Time.get_ticks_usec()
                check(im.save_png(out.path_join("%s-%03d.png"%[kind,t]))==OK,"PNG "+kind)
                png.append(Time.get_ticks_usec()-start)
    var final:PackedByteArray=w.save()
    for at in [0,13,25,40,60]:
        var fresh=W.new(gap,true,2,true,1,{},kind=="fall")
        fresh.restore(states[at])
        for t in range(at,n):
            var cmd:Array=pair(t,kind)
            fresh.step(cmd[0],cmd[1])
            check(fresh.events==events[t],"event replay "+kind)
            if t+1<n:check(fresh.save()==states[t+1],"state replay "+kind)
        check(fresh.save()==final,"final replay "+kind)
    var seen:Dictionary={}
    for e in w.contacts:
        check(not seen.has(e.id),"unique contact "+kind)
        seen[e.id]=true
    return {"hp":[w.actors[0].hp,w.actors[1].hp],"fist":w.fist_events,"contacts":w.contacts,"impulses":w.impulses,"jump":w.jump_log,"landings":w.landings,"peak":peak,"target_travel":w.root_x(1)-initial,"sim_p95_us":p95(sim),"cpu_render_p95_us":p95(draw),"png_p95_us":p95(png),"down":w.knockdown_log,"smear_count":v.smear_count,"pixel_changes":pixel_changes,"frames":n if cap else 0,"final_sha":final.hex_encode().sha256_text()}
func run():
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty():out=args[0];DirAccess.make_dir_recursive_absolute(out)
    var parent=P.new(30.)
    var child=W.new(30.)
    for t in 120:
        var cmd:Dictionary={"edge":1} if t in [5,40] else {"forward":t<5}
        parent.step(cmd,{})
        child.step(cmd,{})
        check(parent.save()==bytes_to_var(child.save())[1],"parent state unchanged")
    var visual:bool=not out.is_empty()
    metrics.hit=trace("hit",52.,visual)
    metrics.block=trace("block",52.)
    metrics.miss=trace("miss",96.)
    metrics.mirror=trace("mirror",52.)
    metrics.trade=trace("trade",52.)
    metrics.jump=trace("jump",70.,visual)
    metrics.mixed=trace("mixed",45.)
    metrics.fall=trace("fall",26.,visual)
    metrics.style=trace("style",26.,visual)
    check(metrics.fall.hp==[100,57] and metrics.fall.down.size()==3,"integrated slam recovery")
    if visual:check(metrics.style.smear_count>0 and metrics.style.pixel_changes>0,"native smear visible")
    check(metrics.hit.hp==[100,76] and metrics.hit.fist.size()==1 and metrics.hit.impulses.size()==1,"one authoritative hit")
    check(metrics.hit.peak>5. and metrics.hit.target_travel>35. and metrics.hit.landings.size()==1,"flight and landing")
    check(metrics.block.hp==[100,100] and metrics.block.fist.size()==1 and metrics.block.fist[0].result=="block","block")
    check(metrics.miss.hp==[100,100] and metrics.miss.fist.size()==1 and metrics.miss.fist[0].result=="miss","miss")
    check(metrics.mirror.hp==[76,100],"mirror")
    check(metrics.trade.hp==[76,76],"trade")
    check(metrics.jump.jump.size()==2 and metrics.jump.landings.size()==1,"free double jump")
    var off=W.new(52.,true,2,false)
    for t in 40:off.step({"edge":512} if t==12 else {},{})
    check(off.fist_events.is_empty() and off.actors[1].hp==100,"arsenal disabled")
    var doc:Dictionary=Asset.read(Asset.DIR+"jab.json")
    var authored=W.new(26.,true,2,true,1,doc)
    check(authored.authoring_error.is_empty() and not authored.authored_signature.is_empty(),"M jab compiled")
    for t in 60:authored.step({"edge":1} if t==0 else {},{})
    check(authored.actors[1].hp==92 and authored.contacts.size()==1,"M jab real contact in unified")
    metrics.authored_jab={"hp":authored.actors[1].hp,"contacts":authored.contacts,"signature":authored.authored_signature}
    metrics.failures=failures
    if visual:
        var f:=FileAccess.open(out.path_join("metrics.json"),FileAccess.WRITE)
        f.store_string(JSON.stringify(metrics,"\t"))
    print("UNIFIED_010 ",JSON.stringify({"hp":metrics.hit.hp,"peak":metrics.hit.peak,"travel":metrics.hit.target_travel,"jump":metrics.jump.jump,"hit_render_p95_us":metrics.hit.cpu_render_p95_us,"hit_png_p95_us":metrics.hit.png_p95_us,"failures":failures}))
    quit(0 if failures.is_empty() else 1)

