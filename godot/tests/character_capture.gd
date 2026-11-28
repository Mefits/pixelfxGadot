extends SceneTree
const Profile=preload("res://lab/character_lab/profile.gd")
const Body=preload("res://lab/character_lab/body.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Neutral=preload("res://lab/body_weighted_057.gd")
const Idle=preload("res://lab/spatial_lab/spatial_idle_013.gd")
const Training=preload("res://lab/training_control.gd")
const Player=preload("res://lab/authoring/choreography/player.gd")
const Original=preload("res://lab/spatial_lab/spatial_body.gd")
const CFG={"width":320,"height":440,"origin":[160,370],"density":4.,"ink":0xff000000,"outline":2,"light":[-.48,-.64,.6],"seams":false}
var raster
var body=Body.new()
var original=Original.new()
var profiles:Array=[]
var failures:Array[String]=[]
var out:String
var frames:int=0

func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)

func capture(r,pose:Dictionary,series:String,t:int)->void:
    var before:=var_to_bytes([r.joint_xyz,r.joint_basis,r.foot_basis_override,r.yaw_units,pose])
    var result_image:=Image.create(profiles.size()*CFG.width,CFG.height,false,Image.FORMAT_RGBA8)
    result_image.fill(Color("#35434e"))
    for i in profiles.size():
        var d:Dictionary=profiles[i]
        var cfg:Dictionary=CFG.duplicate(true)
        cfg.materials=Profile.materials(d)
        var parts:Array=body.make(r,pose,d)
        if i==0:check(parts==original.make(r,pose),"control primitive parity")
        check(parts.size()>0 and parts.size()<=512,"primitive budget")
        var result:Dictionary=raster.render(cfg,parts)
        if not result.get("ok",false):check(false,"native raster "+series+":"+str(t)+" "+str(result));return
        var im:=Image.create_from_data(result.width,result.height,false,Image.FORMAT_RGBA8,result.rgba)
        var bounds:=im.get_used_rect()
        check(bounds.has_area() and bounds.position.x>0 and bounds.position.y>0 and bounds.end.x<CFG.width and bounds.end.y<CFG.height,"visible unclipped "+series+":"+str(t))
        result_image.blend_rect(im,Rect2i(0,0,CFG.width,CFG.height),Vector2i(i*CFG.width,0))
    check(before==var_to_bytes([r.joint_xyz,r.joint_basis,r.foot_basis_override,r.yaw_units,pose]),"source rig unchanged")
    check(result_image.save_png(out.path_join("%s-%03d.png"%[series,t]))==OK,"capture")
    frames+=1

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1 or not ClassDB.class_exists("PixelFXBodyRaster"):quit(2);return
    out=args[0]
    DirAccess.make_dir_recursive_absolute(out)
    raster=ClassDB.instantiate("PixelFXBodyRaster")
    for id in ["control","lean","broad","lean-layered","enlightened"]:
        var p:=Profile.load_profile("res://lab/character_lab/profiles/"+id+".json")
        if p.is_empty():push_error("Invalid profile "+id);quit(2);return
        profiles.append(p)
    var r=FK.new()
    var art:Dictionary=Neutral.stance()
    for t in 60:
        r.evaluate_spatial(art,roundi(t*FK.TURN/60.))
        capture(r,art,"turn",t)
    var idle=Idle.new()
    idle.mode=3
    idle.setup(Training.new().walker.pose)
    for t in 48:
        if not idle.idle(t).accepted:check(false,"idle");break
        capture(idle.rig,idle.pose,"guard",t)
    idle.idle(16)
    var prior:=Player.Entry.sample(idle.rig,idle.pose)
    idle.idle(17)
    var now:=Player.Entry.sample(idle.rig,idle.pose)
    var p=Player.new()
    if not p.start(Player.Asset.read("res://lab/authoring/choreography/hook.json"),now,prior,1):check(false,"hook start")
    else:
        for t in p.frames.size():
            if not p.step():check(false,"hook step");break
            capture(p.rig,p.art,"hook",t)
    print("CHARACTER_CAPTURE ",JSON.stringify({"frames":frames,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
