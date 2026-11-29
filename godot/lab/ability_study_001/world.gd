extends "res://lab/combat_study_005/world.gd"
const Profiles=preload("profiles.gd")
var entities:Array=[]
var lifecycle:Array=[]
var next_entity:int=1
var previous_elbows:Array=[]
var previous_travel:Array=[]
var ground_dash_budget:float=0.
var ability_enabled:bool=true
var ability_contact_us:int=0

func _init(gap:float=30.,stop_enabled:bool=true,profile:int=2,enabled:bool=true):
    super(gap,stop_enabled,profile)
    ability_enabled=enabled
    for id in Profiles.DATA:
        var p:Dictionary=Profiles.DATA[id]
        var clip:Dictionary=Profiles.compile_clip(id)
        if clip.is_empty():clip=retime(bank[p.motion.get("clip","cross")],p.motion.release,p.motion.length)
        # Contact collection belongs to world, not the motion marker itself.
        clip.markers={}
        bank[id]=clip

func rule_for(action:String)->Dictionary:
    if Profiles.has_action(action):return Profiles.DATA[action].impact if ability_enabled else {}
    return super.rule_for(action)

func can_start(slot:int,action:String)->bool:
    if Profiles.has_action(action):return ability_enabled and not airborne(slot) and actors[slot].remaining==0
    return super.can_start(slot,action)

func can_cancel(slot:int)->bool:
    if Profiles.has_action(actors[slot].action) or Profiles.has_action(actors[slot].buffer):return false
    return super.can_cancel(slot)

func started(slot:int,previous_action:String,next:String,cancelled:bool,old_remaining:int)->void:
    super.started(slot,previous_action,next,cancelled,old_remaining)
    if not Profiles.has_action(next):return
    var initial:Vector2=tip(slot,Profiles.DATA[next].motion.anchor)
    var e:Dictionary={"id":next_entity,"owner":slot,"attack":next,"age":0,"detached":false,"spent":false,"p":initial,"origin":initial,"travel":0.,"dash_travel":0.}
    next_entity+=1
    entities.append(e)
    lifecycle.append([tick,e.id,"start",slot])

func interrupted(slot:int)->void:
    super.interrupted(slot)
    for e in entities:
        if e.owner==slot and not e.detached and not e.spent:
            e.spent=true
            lifecycle.append([tick,e.id,"interrupt",slot])

func step(left:Dictionary,right:Dictionary)->void:
    ability_contact_us=0
    var commands:Array=[left,right]
    var dash_slots:Array=[false,false]
    var dash_count:int=0
    for i in 2:
        var requested:String=String(commands[i].get("action",""))
        if Profiles.has_action(requested) and float(Profiles.DATA[requested].movement.speed)>0. and can_start(i,requested):
            dash_slots[i]=true
        for e in entities:
            if e.owner!=i or e.detached or e.spent:continue
            var movement:Dictionary=Profiles.DATA[e.attack].movement
            if float(movement.speed)>0. and e.age<=int(movement.last):dash_slots[i]=true
        if dash_slots[i]:dash_count+=1
    var free_gap:float=maxf(0.,root_x(1)-root_x(0)-PUSH_GAP)
    ground_dash_budget=free_gap/float(maxi(1,dash_count)) if dash_count>0 else 0.
    previous_elbows=[{"hand_near":point(0,"elbow_near"),"hand_far":point(0,"elbow_far")},{"hand_near":point(1,"elbow_near"),"hand_far":point(1,"elbow_far")}]
    previous_travel=[players[0].gait.travel,players[1].gait.travel]
    super.step(left,right)

func motion_command(slot:int,action:String,command:Dictionary)->Dictionary:
    command=super.motion_command(slot,action,command)
    if not Profiles.has_action(action):return command
    command.speed=0.
    command.travel_limit=0.
    for e in entities:
        if e.owner!=slot or e.attack!=action or e.detached or e.spent:continue
        var m:Dictionary=Profiles.DATA[action].movement
        if m.speed>0. and e.age>=m.first and e.age<=m.last:
            command.speed=m.speed
            # Combat004's approach_budget is reserved for aerial chase and is
            # zero at close range. Ground ability dashes use the remaining
            # pushbox-safe lane, shared evenly by simultaneous dashers.
            command.travel_limit=minf(ground_dash_budget,maxf(0.,float(m.distance)-float(e.dash_travel)))
    return command

static func near_segment(a:Vector2,b:Vector2)->float:
    if a.distance_squared_to(b)<.000001:return a.length()
    return Geometry2D.get_closest_point_to_segment(Vector2.ZERO,a,b).length()

static func blade_end(hand:Vector2,_elbow:Vector2,sign_x:float,length:float)->Vector2:
    # Crescent Rift projects forward from the wrist. Keeping its blade axis
    # forward/down matches the visible slash and prevents an unrelated raised
    # forearm pose from rotating the authoritative weapon into the sky.
    return hand+Vector2(sign_x,0.35).normalized()*length

func contact_event(e:Dictionary,point_at:Vector2,distance:float,hit:bool,blocking:bool)->Dictionary:
    var i:int=e.owner
    var result:String=("block" if blocking else "hit") if hit else "miss"
    var normal:Vector2=(center(1-i)-point_at).normalized()
    if normal.length_squared()<.0001:normal=Vector2(facing(i),0.)
    var ev:Dictionary={"id":"ability:%d:0"%int(e.id),"tick":tick,"attacker":i,"target":1-i,"attack":e.attack,"result":result,"anchor":Profiles.DATA[e.attack].motion.anchor,"point":point_at,"distance":distance,"entity":e.id,"normal":normal}
    # Reuse 005's classification (parry/escape) and the one resolver.
    return marker_event(ev,Vector2.ZERO,Vector2.ZERO,blocking,"strike")

