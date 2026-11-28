extends SceneTree
## Exact comparison with the former always-composite FX path, and trusted
## snapshot envelope acceptance/restore parity. No visual or state tolerance.
const W=preload("res://lab/unified_motion/spatial_world.gd")
const A=preload("res://lab/unified_motion/authored_world.gd")
const V=preload("res://lab/unified_010/view.gd")
const Asset=preload("res://lab/authoring/asset.gd")

class ProfileView extends "res://lab/unified_010/view.gd":
    var empty_ink_us:Array=[]
    var active_ink_us:Array=[]
    var spatial_core_us:Array=[]
    var spatial_native_total_us:Array=[]
    var flat_core_us:Array=[]
    var flat_native_total_us:Array=[]
    var force_composite:bool=false

    func composite_ink(out:Image,drew:bool)->void:
        var start:int=Time.get_ticks_usec()
        super.composite_ink(out,drew or force_composite)
        var elapsed:int=Time.get_ticks_usec()-start
        if drew:active_ink_us.append(elapsed)
        else:empty_ink_us.append(elapsed)

    func native_image(config:Dictionary,parts:Array,slot:int)->Image:
        # Same original native path. Record C++ core separately from the
        # GDScript/native marshaling and image conversion around it.
        var start:int=Time.get_ticks_usec()
        var q:Dictionary=raster.render(config,parts)
        if not q.get("ok",false):return null
        var im:=Image.create_from_data(q.width,q.height,false,Image.FORMAT_RGBA8,q.rgba)
        if slot==1:im.flip_x()
        var elapsed:int=Time.get_ticks_usec()-start
        if config.width==180*density:
            spatial_core_us.append(q.cpu_us)
            spatial_native_total_us.append(elapsed)
        else:
            flat_core_us.append(q.cpu_us)
            flat_native_total_us.append(elapsed)
        return im

var failures:Array[String]=[]
var results:Dictionary={}
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)
func stats(values:Array)->Dictionary:
    if values.is_empty():return {}
    var a:Array=values.duplicate()
    a.sort()
    return {"n":a.size(),"p50_us":a[ceili(a.size()*.5)-1],"p95_us":a[ceili(a.size()*.95)-1],"p99_us":a[ceili(a.size()*.99)-1],"max_us":a[-1]}

func pair(id:String,t:int)->Array:
    var a:Dictionary={}
    var b:Dictionary={}
    match id:
        "g20":
            if t==0:a.action="spatial_g20"
        "hook":
            if t==0:b.action="spatial_hook"
            if t>=10:a={"forward":true,"sprint":true}
        "mixed":
            if t==4:a.edge=32
            if t==40:a.edge=64
            if t==75:a.edge=128
            if t==112:a.edge=512
            if t in [10,20]:b.edge=256
            if t>30 and t<38:b.forward=true
        "low":
            var route:Dictionary={8:"launch",22:"chase",26:"air_cross",35:"air_pulse",44:"slam",61:W.LowAction}
            if route.has(t):a.action=route[t]
            if t in [59,60]:a={"forward":true,"sprint":true}
            if t>=125:b.back=true
        "style":
            if t==8:a.action="cross"
            if t==50:a.action="jab"
    return [a,b]

func render_case(id:String,gap:float,ticks:int)->Dictionary:
    var w=W.new(gap,true,2,true,1,{},id=="low",{},[{},{}],true,id in ["g20","hook"])
    var fast=ProfileView.new()
    var old=ProfileView.new()
    old.force_composite=true
    fast.extended=true
    old.extended=true
    fast.stylized=id=="style"
    old.stylized=id=="style"
    var frames:int=0
    for t in ticks:
        var cmd:Array=pair(id,t)
        w.step(cmd[0],cmd[1])
        # Exercise both canvas densities, then return to normal C settings.
        fast.extended=t!=10
        old.extended=fast.extended
        fast.enabled=t!=20
        old.enabled=fast.enabled
        var before:PackedByteArray=w.save()
        var im:Image=fast.render(w)
        var reference:Image=old.render(w)
        check(im!=null and reference!=null,"native image "+id)
        if im!=null and reference!=null:
            check(im.get_data()==reference.get_data(),"exact pixels "+id)
            frames+=1
        check(w.save()==before,"read-only view "+id)
    check(frames==ticks and not fast.empty_ink_us.is_empty(),"empty overlay exercised "+id)
    check(not fast.active_ink_us.is_empty(),"active overlay exercised "+id)
    return {"frames":frames,"contacts":w.contacts,"empty_fast":stats(fast.empty_ink_us),"empty_reference":stats(old.empty_ink_us),"active_fast":stats(fast.active_ink_us),"active_reference":stats(old.active_ink_us),"spatial_native_core":stats(fast.spatial_core_us),"spatial_native_total":stats(fast.spatial_native_total_us),"flat_native_core":stats(fast.flat_core_us),"flat_native_total":stats(fast.flat_native_total_us)}

