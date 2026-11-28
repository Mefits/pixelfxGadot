extends SceneTree
const Walk=preload("res://lab/walk_control.gd")
const RunBase=preload("res://lab/distance_gait_087.gd")
const W=preload("res://lab/unified_motion/workshop_world.gd")
const View=preload("res://lab/unified_010/view.gd")
const CommandMap=preload("res://lab/combat_study_006/control.gd")
var failures:Array[String]=[]

class SpeedProbe extends "res://lab/walk_control.gd":
    var probe_speed:float=111.
    var probe_accel:float=300.
    var probe_brake:float=420.
    func _init(speed:float,accel:float,brake:float=420.):
        super()
        probe_speed=speed
        probe_accel=accel
        probe_brake=brake
    func sprint_step(requested:int,sprint:bool,right:float)->void:
        ticks+=1
        transition_age+=1
        var same:bool=requested==direction
        var target:float=(probe_speed if sprint else walk_speed(direction)) if same else 0.
        var old:float=absf(ground_speed)
        var rate:float=probe_accel if target>old else probe_brake
        var speed:float=move_toward(old,target,rate/60.)
        var next:float=clampf(x+direction*speed/60.,-travel_limit,right)
        var distance:float=absf(next-x)
        var blocked:bool=distance+0.00001<speed/60.
        x=next
        ground_speed=direction*distance*60.
        if distance>.00001:
            run_gait.move_distance(clampf(absf(ground_speed)/60.,1.,1.85),distance)
            var value:Dictionary=run_intent(direction)
            activity=minf(1.,float(transition_age)/RUN_BLEND_TICKS)
            if transition_age<RUN_BLEND_TICKS:
                var u:float=smoothstep(0.,float(RUN_BLEND_TICKS),float(transition_age))
                value.pose=Clips.blend_pose(transition_from,value.pose,u)
                for i in 2:
                    var old_toe:Vector2=transition_toes[i]+Vector2.RIGHT*(transition_x-x)
                    value.paths[i].toe=Grid.point(old_toe.lerp(value.paths[i].toe,u))
                    value.paths[i].pitch=Grid.scalar(lerpf(transition_pitch[i],value.paths[i].pitch,u))
                    value.paths[i].stance=false
            set_intent(value)
        if blocked or speed<=.00001:
            suspend_motion()
            capture_transition()
            direction=0
            return
        if same and not sprint and speed<=target+.00001:
            sprint_active=false
            run_gait=null
            capture_transition()
            phase=choose_phase(programs[action_name()])

func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)

func average(values:Array)->float:
    if values.is_empty():return 0.
    var total:float=0.
    for v in values:total+=float(v)
    return total/float(values.size())

func camera_screen_x(view,world,slot:int)->float:
    return (world.root_x(slot)+view.offset().x)*float(view.density)

func run_variant(speed:float,accel:float,brake:float=420.)->Dictionary:
    var w=SpeedProbe.new(speed,accel,brake)
    # Keep this comparative profile probe away from the production arena
    # boundary; a wall stop is not a braking measurement.
    w.travel_limit=1000.
    var flips:Array=[]
    var intervals:Array=[]
    var prior_side:int=-1
    var top_tick:int=-1
    var max_speed:float=0.
    var support_drift:float=0.
    var planted:Array=[null,null]
    var max_pose_step:float=0.
    var stride:float=0.
    for t in 120:
        var before:Dictionary=w.pose.angles.duplicate(true)
        w.step(1,true)
        max_speed=maxf(max_speed,absf(w.ground_speed))
        if top_tick<0 and absf(w.ground_speed)>=speed*.99:top_tick=t
        if w.run_gait!=null:
            if prior_side>=0 and int(w.run_gait.side)!=prior_side:
                flips.append(t)
                if flips.size()>1:intervals.append(int(flips[-1])-int(flips[-2]))
            prior_side=int(w.run_gait.side)
            if w.run_gait.queue.size()>1:stride=RunBase.step_for(w.run_gait.velocity)
        for side in 2:
            var path:Dictionary=w.paths[side]
            if bool(path.get("stance",false)):
                var world_toe:float=w.x+float(Vector2(path.toe).x)
                if planted[side]!=null:support_drift=maxf(support_drift,absf(world_toe-float(planted[side])))
                planted[side]=world_toe
            else:planted[side]=null
        for channel in before:
            var delta:float=absf(wrapf(float(w.pose.angles[channel])-float(before[channel]),-180.,180.))
            max_pose_step=maxf(max_pose_step,delta)
    var brake_ticks:int=0
    var brake_pose_step:float=0.
    while w.sprint_active and brake_ticks<60:
        var before:Dictionary=w.pose.angles.duplicate(true)
        w.step(1,false)
        for channel in before:
            brake_pose_step=maxf(brake_pose_step,absf(wrapf(float(w.pose.angles[channel])-float(before[channel]),-180.,180.)))
        brake_ticks+=1
    return {"speed":speed,"accel":accel,"brake":brake,"max_speed":max_speed,"ticks_to_99pct":top_tick,"stride_units":stride,"cadence_ticks":average(intervals),"max_pose_delta_deg":max_pose_step,"stance_toe_drift_units":support_drift,"brake_to_walk_ticks":brake_ticks,"brake_pose_delta_deg":brake_pose_step}

