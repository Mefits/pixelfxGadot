extends RefCounted
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Entry=preload("res://lab/spatial_lab/spatial_motion_entry.gd")
const Body=preload("res://lab/character_lab/body.gd")
const P=preload("res://lab/character_lab/profile.gd")
const S=preload("sockets.gd")
static var _property_names_by_script:Dictionary={}
var body=Body.new()
var lifted:Array=[FK.new(),FK.new()]
var combat_keys:Array=[PackedByteArray(),PackedByteArray()]
var combat_frames:Array=[{},{}]
var shape_rows_us:int=0
var make_parts_us:int=0
var appearance_us:int=0
var preview_rig_us:int=0
var bridge_us_by_slot:Array=[0,0]
var shape_rows_us_by_slot:Array=[0,0]
var make_parts_us_by_slot:Array=[0,0]
var appearance_us_by_slot:Array=[0,0]
var preview_rig_us_by_slot:Array=[0,0]
var cache_hits:Array=[0,0]
var cache_misses:Array=[0,0]
func reset()->void:
    combat_keys=[PackedByteArray(),PackedByteArray()]
    combat_frames=[{},{}]
    reset_metrics()

func reset_metrics()->void:
    shape_rows_us=0
    make_parts_us=0
    appearance_us=0
    preview_rig_us=0
    for slot in 2:
        bridge_us_by_slot[slot]=0
        shape_rows_us_by_slot[slot]=0
        make_parts_us_by_slot[slot]=0
        appearance_us_by_slot[slot]=0
        preview_rig_us_by_slot[slot]=0
        cache_hits[slot]=0
        cache_misses[slot]=0
## Reuses Character Lab's shape/appearance and existing preview adapter.
## One sized snapshot is shared by the body mesh and all cosmetic sockets.
func prepare(r,pose:Dictionary,profile:Dictionary,slot:int=-1)->Dictionary:
    if not P.problem(profile).is_empty() or not r.spatial_enabled:return {}
    var stamp:int=Time.get_ticks_usec()
    var q=r if P.unit_shape(profile.shape) else body.preview_rig(r,profile,pose)
    var elapsed:int=Time.get_ticks_usec()-stamp
    preview_rig_us+=elapsed
    if slot>=0 and slot<2:preview_rig_us_by_slot[slot]+=elapsed
    if q==null:return {}
    stamp=Time.get_ticks_usec()
    var rows:Array=body.spatial.shape_rows(pose)
    if not P.unit_shape(profile.shape):body.apply_shape(rows,profile.shape)
    elapsed=Time.get_ticks_usec()-stamp
    shape_rows_us+=elapsed
    if slot>=0 and slot<2:shape_rows_us_by_slot[slot]+=elapsed
    stamp=Time.get_ticks_usec()
    var parts:Array=body.spatial.make_from_rows(q,pose,rows,float(profile.shape.hand),float(profile.shape.foot))
    elapsed=Time.get_ticks_usec()-stamp
    make_parts_us+=elapsed
    if slot>=0 and slot<2:make_parts_us_by_slot[slot]+=elapsed
    stamp=Time.get_ticks_usec()
    body.appearance.append_layers(parts,q,rows,P.look(profile))
    elapsed=Time.get_ticks_usec()-stamp
    appearance_us+=elapsed
    if slot>=0 and slot<2:appearance_us_by_slot[slot]+=elapsed
    return {"parts":parts,"sockets":S.capture(q,profile.shape),"rig":q}

