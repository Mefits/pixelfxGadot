extends RefCounted
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Body=preload("res://lab/character_lab/body.gd")
const P=preload("res://lab/character_lab/profile.gd")
const S=preload("sockets.gd")
var body=Body.new()
var lifted=FK.new()
## Reuses Character Lab's shape/appearance and existing preview adapter.
## One sized snapshot is shared by the body mesh and all cosmetic sockets.
func prepare(r,pose:Dictionary,profile:Dictionary)->Dictionary:
    if not P.problem(profile).is_empty() or not r.spatial_enabled:return {}
    var q=body.preview_rig(r,profile,pose)
    if q==null:return {}
    var rows:Array=body.spatial.shape_rows(pose)
    if not P.unit_shape(profile.shape):body.apply_shape(rows,profile.shape)
    var parts:Array=body.spatial.make_from_rows(q,pose,rows,float(profile.shape.hand),float(profile.shape.foot))
    body.appearance.append_layers(parts,q,rows,P.look(profile))
    return {"parts":parts,"sockets":S.capture(q,profile.shape),"rig":q}

## Aura's authoritative rig is planar. Lift depth/basis for rendering only,
## preserving every world X/Y from its actual solved points. No FK changes,
## no contact retarget. Unit anatomy is required for combat preview.
func combat(w,slot:int,profile:Dictionary)->Dictionary:
    if not P.unit_shape(profile.shape):return {}
    var p=w.players[slot]
    var art:Dictionary=p.final_pose
    var yaw:int=0 if w.facing(slot)>0. else FK.TURN/2
    lifted.lift_legacy(art,0)
    var turn:Basis=FK.yaw_basis(yaw)
    lifted.yaw_units=yaw
    for id in lifted.ids_in_order():
        var at:Vector2=w.point(slot,id)
        var q:Vector3=turn*lifted.point3(id)
        lifted.joint_xyz[id]=Vector3(at.x,at.y,q.z)
        lifted.points[id]=at
        lifted.joint_basis[id]=turn*lifted.joint_basis[id]
    var result:Dictionary=prepare(lifted,art,profile)
    if result.is_empty():return result
    # The hand_far contact marker is the actual authoritative wrist. Keep
    # the cast geometry unmodified; never stretch toward the target.
    var marker:Vector2=w.tip(slot,"hand_far")
    var wrist:Dictionary=result.sockets.hand_far
    wrist.position=Vector3(marker.x,marker.y,Vector3(wrist.position).z)
    return result

static func ability_frame(w,slot:int,sockets:Dictionary)->Dictionary:
    var cast:Dictionary=w.casts[slot]
    var geometry:Dictionary=cast.get("geometry",{}).duplicate(true)
    var cues:Array=[]
    for e in w.events:
        if e.attacker==slot and e.attack=="avatar_fist":cues.append(e.duplicate(true))
    return {"slot":slot,"tick":w.tick,"cast_id":cast.get("id",-1),"socket":"hand_far","socket_pose":sockets.get("hand_far",{}).duplicate(true),"geometry":geometry,"events":cues,"freeze":w.freeze}
