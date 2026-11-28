extends RefCounted
## Presentation boundary: copy solved positions and bases, never mutate the rig.
const DERIVED=["neck_base","back_near","back_far","shoulder_surface_near","shoulder_surface_far"]
const JOINTS=["hips","chest","head","shoulder_near","shoulder_far","elbow_near","elbow_far","hand_near","hand_far","thigh_near","thigh_far","knee_near","knee_far","foot_near","foot_far"]
static func capture(r, shape:Dictionary={}) -> Dictionary:
    var out:Dictionary={}
    if r==null or not r.spatial_enabled:return out
    for id in r.ids_in_order():
        if not r.joint_xyz.has(id) or not r.joint_basis.has(id):return {}
        out[id]={"position":r.point3(id),"basis":r.joint_basis[id]}
    var chest:Vector3=r.point3("chest")
    var frame:Basis=r.joint_basis.chest
    var up:Vector3=(r.point3("head")-chest).normalized()
    var width:float=float(shape.get("depth",1.))
    out.neck_base={"position":chest.lerp(r.point3("head"),.22),"basis":frame}
    for side in ["near","far"]:
        var shoulder:Vector3=r.point3("shoulder_"+side)
        # -X is rear in the canonical chest frame, Z is lateral. Stable IDs
        # follow the same limb through yaw; never sort by current camera depth.
        out["back_"+side]={"position":chest.lerp(shoulder,.68)-frame.x*(3.8*width)-up*1.0,"basis":frame}
        # Surface emitter belongs to the shoulder girdle, not the rotating
        # upper arm. It follows the solved joint position and chest basis.
        out["shoulder_surface_"+side]={"position":shoulder+up*1.5,"basis":frame}
    return out

static func transform(s:Dictionary,t:Dictionary)->Dictionary:
    if s.is_empty():return {}
    var off:=Vector3(float(t.offset[0]),float(t.offset[1]),float(t.offset[2]))
    var rot:=Vector3(deg_to_rad(float(t.rotation_deg[0])),deg_to_rad(float(t.rotation_deg[1])),deg_to_rad(float(t.rotation_deg[2])))
    var b:Basis=s.basis
    return {"position":Vector3(s.position)+b*off,"basis":b*Basis.from_euler(rot),"scale":float(t.scale)}

static func project(p:Vector3,origin:Vector2)->Vector2:
    # Orthographic +Z camera; origin is supplied by the host, in art px.
    return Vector2(p.x,p.y)+origin
