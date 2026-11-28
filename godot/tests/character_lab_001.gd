extends SceneTree
const Profile=preload("res://lab/character_lab/profile.gd")
const CharacterSkin=preload("res://lab/character_lab/body.gd")
const SpatialSkin=preload("res://lab/spatial_lab/spatial_body.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Training=preload("res://lab/training_control.gd")
const Idle=preload("res://lab/spatial_lab/spatial_idle_013.gd")
const DIR="res://lab/character_lab/profiles/"
var failures:Array[String]=[]
var skin=CharacterSkin.new()
var baseline=SpatialSkin.new()
var samples:int=0
var max_primitives:int=0
var max_offset_error:float=0.
var max_floor_error:float=0.

func _initialize()->void:call_deferred("run")

func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)

func same_rig(a,b)->bool:
    for id in a.ids_in_order():
        if a.point3(id).distance_to(b.point3(id))>1e-4:return false
        var x:Basis=a.joint_basis[id]
        var y:Basis=b.joint_basis[id]
        if x.x.distance_to(y.x)>1e-5 or x.y.distance_to(y.y)>1e-5 or x.z.distance_to(y.z)>1e-5:return false
    return true

func validation()->Array:
    var profiles:Array=[]
    for id in ["control","lean","broad","enlightened"]:
        var d:Dictionary=Profile.load_profile(DIR+id+".json")
        check(not d.is_empty() and Profile.problem(d).is_empty(),"load "+id)
        if d.is_empty():return []
        check(d.id==id,"stable profile id")
        profiles.append(d)
    check(profiles[0]==Profile.defaults(),"canonical defaults and fixture agree")
    check(Profile.load_profile(DIR+"missing.json").is_empty(),"missing profile fails closed")
    var clean:Dictionary=Profile.defaults()
    for value in [null,true,2,"1",1.1,INF,NAN]:
        var d:Dictionary=clean.duplicate(true)
        d.version=value
        check(not Profile.problem(d).is_empty(),"reject unsupported version")
    for key in Profile.SHAPE_KEYS:
        var invalid_scales:Array=[null,true,"1",.69,INF,NAN]
        var max_invalid:float=1.61 if key in ["chest_volume","thigh_volume"] else 1.51 if key in ["pec_volume","shoulder_volume","upper_arm_volume"] else 1.31
        invalid_scales.append(max_invalid)
        for v in invalid_scales:
            var d:Dictionary=clean.duplicate(true)
            d.shape[key]=v
            check(not Profile.problem(d).is_empty(),"reject invalid scale "+key)
    for key in Profile.SHAPE_KEYS:
        var missing_shape:Dictionary=clean.duplicate(true)
        missing_shape.shape.erase(key)
        check(not Profile.problem(missing_shape).is_empty(),"reject missing shape "+key)
    for color in [null,-1,4294967296,1.5,INF,NAN,true,"4294967295"]:
        var d:Dictionary=clean.duplicate(true)
        d.palette[0][0]=color
        check(not Profile.problem(d).is_empty(),"reject invalid packed color")
    var invalid:Dictionary=clean.duplicate(true)
    invalid.palette.pop_back()
    check(not Profile.problem(invalid).is_empty(),"reject missing material")
    invalid=clean.duplicate(true)
    invalid.palette[1].pop_back()
    check(not Profile.problem(invalid).is_empty(),"reject incomplete material")
    invalid=clean.duplicate(true)
    invalid.id="../other"
    check(not Profile.problem(invalid).is_empty(),"reject path-like id")
    invalid=clean.duplicate(true)
    invalid.shape=[]
    check(not Profile.problem(invalid).is_empty(),"reject non-dictionary shape")
    var isolated:Dictionary=Profile.defaults()
    isolated.palette[0][0]=0
    isolated.shape.leg=1.2
    check(Profile.defaults()==clean,"defaults not shared mutable data")
    check(profiles[0].shape.size()==Profile.SHAPE_KEYS.size(),"legacy profiles migrate optional anatomy channels")
    check(is_equal_approx(profiles[1].shape.pelvis_width,profiles[1].shape.hip),"legacy hip width migration")
    check(profiles[3].has("reference") and profiles[3].reference.path.find("Просветленный.jpg")>=0,"reference fit saved in profile")
    check(CharacterSkin.scale_for("hips",clean.shape)==Vector3.ONE,"root rest offset is not scaled")
    return profiles

func inspect(parts:Array)->void:
    max_primitives=maxi(max_primitives,parts.size())
    check(parts.size()>0 and parts.size()<=512,"native primitive budget")
    for p in parts:
        check(int(p.part_id)>=1 and int(p.part_id)<=19,"stable part ids")
        var expected:int=1 if int(p.part_id)-1 in [0,2,3,8,9] else (2 if int(p.part_id)-1 in [5,6,7,11,12,13,15,17] else 0)
        check(p.material_id==expected,"stable material roles")
        if p.type=="triangle":
            for key in ["a","b","c","na","nb","nc"]:
                var v:=Vector3(p[key][0],p[key][1],p[key][2])
                check(v.is_finite(),"finite primitive")
                if key in ["na","nb","nc"]:check(absf(v.length()-1.)<.0001,"unit normal")
        else:
            check(p.type=="ellipsoid","known native primitive type")
            for x in p.radii:check(is_finite(float(x)) and float(x)>0.,"valid head radii")

