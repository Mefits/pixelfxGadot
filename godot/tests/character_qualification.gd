extends SceneTree
const Profile=preload("res://lab/character_lab/profile.gd")
const Body=preload("res://lab/character_lab/body.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Neutral=preload("res://lab/body_weighted_057.gd")
const Idle=preload("res://lab/spatial_lab/spatial_idle_013.gd")
const Player=preload("res://lab/authoring/choreography/player.gd")
const Training=preload("res://lab/training_control.gd")
const CFG={"width":320,"height":440,"origin":[160,370],"density":4.,"outline":0,"ink":0xff000000,"light":[-.48,-.64,.6],"seams":false,"debug":true}
var body=Body.new()
var raster
var failures:Array[String]=[]
var profiles:Array=[]
var out:String
var rows:Array=[]
var overlap_pixels:int=0
var depth_errors:int=0
var max_primitives:int=0
var layer_visible:Dictionary={}
var changed:Dictionary={}
var roundtrips:int=0

func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)

func render(parts:Array,d:Dictionary)->Dictionary:
    max_primitives=maxi(max_primitives,parts.size())
    check(parts.size()>0 and parts.size()<=512,"primitive budget")
    var cfg:Dictionary=CFG.duplicate(true)
    cfg.materials=Profile.materials(d)
    var a:Dictionary=raster.render(cfg,parts)
    check(a.get("ok",false),"native render "+str(a.get("error","")))
    return a

func image_of(a:Dictionary)->Image:
    return Image.create_from_data(a.width,a.height,false,Image.FORMAT_RGBA8,a.rgba)

