extends RefCounted
## Trusted local snapshots of the original v21 controllers. Immutable rig,
## support and prepared programs are supplied by the receiving WalkControl.
const RunGait=preload("res://lab/hybrid091/gait.gd")
const Asset=preload("res://lab/authoring/asset.gd")
const Entry=preload("res://lab/motion_entry.gd")
const WALK_FIELDS=["ground_speed","sprint_active","reverse_accelerating","travel_limit","x","phase","activity","direction","pose","previous_pose","paths","ticks","transition_age","idle_ticks","idle_active","support_load","transition_from","transition_toes","transition_pitch","transition_x","first_foot","guard_lead"]
const JUMP_FIELDS=["push_leg","plant_tick","plant_x","height_scale","flight_ticks","power_scale","tuck_scale","second_height_scale","second_speed_scale","second_power_scale","second_used","second_ticks","second_time","second_origin","second_peak","second_vy","gravity","second_direction","second_entry","second_toes","air_speed_limit","state","age","altitude","body_height","height","vx","launch_direction","inherited_speed","launch_vx","prep_origin","entry","entry_toes","guard","launch_pose","launch_toes"]
const ENTRY_FIELDS=["pose","angles","root_step","toes","toe_steps","contacts","anchors","velocity"]

static func fields(source,names:Array)->Dictionary:
    var result:Dictionary={}
    for name in names:result[name]=source.get(name)
    return result.duplicate(true)

static func assign(target,values:Dictionary,names:Array)->void:
    var copy:Dictionary=values.duplicate(true)
    for name in names:target.set(name,copy[name])

static func asset_signature(w)->String:
    # WalkControl's prepared programs and profile are immutable for a match.
    # Compute once; never hash large static resources on each rollback tick.
    if w.snapshot_asset_signature.is_empty():
        var ctx:=HashingContext.new()
        ctx.start(HashingContext.HASH_SHA256)
        ctx.update(var_to_bytes([w.profile,w.programs]))
        w.snapshot_asset_signature=ctx.finish().hex_encode()
    return w.snapshot_asset_signature

static func save(w,j,compact:bool=false)->Dictionary:
    var gait:Dictionary={}
    if w.run_gait!=null:
        gait={"state":w.run_gait.snapshot(),"template":w.run_gait.template.duplicate(true),"arm_sweep":w.run_gait.arm_sweep,"flight_width":w.run_gait.flight_width}
    var data:Dictionary={"version":3 if compact else 1,"walk":fields(w,WALK_FIELDS),"jump":fields(j,JUMP_FIELDS),"gait":gait,"entry":fields(j.moving_entry,ENTRY_FIELDS) if j.moving_entry!=null else {}}
    if compact:data.assets=asset_signature(w)
    else:
        data.profile=w.profile.duplicate(true)
        data.programs=w.programs.duplicate(true)
    return data

static func restore(w,j,s:Dictionary)->bool:
    if s.get("version")==1:
        if s.get("profile")!=w.profile or s.get("programs")!=w.programs:return false
    elif s.get("version") in [2,3]:
        if s.get("assets")!=asset_signature(w):return false
    else:return false
    var walk_state:Dictionary=s.walk.duplicate(true)
    # Version 2 predates the responsive reverse-acceleration state.
    if not walk_state.has("reverse_accelerating"):walk_state.reverse_accelerating=false
    assign(w,walk_state,WALK_FIELDS)
    assign(j,s.jump,JUMP_FIELDS)
    w.run_gait=null
    if not s.gait.is_empty():
        w.run_gait=RunGait.new(w.rig,{"keys":[{"pose":s.gait.template.duplicate(true)}]},s.gait.state.velocity)
        w.run_gait.restore(s.gait.state)
        w.run_gait.arm_sweep=s.gait.arm_sweep
        w.run_gait.flight_width=s.gait.flight_width
    j.moving_entry=null
    if not s.entry.is_empty():
        # Constructor samples a valid Walk pose/paths; overwrite ALL captured
        # tangents and anchors, then restore the actual rig evaluation below.
        j.moving_entry=Entry.new(w)
        assign(j.moving_entry,s.entry,ENTRY_FIELDS)
    w.rig.evaluate(w.pose)
    return true