func sample(r,pose:Dictionary,profiles:Array)->void:
    var xyz:Dictionary=r.joint_xyz.duplicate()
    var bases:Dictionary=r.joint_basis.duplicate()
    var points:Dictionary=r.points.duplicate()
    var feet:Dictionary=r.foot_basis_override.duplicate()
    var old_pose:Dictionary=pose.duplicate(true)
    var control:Array=baseline.make(r,pose)
    var rest:Dictionary={}
    for id in r.ids_in_order():rest[id]=r.rest_offset_xyz(id)
    for d in profiles:
        var before:Dictionary=d.duplicate(true)
        var q=skin.preview_rig(r,d,pose)
        if q==null:
            check(false,"preview rig created")
            continue
        check(q!=r and q.ids_in_order()==r.ids_in_order(),"separate identical graph")
        check(q.yaw_units==r.yaw_units and q.joint_basis==bases and q.foot_basis_override==feet,"solved orientations and foot overrides preserved")
        var floor_error:float=absf(CharacterSkin.floor_proxy(q,pose,float(d.shape.foot))-CharacterSkin.floor_proxy(r,pose,1.))
        max_floor_error=maxf(max_floor_error,floor_error)
        check(floor_error<.0001,"same deepest sole proxy")
        for id in q.ids_in_order():
            var pos:Vector3=q.point3(id)
            check(pos.is_finite() and q.point(id)==Vector2(pos.x,pos.y),"finite exact XY projection")
            var par:String=q.parent_id(id)
            check(par==r.parent_id(id),"stable parent id")
            var scale:Vector3=CharacterSkin.scale_for(id,d.shape)
            check(q.rest_offset_xyz(id).is_equal_approx(Vector3(rest[id])*scale),"scaled rest offset")
            if par.is_empty():continue
            var pb:Basis=bases[par]
            var old:Vector3=pb.inverse()*(Vector3(xyz[id])-Vector3(xyz[par]))
            var local:Vector3=pb.inverse()*(pos-q.point3(par))
            var error:float=local.distance_to(old*scale)
            max_offset_error=maxf(max_offset_error,error)
            check(error<.0001,"actual solved local translation "+id)
        var parts:Array=skin.make(r,pose,d)
        inspect(parts)
        check(parts==skin.make(r,pose,d),"repeatable primitive generation")
        if d.id=="control":
            check(q.joint_xyz==xyz and q.points==points,"exact canonical copied coordinates")
            check(parts==control,"exact canonical native primitive parity")
        else:
            check(parts!=control,"profile changes geometry "+str(d.id))
        check(d==before,"profile not mutated")
        samples+=1
    check(r.joint_xyz==xyz and r.joint_basis==bases and r.points==points and r.foot_basis_override==feet and pose==old_pose,"input solved rig and pose not mutated")
    for id in r.ids_in_order():check(r.rest_offset_xyz(id)==rest[id],"original rest immutable")