# Previous acceptance predicates, applied to the same real and malformed
# envelopes; nested dynamic payloads are never accepted by weakening checks.
func legacy_authored(bytes:PackedByteArray,signature:String)->bool:
    var s:Variant=bytes_to_var(bytes)
    return s is Array and s.size()==3 and s[0]==11 and s[1]==signature and s[2] is PackedByteArray
func legacy_down(bytes:PackedByteArray,enabled:bool,signature:String)->bool:
    var s:Variant=bytes_to_var(bytes)
    return s is Array and s.size()==5 and s[0]==12 and s[1]==enabled and s[2] is PackedByteArray and legacy_authored(s[2],signature)

func down_envelope(bytes:PackedByteArray)->PackedByteArray:
    # Spatial -> workshop -> unified_010 -> knockdown.
    for _i in 3:bytes=bytes_to_var(bytes)[1]
    return bytes

func snapshots()->Dictionary:
    var w=W.new(26.,true,2,true,1,{},true)
    var off=W.new(26.,true,2,true,1,{},false)
    var doc:Dictionary=Asset.read(Asset.DIR+"jab.json")
    var authored=A.new(26.,true,2,true,doc)
    var normal=A.new(26.)
    var a_bytes:PackedByteArray=authored.save()
    var a:Array=bytes_to_var(a_bytes)
    var a_bad:Array=a.duplicate()
    a_bad[0]=99
    for blob in [a_bytes,normal.save(),var_to_bytes(a_bad),var_to_bytes([11,authored.authored_signature,{}]),var_to_bytes("invalid")]:
        check(authored.accepts_snapshot(blob)==legacy_authored(blob,authored.authored_signature),"authored validation parity")
    var states:Array=[]
    var events:Array=[]
    for t in 110:
        states.append(w.save())
        var cmd:Array=pair("low",t)
        w.step(cmd[0],cmd[1])
        events.append(w.events.duplicate(true))
    states.append(w.save())
    check(w.actors[1].hp==49 and w.knockdown_log==[[50,1,"slam"],[58,1,"land"],[74,1,"ground_relaunch"]],"actual low route before snapshot replay")
    var fresh=W.new(26.,true,2,true,1,{},true)
    var attempts:int=0
    for at in [0,8,50,58,68,74,75,90,100]:
        var blob:PackedByteArray=states[at]
        var down:PackedByteArray=down_envelope(blob)
        var outer:Array=bytes_to_var(down)
        var invalid:Array=outer.duplicate()
        invalid[0]=99
        var wrong_parent:Array=outer.duplicate()
        var inner:Array=bytes_to_var(outer[2])
        inner[1]="different authoring"
        wrong_parent[2]=var_to_bytes(inner)
        for sample in [down,down_envelope(off.save()),var_to_bytes(invalid),var_to_bytes(wrong_parent),var_to_bytes({})]:
            check(fresh.accepts_knockdown_snapshot(sample)==legacy_down(sample,true,fresh.authored_signature),"knockdown validation parity")
        fresh.restore(blob)
        check(fresh.save()==blob,"roundtrip unchanged envelope")
        for t in range(at,mini(at+12,110)):
            var cmd:Array=pair("low",t)
            fresh.step(cmd[0],cmd[1])
            check(fresh.events==events[t] and fresh.save()==states[t+1],"restore/resim state and events")
            attempts+=1
    return {"restore_anchors":9,"resim_ticks":attempts,"snapshot_bytes":states[-1].size()}

func run()->void:
    if not ClassDB.class_exists("PixelFXBodyRaster") or not ClassDB.class_exists("PixelFXAuraRaster"):
        push_error("Native raster required")
        quit(1)
        return
    results.g20=render_case("g20",22.,90)
    results.hook=render_case("hook",52.,90)
    results.mixed=render_case("mixed",45.,150)
    results.low=render_case("low",26.,110)
    results.style=render_case("style",26.,90)
    results.snapshots=snapshots()
    print("LOCAL_HOTPATHS ",JSON.stringify({"cases":results,"failures":failures}))
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty():
        var f:=FileAccess.open(args[0].path_join("local-hotpaths.json"),FileAccess.WRITE)
        check(f!=null,"report output")
        if f!=null:f.store_string(JSON.stringify({"cases":results,"failures":failures},"\t"));f.close()
    quit(0 if failures.is_empty() else 1)
