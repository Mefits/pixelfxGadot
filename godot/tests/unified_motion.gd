extends SceneTree
const W=preload("res://lab/unified_motion/world.gd")
const Old=preload("res://lab/combat_study_009/world.gd")
var failures:Array=[]
var metrics:Dictionary={}
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)

func run()->void:
    var w=W.new(40.)
    var old=Old.new(40.)
    for t in 180:
        var a:Dictionary={"forward":t<10}
        var b:Dictionary={"back":t<10}
        if t==20:a.action="energy_bolt"
        if t==60:b.action="impact_dash"
        if t==100:a.action="jab"
        w.step(a,b)
        old.step(a,b)
        check(bytes_to_var(w.save())[1]==old.save() and w.events==old.events,"no-jump exact parity")
    metrics.parity_ticks=180
    w=W.new(70.)
    var states:Array=[]
    var commands:Array=[]
    var peak:float=0.
    var initial:float=w.root_x(0)
    var first_x:float=0.
    var drift:float=0.
    var landed:int=-1
    for t in 100:
        var a:Dictionary={}
        if t==0:a={"edge":256,"forward":true}
        if t==12:a={"jump":true,"back":true}
        if t in range(13,16):a={"jump":true}
        if t==19:a={"edge":256}
        states.append(w.save())
        commands.append(a)
        w.step(a,{})
        peak=maxf(peak,-float(w.actors[0].y))
        if t==0:first_x=w.root_x(0)
        if t==1:drift=w.root_x(0)-first_x
        if t>12 and not w.airborne(0) and landed<0:landed=t
        check(w.root_x(1)-w.root_x(0)>=W.PUSH_GAP-.0001,"pushbox")
    check(w.jump_log.size()==2,"two impulses only; held and third ignored")
    check(first_x>initial and drift>.5,"inertia with no input")
    check(landed>20 and landed<90,"lands after second")
    var final:PackedByteArray=w.save()
    for at in [1,10,12,13,19,25,55]:
        w.restore(states[at])
        for t in range(at,100):
            w.step(commands[t],{})
            if t<99:check(w.save()==states[t+1],"snapshot replay")
        check(w.save()==final,"snapshot final")
    metrics.jump={"peak":peak,"landing_tick":landed,"log":w.jump_log,"no_input_drift":drift}
    # Same attack at the same gap, with/without the new movement. A late
    # jump must be interruptible by the real inherited contact resolver.
    var hit_cases:Array=[]
    var miss_cases:Array=[]
    for start in [16,17,18,19,20,21]:
        w=W.new(26.)
        var active_hit:bool=false
        for t in 55:
            var a:Dictionary={"action":"jab"} if t==0 else {}
            var was_active:bool=w.jump_state[1].active
            var b:Dictionary={"edge":256} if t==start else {}
            w.step(a,b)
            for e in w.events:
                if e.result=="hit" and (was_active or t==start):
                    active_hit=true
                    check(not w.jump_state[1].active and w.actors[1].stun>0,"real hit interrupts free flight")
                    var after_hit:PackedByteArray=w.save()
                    w.step({}, {"edge":256})
                    check(w.jump_log.size()==1,"hitstop/stun rejects second")
                    w.restore(after_hit)
            if active_hit:break
        if active_hit:hit_cases.append(start)
        elif w.contacts.any(func(e):return e.result=="miss"):miss_cases.append(start)
    check(not hit_cases.is_empty(),"real hit during jump")
    check(not miss_cases.is_empty(),"jump can evade real contact")
    metrics.contact={"interrupted_jump_starts":hit_cases,"miss_jump_starts":miss_cases}
    w=W.new(70.)
    for t in 12:w.step({"forward":true},{})
    var ground_v:float=w.jump_state[0].ground_vx
    check(ground_v>1.,"moving takeoff setup")
    w.step({"edge":256,"back":true},{})
    check(absf(float(w.jump_log[0][4])-ground_v)<.0001,"opposite input inherits takeoff momentum")
    check(float(w.jump_state[0].vx)>0. and float(w.jump_state[0].vx)<ground_v,"opposite input steers gradually")
    metrics.inherited={"ground_v":ground_v,"launch_v":w.jump_log[0][4],"steered_v":w.jump_state[0].vx}
    w=W.new(70.)
    var mirror=W.new(70.)
    var mirror_peak:float=0.
    var flight_ticks:int=0
    for t in 40:
        var a:Dictionary={"edge":256,"forward":true} if t==0 else {}
        w.step(a,{})
        mirror.step({},a)
        check(absf(w.root_x(0)+mirror.root_x(1))<.0001 and w.actors[0].y==mirror.actors[1].y,"mirrored flight")
        mirror_peak=maxf(mirror_peak,-float(w.actors[0].y))
        if w.airborne(0):flight_ticks+=1
    metrics.single={"peak":mirror_peak,"airborne_ticks":flight_ticks}
    # Explicit hitstun and external launch cannot grant a free second jump.
    w=W.new(26.)
    w.actors[0].stun=4
    w.step({"edge":256},{})
    check(w.jump_log.is_empty(),"stun rejects jump")
    w.actors[0].stun=0
    w.actors[0].vy=-2.7
    w.step({"edge":256},{})
    check(w.jump_log.is_empty(),"external launch rejects second")
    w=W.new(70.)
    w.step({"edge":256,"guard":true},{})
    check(w.jump_log.is_empty(),"guard rejects jump")
    w.step({}, {})
    w.freeze=3
    var frozen_x:float=w.root_x(0)
    w.step({"edge":256,"forward":true},{})
    var queued:PackedByteArray=w.save()
    for t in 2:w.step({}, {})
    check(w.jump_log.is_empty() and w.root_x(0)==frozen_x and w.actors[0].y==0.,"hitstop freezes flight")
    w.step({}, {})
    check(w.jump_log.size()==1 and w.airborne(0),"queued jump executes after freeze")
    var resumed:PackedByteArray=w.save()
    w.restore(queued)
    for t in 3:w.step({}, {})
    check(w.save()==resumed,"queued jump restore replay")
    for t in 35:w.step({}, {})
    check(not w.airborne(0),"first jump lands")
    w.step({"edge":256},{})
    check(w.jump_log.size()==2 and w.jump_log[-1][2]=="first","landing resets jump allowance")
    metrics.failures=failures
    print("UNIFIED_MOTION ",JSON.stringify(metrics))
    quit(0 if failures.is_empty() else 1)