## Read-only world-space presentation. Planar and down poses use the world's
## solved XY (already includes root/facing/actor.y). Spatial actions supply
## exact XYZ/bases/foot frames; rotate the local sample into world facing.
## No FK changes or contact retarget. Combat still requires unit anatomy.
func combat(w,slot:int,profile:Dictionary,pose_override:Dictionary={})->Dictionary:
    if slot<0 or slot>=2 or not P.problem(profile).is_empty() or not P.unit_shape(profile.shape):return {}
    var bridge_stamp:int=Time.get_ticks_usec()
    var p=w.players[slot]
    var art:Dictionary=p.final_pose
    var spatial:bool=w.has_method("spatial_active") and w.spatial_active(slot)
    var down:bool=w.has_method("uses_down_geometry") and w.uses_down_geometry(slot)
    var reaction_override:bool=not pose_override.is_empty() and not spatial and not down
    if reaction_override:art=pose_override
    var sample:Dictionary={}
    if spatial:
        sample=w.spatial_sample(slot)
        if sample.is_empty():
            bridge_us_by_slot[slot]+=Time.get_ticks_usec()-bridge_stamp
            return {}
        art=sample.pose
    elif down:
        art=w.presentation_pose(slot)
    var solved=lifted[slot]
    if spatial:Entry.write_exact(solved,sample)
    else:solved.lift_legacy(art,0)
    var ids:Array[String]=solved.ids_in_order()
    var facing:float=w.facing(slot)
    var world_points:=PackedVector2Array()
    world_points.resize(ids.size())
    for i in ids.size():
        var id:String=ids[i]
        var at:Vector2=w.point(slot,id)
        if reaction_override:
            var base_local:Vector2=p.rig.point(id)
            var reaction_local:Vector2=solved.point(id)
            var delta:Vector2=reaction_local-base_local
            at+=Vector2(delta.x*facing,delta.y)
        world_points[i]=at
    var cast_anchor:String="hand_far"
    if has_property(w,"casts"):
        var cast_list:Array=w.get("casts")
        if slot<cast_list.size() and not cast_list[slot].is_empty():
            cast_anchor=str(cast_list[slot].get("anchor","hand_far"))
    var marker:Vector2=w.tip(slot,cast_anchor)
    # Exact presentation cache, bounded to two actors. Never keyed by tick
    # alone: corrected rollback poses must invalidate it.
    var key:PackedByteArray=var_to_bytes([art,world_points,spatial,down,sample,facing,marker,cast_anchor,profile])
    if key==combat_keys[slot] and not combat_frames[slot].is_empty():
        cache_hits[slot]+=1
        bridge_us_by_slot[slot]+=Time.get_ticks_usec()-bridge_stamp
        return combat_frames[slot]
    cache_misses[slot]+=1
    var yaw:int=0 if facing>0. else FK.TURN/2
    var turn:Basis=FK.yaw_basis(yaw)
    solved.yaw_units+=yaw
    for i in ids.size():
        var id:String=ids[i]
        var at:Vector2=world_points[i]
        var q:Vector3=turn*solved.point3(id)
        solved.joint_xyz[id]=Vector3(at.x,at.y,q.z)
        solved.points[id]=at
        solved.joint_basis[id]=turn*solved.joint_basis[id]
    for side in solved.foot_basis_override:
        solved.foot_basis_override[side]=turn*solved.foot_basis_override[side]
    var result:Dictionary=prepare(solved,art,profile,slot)
    if result.is_empty():
        bridge_us_by_slot[slot]+=Time.get_ticks_usec()-bridge_stamp
        return result
    # The hand_far contact marker is the actual authoritative wrist. Keep
    # the cast geometry unmodified; never stretch toward the target.
    var wrist:Dictionary=result.sockets.get(cast_anchor,{})
    if wrist.is_empty():
        bridge_us_by_slot[slot]+=Time.get_ticks_usec()-bridge_stamp
        return {}
    wrist.position=Vector3(marker.x,marker.y,Vector3(wrist.position).z)
    # Consumers receive detached primitive/socket snapshots only.
    result.erase("rig")
    combat_keys[slot]=key
    combat_frames[slot]=result
    bridge_us_by_slot[slot]+=Time.get_ticks_usec()-bridge_stamp
    return result

