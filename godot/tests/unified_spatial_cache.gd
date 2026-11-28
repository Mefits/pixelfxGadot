extends SceneTree
const W=preload("res://lab/unified_motion/spatial_world.gd")
const V=preload("res://lab/unified_010/view.gd")
const Entry=preload("res://lab/spatial_lab/spatial_motion_entry.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Body=preload("res://lab/spatial_lab/spatial_body.gd")
const Training=preload("res://lab/training_control.gd")
const Cache=preload("res://lab/unified_motion/spatial_parts_cache.gd")

# Recreate the original raster path from the supplied geometry; no image cache.
class ReferenceView extends "res://lab/unified_010/view.gd":
    func spatial_image(config:Dictionary,parts:Array,slot:int)->Image:
        var own:Array=parts.duplicate(true)
        if slot==1:
            for part in own:
                if part.material_id==1:part.material_id=3
        var q:Dictionary=raster.render(config,own)
        if not q.get("ok",false):return null
        var im:=Image.create_from_data(q.width,q.height,false,Image.FORMAT_RGBA8,q.rgba)
        if slot==1:im.flip_x()
        return im

class CountingView extends "res://lab/unified_010/view.gd":
    var spatial_native_calls:int=0
    func native_image(config:Dictionary,parts:Array,slot:int)->Image:
        if config.width==180*density:spatial_native_calls+=1
        return super.native_image(config,parts,slot)

var failures:Array[String]=[]
var results:Dictionary={}
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg);print("FAIL ",msg)
func deeply_readonly(v:Variant)->bool:
    if v is Array:
        if not v.is_read_only():return false
        for x in v:
            if not deeply_readonly(x):return false
    elif v is Dictionary:
        if not v.is_read_only():return false
        for k in v:
            if not deeply_readonly(v[k]):return false
    return true
func stats(values:Array)->Dictionary:
    if values.is_empty():return {}
    values.sort()
    return {"n":values.size(),"p50_us":values[ceili(values.size()*.5)-1],"p95_us":values[ceili(values.size()*.95)-1],"p99_us":values[ceili(values.size()*.99)-1],"max_us":values[-1]}

func clips()->void:
    var w=W.new(52.,true,2,true,1,{},false,{},[{},{}],true,true)
    var rig=FK.new()
    var body=Body.new()
    for id in w.spatial_clips:
        var clip=w.spatial_clips[id]
        var before:PackedByteArray=var_to_bytes(clip.frames)
        for age in clip.frames.size():
            var s:Dictionary=clip.sample(age)
            Entry.write_exact(rig,s)
            var original:Array=body.make(rig,s.pose)
            var cached:Array=clip.parts(age)
            check(var_to_bytes(original)==var_to_bytes(cached),"fresh parts byte parity "+id)
            check(deeply_readonly(cached),"deep immutable mesh "+id)
            check(is_same(cached,clip.parts(age)),"repeated sample identity "+id)
            check(clip._parts_cache.entries.size()<=Cache.LIMIT,"bounded clip cache "+id)
            for joint in s.xyz:
                var p:Vector3=s.xyz[joint]
                check(clip.point(age,joint)==Vector2(p.x,p.y),"original point "+id)
            for side in s.toes:
                var p:Vector3=s.toes[side]
                check(clip.toe(age,side)==Vector2(p.x,p.y),"original toe "+id)
            # Public sample still has the original independent-copy contract.
            s.xyz.hips=Vector3(1e6,1e6,1e6)
            check(clip.point(age,"hips")!=Vector2(1e6,1e6),"sample independence "+id)
        check(before==var_to_bytes(clip.frames),"source frames unchanged "+id)
        var another=W.new(52.,true,2,true,1,{},false,{},[{},{}],true,true)
        var first:Array=clip.parts(clip.marker)
        var second:Array=another.spatial_clips[id].parts(clip.marker)
        check(not is_same(first,second) and first==second,"no cross-world mesh sharing "+id)
    var kick=w.spatial_clips.spatial_g20
    var old:Array=kick.parts(0)
    check(kick.bake(Training.new().walker.pose),"rebake")
    check(kick._parts_cache.entries.is_empty(),"rebake clears cache")
    check(not is_same(old,kick.parts(0)) and old==kick.parts(0),"rebake produces fresh exact mesh")

func exercise(id:String,mirror:bool,both:bool=false)->Dictionary:
    var gap:float=52. if id=="spatial_hook" else 22.
    var w=W.new(gap,true,2,true,1,{},false,{},[{},{}],true,true)
    var a=CountingView.new()
    var b=ReferenceView.new()
    a.extended=true
    b.extended=true
    var samples:Array=[]
    var direct:Array=[]
    var active:int=0
    var reused:int=0
    var side:int=int(mirror)
    var images:int=0
    for t in 85:
        var cmd:Array=[{},{}]
        if t==0:
            cmd[side]={"action":id}
            if both:cmd[1-side]={"action":id}
        if id=="spatial_hook" and t>=10:cmd[1-side]={"forward":true,"sprint":true}
        w.step(cmd[0],cmd[1])
        var before:PackedByteArray=w.save()
        var ref_image:Image=b.render(w)
        var actual:Image=a.render(w)
        check(ref_image!=null and actual!=null,"native image "+id)
        if ref_image!=null and actual!=null:
            check(ref_image.get_data()==actual.get_data(),"exact full image "+id)
            images+=1
        check(before==w.save(),"read-only renderer "+id)
        if w.spatial_active(side):
            active+=1
            # Mutable transition parts use the original native fallback.
            var p:Array=w.spatial_parts(side)
            if p.is_read_only() and t%5==0:
                var prev:int=a.spatial_native_calls
                var start:int=Time.get_ticks_usec()
                actual=a.render(w)
                samples.append(Time.get_ticks_usec()-start)
                start=Time.get_ticks_usec()
                ref_image=b.render(w)
                direct.append(Time.get_ticks_usec()-start)
                check(actual!=null and ref_image!=null and actual.get_data()==ref_image.get_data(),"cached repeat pixels "+id)
                if not both:
                    check(a.spatial_native_calls==prev,"same immutable mesh skips raster "+id)
                reused+=1
            if t==20:
                a.extended=false;b.extended=false
                actual=a.render(w);ref_image=b.render(w)
                check(actual!=null and ref_image!=null and actual.get_data()==ref_image.get_data(),"density cache key "+id)
                a.extended=true;b.extended=true
        check(before==w.save(),"state unchanged after repeat "+id)
    check(active>0 and reused>0 and images==85,"spatial cache exercised "+id)
    return {"frames":images,"active_frames":active,"repeat_frames":reused,"cached_repeat_render":stats(samples),"reference_repeat_render":stats(direct),"contacts":w.contacts}

func run()->void:
    if not ClassDB.class_exists("PixelFXBodyRaster") or not ClassDB.class_exists("PixelFXAuraRaster"):
        push_error("Native raster classes missing")
        quit(1)
        return
    clips()
    results.g20_left=exercise("spatial_g20",false)
    results.g20_right=exercise("spatial_g20",true)
    results.hook_right=exercise("spatial_hook",true)
    results.both=exercise("spatial_g20",false,true)
    print("SPATIAL_CACHE ",JSON.stringify({"cases":results,"failures":failures}))
    var args:=OS.get_cmdline_user_args()
    if not args.is_empty():
        var f:=FileAccess.open(args[0].path_join("spatial-cache.json"),FileAccess.WRITE)
        check(f!=null,"report file")
        if f!=null:f.store_string(JSON.stringify({"cases":results,"failures":failures},"\t"));f.close()
    quit(0 if failures.is_empty() else 1)