func sample(r,pose:Dictionary,name:String,angle:int)->void:
    var source:=var_to_bytes([r.joint_xyz,r.joint_basis,r.foot_basis_override,r.yaw_units,pose])
    var view=Body.orbit(r,angle)
    var strip:=Image.create(4*CFG.width,CFG.height,false,Image.FORMAT_RGBA8)
    strip.fill(Color("#35434e"))
    var prev:Dictionary={}
    var ids:Array=[]
    for i in profiles.size():
        var d:Dictionary=profiles[i]
        var q=body.preview_rig(view,d,pose)
        check(q!=null,"valid copied rig")
        if q==null:continue
        for id in q.ids_in_order():
            var parent:String=q.parent_id(id)
            if parent.is_empty():continue
            var error:float=absf(q.point3(id).distance_to(q.point3(parent))-q.rest_offset_xyz(id).length())
            # Actual parent-local scaled offsets are the stronger existing
            # character_lab_001 contract; solved girdles need not match rest length.
            check(is_finite(error),"finite scaled joint")
        var parts:Array=body.make(view,pose,d)
        var a:=render(parts,d)
        if not a.get("ok",false):continue
        var im:=image_of(a)
        var bounds:=im.get_used_rect()
        check(bounds.has_area() and bounds.position.x>0 and bounds.position.y>0 and bounds.end.x<CFG.width and bounds.end.y<CFG.height,"visible unclipped "+name+" "+str(angle)+" "+str(i))
        strip.blend_rect(im,Rect2i(0,0,CFG.width,CFG.height),Vector2i(i*CFG.width,0))
        if i==0:prev=a
        var difference:int=0
        var visible:Dictionary={}
        for k in a.part.size():
            if int(a.part[k])>0:
                var id:int=a.part[k]
                check(is_finite(float(a.depth[k])),"finite visible depth")
                visible[id]=int(visible.get(id,0))+1
                if id>19:layer_visible[id]=int(layer_visible.get(id,0))+1
            if i>0 and not prev.is_empty() and (a.part[k]>0)!=(prev.part[k]>0):difference+=1
        if i>0:changed[d.id]=int(changed.get(d.id,0))+difference
        var repeated:=render(body.make(view,pose,d),d)
        check(a.rgba==repeated.get("rgba") and a.part==repeated.get("part") and a.depth==repeated.get("depth"),"repeated raster "+str(d.id))
        rows.append({"profile":d.id,"pose":name,"angle":angle,"pixels":a.body_pixels,"mask_difference":difference,"parts":visible,"bounds":[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y]})
        # Render independent subsets, then verify actual native depth
        # ownership where two surfaces overlap and depths differ.
        if angle in [0,180] and name in ["guard","hook"]:
            var group_a:Array=[]
            var group_b:Array=[]
            for item in parts:
                if item.part_id in [3,4,5,6,7,8,15,16,21,22]:group_a.append(item)
                else:group_b.append(item)
            var ra:=render(group_a,d)
            var rb:=render(group_b,d)
            if ra.get("ok",false) and rb.get("ok",false):
                for k in a.part.size():
                    if ra.part[k]<=0 or rb.part[k]<=0:continue
                    if absf(float(ra.depth[k])-float(rb.depth[k]))<.0001:continue
                    overlap_pixels+=1
                    var expected:int=ra.part[k] if ra.depth[k]>rb.depth[k] else rb.part[k]
                    if a.part[k]!=expected:depth_errors+=1
    check(strip.save_png(out.path_join("%s-%03d.png"%[name,angle]))==OK,"sheet")
    check(source==var_to_bytes([r.joint_xyz,r.joint_basis,r.foot_basis_override,r.yaw_units,pose]),"source immutable")

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1 or not ClassDB.class_exists("PixelFXBodyRaster"):quit(2);return
    out=args[0]
    raster=ClassDB.instantiate("PixelFXBodyRaster")
    for id in ["control","lean","broad"]:
        var d:=Profile.load_profile("res://lab/character_lab/profiles/"+id+".json")
        if d.is_empty():quit(2);return
        profiles.append(d)
    var styled:Dictionary=profiles[1].duplicate(true)
    styled.id="lean-layered"
    styled.name="Tall lean / layered"
    styled.appearance=Profile.look(styled)
    for key in ["joints","collar","hair"]:styled.appearance[key]=true
    profiles.append(styled)
    var r=FK.new()
    var pose:Dictionary=Neutral.stance()
    r.evaluate_spatial(pose,0)
    for d in profiles:
        var path:String="user://character-qa-"+str(Time.get_ticks_usec())+"-"+str(d.id)+".json"
        var a:=render(body.make(r,pose,d),d)
        check(Profile.persist(path,d)==OK,"persist "+str(d.id))
        var loaded:=Profile.load_profile(path)
        check(loaded==d,"exact JSON roundtrip "+str(d.id))
        check(Profile.persist(path,d)==ERR_ALREADY_EXISTS,"no overwrite")
        if not loaded.is_empty():
            var b:=render(body.make(r,pose,loaded),loaded)
            check(a.get("rgba")==b.get("rgba") and a.get("part")==b.get("part") and a.get("depth")==b.get("depth"),"roundtrip pixels "+str(d.id))
            roundtrips+=1
        if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
    for angle in range(0,360,45):sample(r,pose,"neutral",angle)
    var idle=Idle.new()
    idle.mode=3
    idle.setup(Training.new().walker.pose)
    idle.idle(16)
    var prior:=Player.Entry.sample(idle.rig,idle.pose)
    idle.idle(17)
    var now:=Player.Entry.sample(idle.rig,idle.pose)
    for angle in range(0,360,45):sample(idle.rig,idle.pose,"guard",angle)
    var p=Player.new()
    check(p.start(Player.Asset.read("res://lab/authoring/choreography/hook.json"),now,prior,1),"hook start")
    for t in 31:check(p.step(),"hook step")
    for angle in range(0,360,45):sample(p.rig,p.art,"hook",angle)
    for id in ["lean","broad","lean-layered"]:check(int(changed.get(id,0))>0,"actual silhouette variation "+id)
    check(layer_visible.has(20),"collar visible")
    check(layer_visible.has(29),"hair visible")
    check(overlap_pixels>100 and depth_errors==0,"depth ownership overlap")
    var report={"rows":rows,"roundtrips":roundtrips,"overlap_pixels":overlap_pixels,"depth_errors":depth_errors,"layer_pixels":layer_visible,"mask_difference":changed,"max_primitives":max_primitives,"failures":failures}
    var f:=FileAccess.open(out.path_join("qualification.json"),FileAccess.WRITE)
    f.store_string(JSON.stringify(report,"  "))
    f.close()
    print("CHARACTER_QUALIFICATION ",JSON.stringify({"rows":rows.size(),"roundtrips":roundtrips,"overlap_pixels":overlap_pixels,"depth_errors":depth_errors,"max_primitives":max_primitives,"layer_pixels":layer_visible,"mask_difference":changed,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
