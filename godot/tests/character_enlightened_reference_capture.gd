extends SceneTree
const Profile=preload("res://lab/character_lab/profile.gd")
const Body=preload("res://lab/character_lab/body.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const PreviewPoses=preload("res://lab/character_lab/preview_poses.gd")
const W:int=600
const H:int=500
const CFG={"width":W,"height":H,"origin":[300,430],"outline":2,"ink":0xff000000,"light":[-.48,-.64,.6],"seams":false,"debug":true}
var failures:Array[String]=[]
var out:String
var raster
var body=Body.new()
var ref:Image
var profile:Dictionary

func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)

func render(d:Dictionary,pose:Dictionary,angle:int)->Dictionary:
    var rig=FK.new()
    rig.evaluate_spatial(pose,0)
    rig=Body.orbit(rig,angle)
    var cfg:Dictionary=CFG.duplicate(true)
    cfg.materials=Profile.materials(d)
    cfg.density=float(profile.reference.density)
    var result:Dictionary=raster.render(cfg,body.make(rig,pose,d))
    check(result.get("ok",false),"native raster "+str(result.get("error","")))
    if not result.get("ok",false):return {}
    var im:=Image.create_from_data(result.width,result.height,false,Image.FORMAT_RGBA8,result.rgba)
    var bounds:=im.get_used_rect()
    check(bounds.has_area() and bounds.position.x>0 and bounds.position.y>0 and bounds.end.x<W and bounds.end.y<H,"unclipped angle "+str(angle))
    return {"image":im,"bounds":[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y],"pixels":result.body_pixels,"cpu_us":result.cpu_us}

func reference_layer(alpha:float)->Image:
    var layer:=Image.create(W,H,false,Image.FORMAT_RGBA8)
    layer.fill(Color(0,0,0,0))
    var im:=ref.duplicate()
    im.convert(Image.FORMAT_RGBA8)
    var ratio:float=minf(float(W)/float(im.get_width()),float(H)/float(im.get_height()))*float(profile.reference.scale)
    var size:=Vector2i(roundi(im.get_width()*ratio),roundi(im.get_height()*ratio))
    im.resize(size.x,size.y,Image.INTERPOLATE_LANCZOS)
    var offset:Array=profile.reference.offset
    var pos:=Vector2i(roundi((W-size.x)*.5+float(offset[0])),roundi((H-size.y)*.5+float(offset[1])))
    var bytes:PackedByteArray=im.get_data()
    for i in range(3,bytes.size(),4):bytes[i]=roundi(float(bytes[i])*alpha)
    im.set_data(size.x,size.y,false,Image.FORMAT_RGBA8,bytes)
    layer.blend_rect(im,Rect2i(0,0,size.x,size.y),pos)
    return layer

func source_panel()->Image:
    var panel:=Image.create(W,H,false,Image.FORMAT_RGBA8)
    panel.fill(Color("#77736f"))
    panel.blend_rect(reference_layer(1.),Rect2i(0,0,W,H),Vector2i.ZERO)
    return panel

func save_pair(name:String,a:Image,b:Image)->void:
    var sheet:=Image.create(W*2,H,false,Image.FORMAT_RGBA8)
    sheet.fill(Color("#35434e"))
    sheet.blit_rect(a,Rect2i(0,0,W,H),Vector2i.ZERO)
    sheet.blend_rect(b,Rect2i(0,0,W,H),Vector2i(W,0))
    check(sheet.save_png(out.path_join(name))==OK,"save "+name)

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1 or not ClassDB.class_exists("PixelFXBodyRaster"):quit(2);return
    out=args[0]
    DirAccess.make_dir_recursive_absolute(out)
    raster=ClassDB.instantiate("PixelFXBodyRaster")
    profile=Profile.load_profile("res://lab/character_lab/profiles/enlightened.json")
    var control:=Profile.load_profile("res://lab/character_lab/profiles/control.json")
    check(not profile.is_empty() and not control.is_empty(),"load profiles")
    var path:=ProjectSettings.globalize_path("res://"+str(profile.reference.path)).simplify_path()
    ref=Image.new()
    check(ref.load(path)==OK and ref.get_width()==1024 and ref.get_height()==1800,"load original reference")
    if ref.is_empty():quit(1);return
    var pose:Dictionary=PreviewPoses.reference_fit()
    var reference:=source_panel()
    var front:=render(profile,pose,0)
    if front.is_empty():quit(1);return
    save_pair("reference-fit-side-by-side.png",reference,front.image)
    var overlay:=Image.create(W,H,false,Image.FORMAT_RGBA8)
    overlay.fill(Color("#35434e"))
    var translucent:=reference_layer(float(profile.reference.alpha))
    if bool(profile.reference.behind):
        overlay.blend_rect(translucent,Rect2i(0,0,W,H),Vector2i.ZERO)
        overlay.blend_rect(front.image,Rect2i(0,0,W,H),Vector2i.ZERO)
    else:
        overlay.blend_rect(front.image,Rect2i(0,0,W,H),Vector2i.ZERO)
        overlay.blend_rect(translucent,Rect2i(0,0,W,H),Vector2i.ZERO)
    check(overlay.save_png(out.path_join("reference-fit-overlay.png"))==OK,"save overlay")
    var turn:=Image.create(W*4,H,false,Image.FORMAT_RGBA8)
    turn.fill(Color("#35434e"))
    var angle_report:Array=[]
    for i in 4:
        var angle:int=i*90
        var result:=render(profile,pose,angle)
        if result.is_empty():continue
        turn.blend_rect(result.image,Rect2i(0,0,W,H),Vector2i(i*W,0))
        angle_report.append({"angle":angle,"bounds":result.bounds,"pixels":result.pixels,"cpu_us":result.cpu_us})
    check(turn.save_png(out.path_join("enlightened-turnaround-0-90-180-270.png"))==OK,"save turnaround")
    var base:=render(control,pose,0)
    if not base.is_empty():
        save_pair("enlightened-before-after-control.png",base.image,front.image)
    var report={"reference":path,"reference_sha256":FileAccess.get_sha256(path),"reference_size":[ref.get_width(),ref.get_height()],
        "profile":profile,"fit":profile.reference,
        "front":{"bounds":front.bounds,"pixels":front.pixels,"cpu_us":front.cpu_us},"turnaround":angle_report,"failures":failures}
    var f:=FileAccess.open(out.path_join("reference-fit.json"),FileAccess.WRITE)
    f.store_string(JSON.stringify(report,"  ",true))
    f.close()
    print("CHARACTER_ENLIGHTENED_REFERENCE ",JSON.stringify({"reference_sha256":report.reference_sha256,"front":front.bounds,"angles":angle_report,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