func collect_contacts(pending:Array,old_centers:Array,old_tips:Array,blocking:Array,actions:Array)->void:
    var started:int=Time.get_ticks_usec()
    var keep:Array=[]
    for e in entities:
        var i:int=e.owner
        var j:int=1-i
        var p:Dictionary=Profiles.DATA[e.attack]
        var g:Dictionary=p.interaction
        if e.spent:continue
        if not e.detached and actions[i]!=e.attack:
            lifecycle.append([tick,e.id,"end",i])
            continue
        e.age+=1
        e.dash_travel+=maxf(0.,float(players[i].gait.travel)-float(previous_travel[i])) if p.movement.speed>0. else 0.
        var hand:Vector2=tip(i,p.motion.anchor)
        var old_hand:Vector2=old_tips[i][p.motion.anchor]
        var a:Vector2=old_hand-Vector2(old_centers[j])
        var b:Vector2=hand-center(j)
        var distance:float=INF
        var at:Vector2=hand
        var expired:bool=false
        if g.kind=="projectile":
            if not e.detached and e.age>=g.first:
                e.detached=true
                e.p=hand
                e.origin=hand
                e.flight=0
                lifecycle.append([tick,e.id,"release",i,hand])
            if e.detached:
                var old:Vector2=e.p
                var delta:float=0. if e.flight==0 else minf(float(g.speed),maxf(0.,float(g.range)-float(e.travel)))
                var next_travel:float=minf(float(g.range),float(e.travel)+delta)
                var progress:float=next_travel/maxf(1.,float(g.range))
                var arc_y:float=-float(g.get("arc_height",0.))*sin(PI*progress) if String(g.get("trajectory","linear"))=="arc" else 0.
                var next:Vector2=Vector2(float(e.origin.x)+facing(i)*next_travel,float(e.origin.y)+arc_y)
                distance=(old-center(j)).length() if e.flight==0 else near_segment(old-Vector2(old_centers[j]),next-center(j))
                e.p=next
                e.travel=next_travel
                e.flight+=1
                at=next
                expired=e.travel>=g.range or e.flight>=p.lifecycle.life
        elif g.kind=="wave":
            if not e.detached and e.age>=g.first:
                e.detached=true
                e.origin=Vector2(root_x(i),0.)
                e.p=e.origin+Vector2(facing(i)*4.,0.)
                e.travel=4.
                e.flight=0
                lifecycle.append([tick,e.id,"release",i,e.p])
            if e.detached:
                var delta:float=0. if e.flight==0 else minf(float(g.speed),maxf(0.,float(g.range)-float(e.travel)))
                e.travel+=delta
                e.p=Vector2(float(e.origin.x)+facing(i)*e.travel,0.)
                e.flight+=1
                at=e.p
            distance=absf(float(e.p.x)-root_x(j)) if not airborne(j) else 1000000000.0
            expired=e.travel>=g.range or e.flight>=p.lifecycle.life
        elif g.kind=="beam":
            e.p=hand
            if e.age>=g.first and e.age<=g.last:
                var endpoint:Vector2=hand+Vector2(facing(i)*float(g.length),0.)
                at=Geometry2D.get_closest_point_to_segment(center(j),hand,endpoint)
                distance=at.distance_to(center(j))
                expired=e.age>=g.last
        elif e.age>=g.first and e.age<=g.last:
            if g.kind=="blade":
                var old_end:Vector2=blade_end(old_hand,previous_elbows[i][p.motion.anchor],facing(i),g.length)
                var end:Vector2=blade_end(hand,point(i,str(p.motion.anchor).replace("hand_","elbow_")),facing(i),g.length)
                # Sweep nine evenly spaced blade points against moving hurt circle.
                # Bounded sampling, not an exact continuous rotating capsule.
                for n in range(9):
                    var u:float=float(n)/8.
                    var d:float=near_segment(old_hand.lerp(old_end,u)-Vector2(old_centers[j]),hand.lerp(end,u)-center(j))
                    if d<distance:
                        distance=d
                        at=hand.lerp(end,u)
            else:distance=near_segment(a,b)
            expired=e.age>=g.last
        var hit:bool=distance<=RADIUS+float(g.radius)
        if hit or expired:
            pending.append(contact_event(e,at,distance if is_finite(distance) else 9999.,hit,blocking[j]))
            lifecycle.append([tick,e.id,"contact" if hit else "expire",i,e.dash_travel,e.travel])
            if g.kind=="blade":
                pending[-1].blade_base=hand
                pending[-1].blade_end=blade_end(hand,point(i,str(p.motion.anchor).replace("hand_","elbow_")),facing(i),g.length)
            # A struck attached effect can still be represented by the event;
            # it cannot hit again. Projectile dies on any resolved contact.
            continue
        keep.append(e)
    entities=keep
    ability_contact_us=Time.get_ticks_usec()-started

func after_resolve(ev:Dictionary)->void:
    super.after_resolve(ev)
    if Profiles.has_action(ev.attack) and ev.result=="hit":
        var target:Dictionary=actors[ev.target]
        var impact:Dictionary=Profiles.DATA[ev.attack].impact
        target.push_v=maxf(float(target.push_v),float(impact.push))
        var launch:float=float(impact.get("launch",0.))
        if launch<0. and float(target.y)==0. and float(target.vy)==0.:target.vy=launch

func save()->PackedByteArray:
    return var_to_bytes([2,super.save(),entities,lifecycle,next_entity,ability_enabled])

func restore(bytes:PackedByteArray)->void:
    var s:Array=bytes_to_var(bytes)
    assert(s[0]==2 and s[5]==ability_enabled)
    super.restore(s[1])
    entities=s[2]
    lifecycle=s[3]
    next_entity=s[4]