func run()->void:
    var profiles:Array=validation()
    if profiles.size()!=4:
        print("CHARACTER_LAB_001 validation failed ",failures)
        quit(1)
        return
    var r=FK.new()
    var pose:Dictionary=Training.new().walker.pose.duplicate(true)
    for yaw in [0,8192,16384,32768,49152,65536,-16384]:
        r.lift_legacy(pose,yaw)
        sample(r,pose,profiles)
    var moving:Dictionary=pose.duplicate(true)
    moving.angles.hips=12.
    moving.angles.chest=-20.
    moving.angles.shoulder_near=60.
    moving.angles.elbow_far=-45.
    moving.angles.foot_pitch_far=-25.
    r.evaluate_spatial(moving,73500,3.,4096,-2048,{"shoulder_near":9000,"thigh_far":-7777})
    sample(r,moving,profiles)
    # The real supported D idle exercises solved axes and overridden sole frames.
    var idle=Idle.new()
    idle.mode=3
    idle.setup(pose)
    for tick in [0,17,33]:
        var result:Dictionary=idle.idle(tick)
        check(result.accepted,"D idle support")
        if result.accepted:sample(idle.rig,pose,profiles)
    var old:Array=baseline.make(r,moving)
    for key in Profile.SHAPE_KEYS:
        var d:Dictionary=Profile.defaults()
        d.shape[key]=1.15
        check(skin.make(r,moving,d)!=old,"independent shape channel "+key)
    var shape_base:Dictionary=Profile.defaults()
    var rig_base=skin.preview_rig(r,shape_base,moving)
    for key in ["pelvis_width","shoulder_volume","chest_volume","pec_volume","upper_arm_volume","forearm_volume","thigh_volume","shin_volume","neck_width","head_width","head_height","head_depth"]:
        var volume_profile:Dictionary=shape_base.duplicate(true)
        volume_profile.shape[key]=1.15
        var volume_rig=skin.preview_rig(r,volume_profile,moving)
        check(same_rig(volume_rig,rig_base),"volume channel leaves solved joints unchanged "+key)
    var thigh_profile:Dictionary=shape_base.duplicate(true)
    thigh_profile.shape.thigh_length=1.15
    var thigh_rig=skin.preview_rig(r,thigh_profile,moving)
    var base_thigh:Vector3=r.joint_basis.thigh_near.inverse()*(r.point3("knee_near")-r.point3("thigh_near"))
    var fit_thigh:Vector3=thigh_rig.joint_basis.thigh_near.inverse()*(thigh_rig.point3("knee_near")-thigh_rig.point3("thigh_near"))
    var base_shin:Vector3=r.joint_basis.knee_near.inverse()*(r.point3("foot_near")-r.point3("knee_near"))
    var fit_shin:Vector3=thigh_rig.joint_basis.knee_near.inverse()*(thigh_rig.point3("foot_near")-thigh_rig.point3("knee_near"))
    check(fit_thigh.y>base_thigh.y and is_equal_approx(fit_thigh.x,base_thigh.x) and is_equal_approx(fit_thigh.z,base_thigh.z),"thigh length only extends its bone axis")
    check(fit_shin.is_equal_approx(base_shin),"thigh length does not change shin")
    var shin_profile:Dictionary=shape_base.duplicate(true)
    shin_profile.shape.shin_length=1.15
    var shin_rig=skin.preview_rig(r,shin_profile,moving)
    var fit_shin_only:Vector3=shin_rig.joint_basis.knee_near.inverse()*(shin_rig.point3("foot_near")-shin_rig.point3("knee_near"))
    var fit_thigh_only:Vector3=shin_rig.joint_basis.thigh_near.inverse()*(shin_rig.point3("knee_near")-shin_rig.point3("thigh_near"))
    check(fit_shin_only.y>base_shin.y and is_equal_approx(fit_shin_only.x,base_shin.x) and is_equal_approx(fit_shin_only.z,base_shin.z),"shin length only extends its bone axis")
    check(fit_thigh_only.is_equal_approx(base_thigh),"shin length does not change thigh")
    var base_upper:Vector3=r.joint_basis.shoulder_near.inverse()*(r.point3("elbow_near")-r.point3("shoulder_near"))
    var base_forearm:Vector3=r.joint_basis.elbow_near.inverse()*(r.point3("hand_near")-r.point3("elbow_near"))
    var upper_profile:Dictionary=shape_base.duplicate(true)
    upper_profile.shape.upper_arm_length=1.15
    var upper_rig=skin.preview_rig(r,upper_profile,moving)
    var fit_upper:Vector3=upper_rig.joint_basis.shoulder_near.inverse()*(upper_rig.point3("elbow_near")-upper_rig.point3("shoulder_near"))
    var upper_forearm:Vector3=upper_rig.joint_basis.elbow_near.inverse()*(upper_rig.point3("hand_near")-upper_rig.point3("elbow_near"))
    check(fit_upper.y>base_upper.y and is_equal_approx(fit_upper.x,base_upper.x) and is_equal_approx(fit_upper.z,base_upper.z),"upper arm length only extends its bone axis")
    check(upper_forearm.is_equal_approx(base_forearm),"upper arm length does not change forearm")
    var forearm_profile:Dictionary=shape_base.duplicate(true)
    forearm_profile.shape.forearm_length=1.15
    var forearm_rig=skin.preview_rig(r,forearm_profile,moving)
    var fit_forearm:Vector3=forearm_rig.joint_basis.elbow_near.inverse()*(forearm_rig.point3("hand_near")-forearm_rig.point3("elbow_near"))
    var forearm_upper:Vector3=forearm_rig.joint_basis.shoulder_near.inverse()*(forearm_rig.point3("elbow_near")-forearm_rig.point3("shoulder_near"))
    check(fit_forearm.y>base_forearm.y and is_equal_approx(fit_forearm.x,base_forearm.x) and is_equal_approx(fit_forearm.z,base_forearm.z),"forearm length only extends its bone axis")
    check(forearm_upper.is_equal_approx(base_upper),"forearm length does not change upper arm")
    var changed_palette:Dictionary=Profile.defaults()
    changed_palette.palette[0][0]=0
    check(skin.make(r,moving,changed_palette)==old,"palette has no geometry effect")
    var bad:Dictionary=Profile.defaults()
    bad.shape.leg=2.
    check(skin.make(r,moving,bad).is_empty() and skin.preview_rig(r,bad)==null,"invalid profile fails closed")
    r.evaluate_legacy(pose)
    check(skin.make(r,pose,profiles[0]).is_empty() and skin.preview_rig(r,profiles[0])==null,"requires solved Spatial FK")
    print("CHARACTER_LAB_001 ",JSON.stringify({"samples":samples,"max_primitives":max_primitives,"max_offset_error":max_offset_error,"max_floor_proxy_error":max_floor_error,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
