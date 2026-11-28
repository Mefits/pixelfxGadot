extends RefCounted
## Presentation-only proportion adapter over the existing Spatial body loft.
## Input r must be the original solved Spatial FK, not an already sized copy.
const Profile=preload("res://lab/character_lab/profile.gd")
const SpatialBody=preload("res://lab/spatial_lab/spatial_body.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Support=preload("res://lab/spatial_lab/spatial_support.gd")
const Appearance=preload("res://lab/character_lab/appearance.gd")
var spatial=SpatialBody.new()
var appearance=Appearance.new()

static func scale_for(id:String,s:Dictionary)->Vector3:
    match id:
        "hips":return Vector3.ONE
        "knee_far","knee_near":return Vector3(float(s.leg),float(s.leg)*float(s.thigh_length),float(s.leg))
        "foot_far","foot_near":return Vector3(float(s.leg),float(s.leg)*float(s.shin_length),float(s.leg))
        "chest":return Vector3.ONE*float(s.torso)
        "head":return Vector3.ONE*float(s.neck)
        "elbow_far","elbow_near":return Vector3(float(s.upper),float(s.upper)*float(s.upper_arm_length),float(s.upper))
        "hand_far","hand_near":return Vector3(float(s.fore),float(s.fore)*float(s.forearm_length),float(s.fore))
        "shoulder_far","shoulder_near":return Vector3(float(s.shoulder),float(s.torso),float(s.shoulder))
        "thigh_far","thigh_near":return Vector3(float(s.hip),1.,float(s.hip))
    return Vector3.ONE

# A shared heel/toe envelope proxy, not collision or an IK target.
# Preserve the deepest sole proxy relative to the source (Y is down).
static func floor_proxy(r,pose:Dictionary,foot_scale:float)->float:
    var deepest:float=-INF
    for side in ["far","near"]:
        var sole:Basis=Support.foot_frame(r,pose,side)
        var ankle:Vector3=r.point3("foot_"+side)
        for x in [-1.65,3.75]:
            deepest=maxf(deepest,(ankle+sole*Vector3(float(x),.35,0.)*foot_scale).y)
    return deepest

func preview_rig(r,d:Dictionary,pose:Dictionary={}):
    if not Profile.problem(d).is_empty() or not r.spatial_enabled:return null
    var s:Dictionary=d.shape
    var q=FK.new()
    q.spatial_enabled=true
    q.yaw_units=r.yaw_units
    q.foot_basis_override=r.foot_basis_override.duplicate()
    q.joint_basis=r.joint_basis.duplicate()
    q.joint_xyz=r.joint_xyz.duplicate()
    q.points=r.points.duplicate()
    if Profile.unit_shape(s):return q
    # Retain every solved orientation (including IK and shoulder twist).
    # Recover translation in the actual parent frame, scale there, and
    # reconstruct against the already retargeted parent. Never resample pose.
    for id in r.ids_in_order():
        var par:String=r.parent_id(id)
        var scale:Vector3=scale_for(id,s)
        q._rest[id]=r.rest_offset_xyz(id)*scale
        if par.is_empty():continue
        var basis:Basis=r.joint_basis[par]
        var local:Vector3=basis.inverse()*(r.point3(id)-r.point3(par))
        q.joint_xyz[id]=q.point3(par)+basis*(local*scale)
    var dy:float=floor_proxy(r,pose,1.)-floor_proxy(q,pose,float(s.foot))
    for id in q.ids_in_order():
        var p:Vector3=q.point3(id)+Vector3(0.,dy,0.)
        q.joint_xyz[id]=p
        q.points[id]=Vector2(p.x,p.y)
    return q

# Same per-role widths as 070, applied to the 069 shape rows BEFORE the
# shared spatial loft; never scale already projected triangle vertices.
static func apply_shape(parts:Array,s:Dictionary)->void:
    for i in parts.size():
        var p:Dictionary=parts[i]
        if i==18:
            p.radii[0]*=float(s.head)*float(s.head_width)
            p.radii[1]*=float(s.head)*float(s.head_height)
            p.radii[2]*=float(s.head)*float(s.head_depth)
            continue
        var role:int=(i-2)%6 if i>=2 and i<14 else -1
        var width:float=1.
        var volume:float=1.
        var torso_width:float=1.
        var pec_depth:float=1.
        if role==0:
            width=lerpf(float(s.shoulder),float(s.limb),.40)
            volume=float(s.shoulder_volume)
        elif role==1:
            width=float(s.limb)
            volume=float(s.upper_arm_volume)
        elif role==2:
            width=float(s.limb)
            volume=float(s.forearm_volume)
        elif role==3:width=lerpf(float(s.pelvis_width),float(s.limb),.40)
        elif role==4:
            width=float(s.limb)
            volume=float(s.thigh_volume)
        elif role==5:
            width=float(s.limb)
            volume=float(s.shin_volume)
        elif i in [14,16]:width=float(s.hand)
        elif i in [15,17]:width=float(s.foot)
        for row in p.sections:
            var w:float=width
            var t:float=row[0]
            if i==0:
                w=lerpf(float(s.pelvis_width),float(s.waist),smoothstep(0.,.42,t))
                w=lerpf(w,float(s.chest),smoothstep(.42,.84,t))
                torso_width=lerpf(1.,float(s.chest_volume),smoothstep(.45,.84,t))
                pec_depth=lerpf(1.,float(s.pec_volume),smoothstep(.62,.94,t))
            elif i==1:
                w=lerpf(float(s.chest),float(s.head),smoothstep(-.1,.88,t)*.48)
                volume=float(s.neck_width)
            row[1]*=w*volume*torso_width
            row[2]*=w*volume*torso_width
            row[3]*=volume*float(s.depth)*pec_depth
            row[4]*=float(s.depth)

func make(r,pose:Dictionary,d:Dictionary)->Array:
    if not Profile.problem(d).is_empty() or not r.spatial_enabled:return []
    var look:Dictionary=Profile.look(d)
    var unit:bool=Profile.unit_shape(d.shape)
    if unit and not look.hair and not look.collar and not look.joints:return spatial.make(r,pose)
    var q=preview_rig(r,d,pose)
    var parts:Array=spatial.shape_rows(pose)
    if not unit:apply_shape(parts,d.shape)
    var out:Array=spatial.make_from_rows(q,pose,parts,float(d.shape.hand),float(d.shape.foot))
    appearance.append_layers(out,q,parts,look)
    return out

static func orbit(r,angle:float):
    var display=FK.new()
    display.spatial_enabled=true
    var u:int=roundi(angle*FK.TURN/360.)
    var basis:Basis=FK.yaw_basis(u)
    display.yaw_units=r.yaw_units+u
    var center:Vector3=r.point3("hips")
    for id in r.ids_in_order():
        var p:Vector3=center+basis*(r.point3(id)-center)
        display._rest[id]=r.rest_offset_xyz(id)
        display.joint_xyz[id]=p
        display.points[id]=Vector2(p.x,p.y)
        display.joint_basis[id]=basis*r.joint_basis[id]
    for side in ["far","near"]:
        if r.foot_basis_override.has(side):display.foot_basis_override[side]=basis*r.foot_basis_override[side]
    return display
