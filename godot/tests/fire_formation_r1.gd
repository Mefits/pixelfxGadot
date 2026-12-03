extends SceneTree
const Fire=preload("res://addons/pixelfx/native/fire_formation_r1.gd")
const Surface=preload("res://addons/pixelfx/native/surface.gd")
const Painter=preload("res://addons/pixelfx/native/painter.gd")
const TICKS:int=218
const CAPTURE_STEP:int=2
var fails:int=0
var checks:int=0
var out:String=""
func _initialize()->void:call_deferred("run")
func check(v:bool,msg:String)->void:
    checks+=1
    if not v:
        fails+=1
        print("FAIL ",msg)
func run()->void:
    var args:PackedStringArray=OS.get_cmdline_user_args()
    out=args[0] if not args.is_empty() else ProjectSettings.globalize_path("res://../fire-results")
    DirAccess.make_dir_recursive_absolute(out)
    var vp:=SubViewport.new()
    vp.size=Vector2i(Fire.W,Fire.H*3)
    vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(vp)
    var bg:=ColorRect.new()
    bg.size=Vector2(vp.size)
    bg.color=Color("#151b26")
    vp.add_child(bg)
    var surfaces:Array=[]
    var engines:Array=[]
    for i in range(3):
        var s=Surface.new()
        vp.add_child(s)
        s.position.y=i*Fire.H
        s.configure(Fire.W,Fire.H)
        surfaces.append(s)
        engines.append(Fire.new())
    var oracle=Fire.new()
    var p=Painter.new(Fire.W,Fire.H)
    var counts:Array=[[],[],[]]
    var costs:Array=[[],[],[]]
    var update_costs:Array=[]
    var edge_pixels:int=0
    await process_frame
    for t in range(TICKS):
        for i in range(3):
            var f=engines[i]
            var s=surfaces[i]
            var begin:int=Time.get_ticks_usec()
            f.draw(s.painter,i,t)
            costs[i].append(Time.get_ticks_usec()-begin)
            var count:int=0
            for y in range(Fire.H):
                for x in range(Fire.W):
                    if s.painter.color[y*Fire.W+x]!=0:
                        count+=1
                        if x<=2 or x>=Fire.W-3 or y<=2 or y>=Fire.H-3:edge_pixels+=1
            counts[i].append(count)
            if t%18==0:
                if i==0:oracle.draw(p,i,t)
                else:f.draw(p,i,t)
                check(p.rgba_bytes()==s.painter.rgba_bytes() and p.rgba_bytes(true)==s.painter.rgba_bytes(true),"same tick exact %d/%d"%[i,t])
            if t%CAPTURE_STEP==0:s.present()
        var step_start:int=Time.get_ticks_usec()
        engines[1].step()
        update_costs.append(Time.get_ticks_usec()-step_start)
        engines[2].step()
        check(engines[1].heat==engines[2].heat,"shared transport equal")
        if t%CAPTURE_STEP==0:
            await RenderingServer.frame_post_draw
            var im:Image=vp.get_texture().get_image()
            check(im!=null and not im.is_empty(),"viewport")
            if im!=null:
                check(im.save_png(out.path_join("frame_%03d.png"%int(t/CAPTURE_STEP)))==OK,"save viewport")
    for i in range(3):
        check(counts[i][0]==0,"empty start")
        check(counts[i][80]>40,"established flame")
        check(counts[i][110]>0,"after release still exists")
        check(counts[i][-1]<counts[i][80]*.15,"decay")
    check(edge_pixels==0,"no clipped visible flame")
    var other=Fire.new()
    var original=Fire.new()
    for t in range(120):
        other.step()
        original.step()
        if t%15==0:check(other.heat==original.heat,"same seed evolution")
    var stats:Array=[]
    for i in range(3):
        var a:Array=costs[i].duplicate()
        a.sort()
        stats.append({"name":Fire.NAMES[i],"peak_pixels":counts[i].max(),"render_p95_us":a[ceili(.95*a.size())-1],"render_max_us":a[-1],"at_tick_80":counts[i][80],"at_tick_110":counts[i][110],"end":counts[i][-1]})
    update_costs.sort()
    var data:Dictionary={"checks":checks,"failures":fails,"frames":TICKS/CAPTURE_STEP,"ticks":TICKS,"seed":713,"capture_fps":30,"raster_size":[Fire.W,Fire.H],"variants":stats,"edge_pixels":edge_pixels,"transport_p95_us":update_costs[ceili(.95*update_costs.size())-1],"transport_max_us":update_costs[-1]}
    var file:=FileAccess.open(out.path_join("metrics.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(data,"  "))
    print("FIRE_FORMATION ",JSON.stringify(data))
    quit(1 if fails else 0)