func run()->void:
    var profiles:Array=[]
    for pair in [[111.,300.,420.],[122.,330.,420.],[128.,360.,420.],[128.,360.,480.],[133.,390.,480.]]:
        profiles.append(run_variant(float(pair[0]),float(pair[1]),float(pair[2])))
    var baseline:Dictionary=profiles[0]
    var chosen:Dictionary=profiles[3]
    check(is_equal_approx(Walk.RUN_SPEED,128.) and is_equal_approx(Walk.RUN_ACCEL,360.) and is_equal_approx(Walk.RUN_BRAKE,480.),"production uses measured +15% profile with matched braking")
    check(is_equal_approx(float(chosen.stride_units),float(baseline.stride_units)),"stride length unchanged by speed tuning")
    check(float(chosen.cadence_ticks)<float(baseline.cadence_ticks),"higher speed comes from cadence, not longer planted stride")
    check(float(chosen.ticks_to_99pct)<=float(baseline.ticks_to_99pct)+1.,"acceleration reaches top speed in old time")
    check(absf(float(chosen.brake_to_walk_ticks)-float(baseline.brake_to_walk_ticks))<=1.,"braking time remains close to baseline")
    check(float(chosen.stance_toe_drift_units)<=float(baseline.stance_toe_drift_units)+.25,"15% run keeps foot support")
    check(float(chosen.max_pose_delta_deg)<=float(baseline.max_pose_delta_deg)*1.35,"15% run avoids excessive per-frame pose jump")
    check(float(chosen.brake_pose_delta_deg)<=float(baseline.brake_pose_delta_deg)*1.35,"matched braking avoids a hard stop pose snap")
    check(Walk.START_TICKS==10 and Walk.STOP_TICKS==16,"original T walk entry/stop transitions remain unchanged")

    # Exercise the actual production WalkControl implementation as well as
    # the parameterized comparison probe above.
    var production=Walk.new()
    production.travel_limit=1000.
    var production_top:int=-1
    var production_peak:float=0.
    for t in 120:
        production.step(1,true)
        production_peak=maxf(production_peak,absf(production.ground_speed))
        if production_top<0 and absf(production.ground_speed)>=Walk.RUN_SPEED*.99:production_top=t
    check(absf(production_peak-Walk.RUN_SPEED)<.001 and production.sprint_active,"production sprint reaches the authored 128 speed without a wall stop")
    check(production_top>=0 and production_top<=22,"production sprint acceleration reaches top speed on schedule")
    var production_brake:int=0
    var brake_snap:float=0.
    var prior_x:float=production.x
    while production.sprint_active and production_brake<60:
        production.step(1,false)
        brake_snap=maxf(brake_snap,absf(production.x-prior_x))
        prior_x=production.x
        production_brake+=1
    check(not production.sprint_active and production_brake>=8 and production_brake<=14,"production release brakes into authored walk")
    check(brake_snap<=Walk.RUN_SPEED/60.+.0001,"production braking has no root teleport")

    var reverse=Walk.new()
    reverse.travel_limit=1000.
    for _t in 80:reverse.step(1,true)
    var reverse_x:float=reverse.x
    var reverse_step:float=0.
    var prior_reverse_x:float=reverse.x
    for _t in 80:
        reverse.step(-1,true)
        reverse_step=maxf(reverse_step,absf(reverse.x-prior_reverse_x))
        prior_reverse_x=reverse.x
    check(reverse.x<reverse_x and reverse.ground_speed<0.,"production sprint reversal crosses zero and runs backward")
    check(reverse_step<=Walk.RUN_SPEED/60.+.0001,"production reversal has no root teleport")

    var action_world=W.new(80.)
    for _t in 45:action_world.step({"forward":true,"sprint":true},{})
    var action_root:float=action_world.root_x(0)
    action_world.step({"edge":CommandMap.LIGHT},{})
    check(action_world.actors[0].action=="jab" and not action_world.walkers[0].sprint_active and absf(action_world.walkers[0].ground_speed)<.001,"real Combat action takes ownership from sprint")
    check(absf(action_world.root_x(0)-action_root)<.001,"sprint-to-attack entry preserves root without a snap")

    var ground_light:Dictionary=CommandMap.decode({"edge":CommandMap.LIGHT,"modifier":false},false,false)
    var air_light:Dictionary=CommandMap.decode({"edge":CommandMap.LIGHT,"modifier":false},true,false)
    var modified_light:Dictionary=CommandMap.decode({"edge":CommandMap.LIGHT,"modifier":true},false,false)
    check(ground_light.action=="jab" and air_light.action=="air_cross" and modified_light.action=="launch","same Light edge maps to ground/air and separate modifier")
    var sprint_world=W.new(80.)
    sprint_world.step({"forward":true,"sprint":true,"edge":CommandMap.LIGHT},{})
    check(sprint_world.actors[0].action=="jab" and sprint_world.sprints[0],"sprint key no longer hijacks the Light attack")
    var modified_world=W.new(80.)
    modified_world.step({"forward":true,"sprint":true,"modifier":true,"edge":CommandMap.LIGHT},{})
    check(modified_world.actors[0].action=="launch" and modified_world.sprints[0],"dedicated modifier preserves alternate attacks while sprinting")

    var arena=W.new(52.)
    var min_gap:float=INF
    for _t in 620:
        arena.step({"back":true},{"back":true})
        min_gap=minf(min_gap,arena.root_x(1)-arena.root_x(0))
    var far_gap:float=arena.root_x(1)-arena.root_x(0)
    check(arena.walkers[0].travel_limit==245. and arena.walkers[1].travel_limit==245.,"workshop movement bounds 245 per fighter")
    check(arena.walkers[0].x<=-244. and arena.walkers[1].x<=-244.,"both fighters can reach expanded arena edges")
    check(min_gap>=W.PUSH_GAP-.0001,"expanded arena retains pushbox")
    var view=View.new()
    view.extended=true
    view.camera(arena)
    check(far_gap>350. and view.camera_zoomed and view.density==1,"camera zooms out before fighters leave the arena view")
    check(camera_screen_x(view,arena,0)>=16. and camera_screen_x(view,arena,1)<=float(View.WIDTH)-16.,"wide camera keeps both fighters inside the native raster")
    for _t in 620:arena.step({"forward":true},{"forward":true})
    view.camera(arena)
    check(not view.camera_zoomed and view.density==2,"camera returns inside the closer hysteresis bound")
    check(camera_screen_x(view,arena,0)>=16. and camera_screen_x(view,arena,1)<=float(View.WIDTH)-16.,"close camera recenters both fighters inside the native raster")

    var hysteresis=View.new()
    hysteresis.extended=true
    var camera_world=W.new(400.)
    hysteresis.camera(camera_world)
    check(hysteresis.camera_zoomed,"camera zooms out above the wide threshold")
    camera_world.actors[0].x=-165.
    camera_world.actors[1].x=165.
    hysteresis.camera(camera_world)
    check(hysteresis.camera_zoomed,"camera keeps wide mode inside hysteresis band")
    camera_world.actors[0].x=-150.
    camera_world.actors[1].x=150.
    hysteresis.camera(camera_world)
    check(not hysteresis.camera_zoomed,"camera returns to close mode below narrow threshold")
    camera_world.actors[0].x=-165.
    camera_world.actors[1].x=165.
    hysteresis.camera(camera_world)
    check(not hysteresis.camera_zoomed,"camera does not flicker back inside hysteresis band")

    var smooth_view=View.new()
    var smooth_world=W.new(52.)
    smooth_view.camera(smooth_world)
    smooth_world.actors[0].x=80.
    smooth_world.actors[1].x=120.
    smooth_view.camera(smooth_world)
    var smooth_first_step:float=smooth_view.camera_mid
    check(smooth_first_step>0. and smooth_first_step<100.,"camera follows a moving midpoint without snapping")
    for _t in 60:smooth_view.camera(smooth_world)
    check(absf(smooth_view.camera_mid-100.)<.1,"smoothed camera converges to the fighter midpoint")

    var result:Dictionary={"speed_profiles":profiles,"selected":chosen,"production":{"top_tick":production_top,"peak_speed":production_peak,"brake_ticks":production_brake,"brake_root_step":brake_snap,"reverse_speed":reverse.ground_speed,"reverse_root_step":reverse_step,"action_root":action_root},"arena":{"max_separation":far_gap,"min_gap":min_gap,"camera_density_far":1,"camera_density_near":view.density,"hysteresis":hysteresis.camera_zoomed,"smooth_first_step":smooth_first_step,"smooth_final":smooth_view.camera_mid},"failures":failures}
    print("UNIFIED_MOVEMENT_FEEL ",JSON.stringify(result))
    quit(0 if failures.is_empty() else 1)