static func ability_frame(w,slot:int,sockets:Dictionary)->Dictionary:
    # The cast object is the authoritative hand extension and lock state.
    # Never infer a second cast from ordinary Combat strike markers.
    if not has_property(w,"casts"):
        return {"slot":slot,"tick":w.tick,"cast_id":-1,"socket":"hand_far","socket_pose":sockets.get("hand_far",{}).duplicate(true),"geometry":{},"events":recent_impact_events(w,slot),"freeze":int(w.freeze),"facing":float(w.facing(slot))}
    var casts:Array=w.get("casts")
    if slot>=casts.size():
        return {"slot":slot,"tick":w.tick,"cast_id":-1,"socket":"hand_far","socket_pose":sockets.get("hand_far",{}).duplicate(true),"geometry":{},"events":recent_impact_events(w,slot),"freeze":int(w.freeze),"facing":float(w.facing(slot))}
    var cast:Dictionary=casts[slot]
    var geometry:Dictionary=cast.get("geometry",{}).duplicate(true)
    var cues:Array=recent_impact_events(w,slot)
    var socket:String=str(cast.get("anchor","hand_far"))
    return {"slot":slot,"tick":w.tick,"cast_id":cast.get("id",-1),"socket":socket,"socket_pose":sockets.get(socket,{}).duplicate(true),"geometry":geometry,"events":cues,"freeze":w.freeze,"facing":float(cast.get("facing",w.facing(slot)))}

## Combat stores resolved contacts and the fist cast log in append order. Read
## only the last seven fixed ticks; presentation never mutates or replays them.
## World increments tick after resolving contacts, hence the -1 age offset.
static func recent_impact_events(w,slot:int)->Array:
    var result:Array=[]
    var seen_identity:Dictionary={}
    var candidates:Array=[]
    var source_priority:int=0
    for name in ["contacts","fist_events","events"]:
        if not has_property(w,name):
            source_priority+=1
            continue
        var value:Variant=w.get(name)
        if not value is Array:
            source_priority+=1
            continue
        var source:Array=value
        for i in range(source.size()-1,-1,-1):
            var item:Variant=source[i]
            if not item is Dictionary:continue
            var event:Dictionary=item
            var age:int=int(w.tick)-int(event.get("tick",w.tick))-1
            if age>=7:break
            if age<0:continue
            candidates.append({"event":event,"priority":source_priority,"index":i})
        source_priority+=1
    candidates.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
        var ea:Dictionary=a.event
        var eb:Dictionary=b.event
        var ta:int=int(ea.get("tick",0))
        var tb:int=int(eb.get("tick",0))
        if ta!=tb:return ta<tb
        if int(a.priority)!=int(b.priority):return int(a.priority)<int(b.priority)
        return int(a.index)<int(b.index)
    )
    for candidate in candidates:
        var event:Dictionary=candidate.event
        if int(event.get("attacker",-1))!=slot or str(event.get("attack",""))!="avatar_fist":continue
        var point:Vector2=Vector2(event.get("point",Vector2.ZERO))
        var identity:String=str([event.get("id",""),event.get("tick",0),event.get("attacker",-1),event.get("target",-1),event.get("attack","")])
        if str(event.get("id","")).is_empty():identity+=str([event.get("result",""),point.x,point.y])
        if seen_identity.has(identity):continue
        # Mark the resolved event before filtering its result. If a corrected
        # miss/evade exists in contacts, a stale fist-log hit must not survive.
        seen_identity[identity]=true
        if str(event.get("result","")) not in ["hit","block","parry"] or not point.is_finite():continue
        result.append(event.duplicate(true))
    return result

static func has_property(object:Object,property_name:String)->bool:
    if object==null:return false
    var script:Script=object.get_script()
    var cache_key:String=object.get_class()
    if script!=null:cache_key=str(script.get_instance_id())
    if not _property_names_by_script.has(cache_key):
        var names:Dictionary={}
        for property in object.get_property_list():
            names[str(property.get("name",""))]=true
        _property_names_by_script[cache_key]=names
    return bool(_property_names_by_script[cache_key].get(property_name,false))
