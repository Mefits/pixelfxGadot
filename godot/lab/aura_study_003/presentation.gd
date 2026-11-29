extends RefCounted
## Presentation-only Aura adapter. It reads saved Aura cast/contact events and
## the real fist geometry; it never writes to the authoritative combat world.
## The visual reaction reuses the existing 0.95 pose choreography but ignores
## its root/flight physics. World movement and collision remain Aura-owned.
const Aura=preload("res://lab/aura_study_001/aura.gd")
const Body=preload("res://lab/body_ankle_069.gd")
const Impact=preload("res://lab/impact_landing_095.gd")
const P=preload("res://addons/pixelfx/composer/preset.gd")
const R=preload("res://addons/pixelfx/composer/renderer.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const PAINT=preload("res://addons/pixelfx/native/painter.gd")
const BINDINGS=preload("res://addons/creature/vfx_bindings.gd")
const SCALE:int=3
const FLOOR_Y:float=100.0
const REACTION_RATE:float=1.8
const RECOVERY_START:int=48
const RECOVERY_END:int=60

var renderer=R.new()
var painter
var compositor
var composite_us:int=0
var bank:Dictionary={}
var casts:Array=[{},{}]
var reactions:Array=[{},{}]
var active_events:Dictionary={}
var last_event_count:int=0
var last_tick:int=-1
var accelerated:bool=false
var update_us:int=0
var vfx_us:int=0
var active_casts:int=0
var vfx_event_count:int=0
var active_layers:int=0
var particles:int=0
var trail_segments:int=0
var organic_segments:int=0
var field_segments:int=0

func _init()->void:
    painter=PAINT.new(Aura.WIDTH,Aura.HEIGHT)
    accelerated=renderer.enable_acceleration(true)
    if ClassDB.class_exists("PixelFXRaster"):
        var candidate=ClassDB.instantiate("PixelFXRaster")
        if candidate!=null and candidate.has_method("add_light_scaled"):compositor=candidate
    var saved:Dictionary=BINDINGS.load_bank()
    for role in P.AURA_ROLES:
        var fallback:Dictionary=P.aura_demo(role)
        var chosen:Dictionary=saved.get(role,fallback)
        bank[role]=chosen.duplicate(true) if P.valid(chosen) else fallback

func reset()->void:
    casts=[{},{}]
    reactions=[{},{}]
    active_events={}
    last_event_count=0
    last_tick=-1
    update_us=0
    vfx_us=0
    composite_us=0
    active_casts=0
    vfx_event_count=0
    active_layers=0
    particles=0
    trail_segments=0
    organic_segments=0
    field_segments=0
    painter.clear()

func _cast_elapsed(world,state:Dictionary)->int:
    return maxi(0,int(world.tick)-int(state.start_tick)-(int(world.frozen_ticks)-int(state.start_frozen)))

func _update_casts(world)->void:
    for slot in 2:
        var cast:Dictionary=world.casts[slot]
        var state:Dictionary=casts[slot]
        if not cast.is_empty():
            var cast_id:int=int(cast.get("id",-1))
            if state.is_empty() or int(state.get("id",-2))!=cast_id:
                var age:int=maxi(0,int(world.players[slot].age))
                var initial:Dictionary=cast.get("geometry",{})
                var first:Vector2=Vector2(initial.get("center",world.point(slot,"hand_far")))
                var initial_samples:=PackedVector2Array()
                initial_samples.resize(age+1)
                for k in range(age+1):initial_samples[k]=first
                state={"id":cast_id,"start_tick":int(world.tick)-age,"start_frozen":int(world.frozen_ticks),"samples":initial_samples,"last_age":-1,"active":true}
            var elapsed:int=_cast_elapsed(world,state)
            var geometry:Dictionary=cast.get("geometry",{})
            var center:Vector2=Vector2(geometry.get("center",world.point(slot,"hand_far")))
            var samples:PackedVector2Array=state.samples
            if samples.size()<=elapsed:
                var old_size:int=samples.size()
                var last:Vector2=center if old_size==0 else samples[old_size-1]
                samples.resize(elapsed+1)
                for k in range(old_size,elapsed+1):samples[k]=last
            samples[elapsed]=center
            state.samples=samples
            state.last_age=elapsed
            state.active=true
            casts[slot]=state
        elif not state.is_empty():
            state.active=false
            casts[slot]=state
        state=casts[slot]
        if not state.is_empty() and not bool(state.active):
            var age_seconds:float=float(_cast_elapsed(world,state))/60.0
            var lifetime:float=maxf(P.duration(bank.aura_charge),P.duration(bank.aura_cast))
            if age_seconds>=lifetime+.04:casts[slot]={}

func _event_role(result:String)->String:
    match result:
        "hit":return "aura_hit"
        "block","parry":return "aura_block"
        "miss":return "aura_miss"
    return ""

func _start_reaction(world,event:Dictionary,event_id:String)->void:
    var target:int=int(event.get("target",-1))
    if target<0 or target>1:return
    var base_pose:Dictionary=world.players[target].final_pose.duplicate(true)
    var animator=Impact.new(Body.make_rig(),base_pose,Impact.Severity.HEAVY)
    var animator_id:int=int(event.get("tick",0))*4+target*2+int(event.get("attacker",0))
    if not animator.strike(animator_id,"BODY",-1.0,1.0,Impact.Severity.HEAVY):return
    reactions[target]={"id":event_id,"event_tick":int(event.get("tick",0)),"frozen_at":int(world.frozen_ticks),"anim_id":animator_id,"base_pose":base_pose,"pose":base_pose.duplicate(true),"phase":"LAUNCH","last_age":0,"anim_steps":0,"animator":animator,"visual_rig":Body.make_rig()}

func _ingest_events(world,reaction_enabled:bool)->void:
    var events:Array=world.fist_events
    if last_event_count>events.size():
        last_event_count=0
        active_events.clear()
        reactions=[{},{}]
    for index in range(last_event_count,events.size()):
        var event:Dictionary=events[index]
        var event_id:String=String(event.get("id",str(index)))
        var role:String=_event_role(String(event.get("result","")))
        if not role.is_empty():
            active_events[event_id]={"event":event.duplicate(true),"role":role,"frozen_at":int(world.frozen_ticks)}
        if reaction_enabled and String(event.get("result",""))=="hit":
            _start_reaction(world,event,event_id)
    last_event_count=events.size()

func _event_age(world,state:Dictionary)->int:
    var event:Dictionary=state.event
    return maxi(0,int(world.tick)-int(event.get("tick",0))-1-(int(world.frozen_ticks)-int(state.frozen_at)))

func _rebuild_reaction(state:Dictionary,age:int)->Dictionary:
    var base_pose:Dictionary=state.base_pose.duplicate(true)
    var animator=Impact.new(Body.make_rig(),base_pose,Impact.Severity.HEAVY)
    animator.strike(int(state.anim_id),"BODY",-1.0,1.0,Impact.Severity.HEAVY)
    var pose:Dictionary=base_pose.duplicate(true)
    var phase:String="LAUNCH"
    var steps:int=floori(float(age)*REACTION_RATE)
    for _step in range(steps):
        var sample:Dictionary=animator.step()
        pose=sample.pose.duplicate(true)
        phase=String(sample.get("phase",animator.state))
    state.animator=animator
    state.pose=pose
    state.phase=phase
    state.last_age=age
    state.anim_steps=steps
    state.visual_rig=Body.make_rig()
    return state

func _advance_reactions(world,reaction_enabled:bool)->void:
    if not reaction_enabled:return
    for slot in 2:
        var state:Dictionary=reactions[slot]
        if state.is_empty():continue
        var age:int=maxi(0,int(world.tick)-int(state.event_tick)-1-(int(world.frozen_ticks)-int(state.frozen_at)))
        var last_age:int=int(state.last_age)
        var target_steps:int=floori(float(age)*REACTION_RATE)
        if age<last_age:
            state=_rebuild_reaction(state,age)
        elif target_steps>int(state.anim_steps):
            var pose:Dictionary=state.pose
            var phase:String=String(state.phase)
            for _step in range(int(state.anim_steps),target_steps):
                var sample:Dictionary=state.animator.step()
                pose=sample.pose.duplicate(true)
                phase=String(sample.get("phase",state.animator.state))
            state.pose=pose
            state.phase=phase
            state.last_age=age
            state.anim_steps=target_steps
        else:
            state.last_age=age
        reactions[slot]=state if age<RECOVERY_END else {}

func _expire_events(world)->void:
    var ids:Array=active_events.keys()
    for event_id in ids:
        var state:Dictionary=active_events[event_id]
        var role:String=String(state.role)
        if not bank.has(role):
            active_events.erase(event_id)
            continue
        if float(_event_age(world,state))/60.0>=P.duration(bank[role]):active_events.erase(event_id)

func update(world,reaction_enabled:bool=true)->void:
    if int(world.tick)<last_tick:reset()
    if int(world.tick)==last_tick:return
    var started:int=Time.get_ticks_usec()
    _update_casts(world)
    _ingest_events(world,reaction_enabled)
    _advance_reactions(world,reaction_enabled)
    _expire_events(world)
    last_tick=int(world.tick)
    update_us=Time.get_ticks_usec()-started

func reaction_for(slot:int,current_pose:Dictionary)->Dictionary:
    if slot<0 or slot>1:return {}
    var state:Dictionary=reactions[slot]
    if state.is_empty():return {}
    var age:int=int(state.last_age)
    if age>=RECOVERY_END:return {}
    var pose:Dictionary=state.pose.duplicate(true)
    if current_pose.has("root"):pose.root=current_pose.root.duplicate(true)
    var blend:float=smoothstep(float(RECOVERY_START),float(RECOVERY_END),float(age))
    if blend>0.0:
        for key in pose.angles:
            if current_pose.angles.has(key):
                var a:float=float(pose.angles[key])
                var b:float=float(current_pose.angles[key])
                pose.angles[key]=a+wrapf(b-a,-180.0,180.0)*blend
    var rig=state.visual_rig
    rig.evaluate(pose)
    return {"rig":rig,"pose":pose,"phase":state.phase,"age":age}

func reaction_phase(slot:int)->String:
    if slot<0 or slot>1 or reactions[slot].is_empty():return ""
    return String(reactions[slot].phase)

func _sample(state:Dictionary,time:float,offset:Vector2)->Vector2:
    var samples:PackedVector2Array=state.get("samples",PackedVector2Array())
    if samples.is_empty():return offset
    var f:float=clampf(time*60.0,0.0,float(samples.size()-1))
    var lo:int=floori(f)
    var hi:int=mini(lo+1,samples.size()-1)
    return samples[lo].lerp(samples[hi],f-float(lo))+offset

func _draw_preset(preset:Dictionary,time:float,anchors:Dictionary,provider:Callable)->void:
    renderer.render(painter,preset,time,anchors,FLOOR_Y,provider,false)
    active_layers+=renderer.active_layers
    particles+=renderer.particles
    trail_segments+=renderer.trail_segments
    organic_segments+=renderer.organic_segments
    field_segments+=renderer.field_segments

## Prepare one confirmed event without mutating its saved preset or source event.
## Simultaneous hits receive opposite, normal-aligned visual centers and narrower
## directional layers so two contacts remain legible instead of collapsing together.
func event_visual(event:Dictionary,preset:Dictionary,simultaneous_hits:int,offset:Vector2)->Dictionary:
    var seeded:Dictionary=preset.duplicate(true)
    seeded.seed=RNG.hash32([int(preset.seed),int(event.get("tick",0)),int(event.get("attacker",0)),int(event.get("target",0))])&0x7fffffff
    var normal:Vector2=Vector2(event.get("normal",Vector2.RIGHT))
    if normal.length_squared()<.0001:normal=Vector2.RIGHT
    else:normal=normal.normalized()
    var point:Vector2=Vector2(event.get("point",Vector2.ZERO))
    var confirmed_hit:String=String(event.get("result",""))
    for layer in seeded.layers:
        if layer.type in ["sparks","slash","shockwave","tendril"]:
            layer.angle=wrapf(float(layer.angle)+rad_to_deg(normal.angle()),-180.0,180.0)
    if confirmed_hit=="hit" and simultaneous_hits>1:
        point+=normal*5.0
        for layer in seeded.layers:
            layer.glow*=.82
            match layer.type:
                "glow":
                    layer.size*=.82
                    layer.end_size*=.82
                "shockwave":
                    layer.size*=.78
                    layer.end_size*=.78
                    layer.field.aspect=maxf(.35,float(layer.field.aspect)*.85)
                "sparks":layer.spread=minf(float(layer.spread),150.0)
                "tendril":layer.spread=minf(float(layer.spread),70.0)
    return {"preset":seeded,"point":point+offset,"normal":normal}

func _composite(out:Image)->Image:
    var rgba:=Image.create_from_data(Aura.WIDTH,Aura.HEIGHT,false,Image.FORMAT_RGBA8,painter.rgba_bytes())
    rgba.resize(out.get_width(),out.get_height(),Image.INTERPOLATE_NEAREST)
    out.blend_rect(rgba,Rect2i(0,0,out.get_width(),out.get_height()),Vector2i.ZERO)
    var pixels:PackedByteArray=out.get_data()
    if compositor!=null:
        var composed:PackedByteArray=compositor.add_light_scaled(pixels,painter.light,Aura.WIDTH,Aura.HEIGHT,SCALE)
        if composed.size()==pixels.size():
            return Image.create_from_data(out.get_width(),out.get_height(),false,Image.FORMAT_RGBA8,composed)
    return _add_light_scalar(out,pixels)

func _add_light_scalar(out:Image,pixels:PackedByteArray)->Image:
    var width:int=out.get_width()
    for index in painter.light.size():
        var value:int=painter.light[index]
        if value==0:continue
        var red:int=value&255
        var green:int=(value>>8)&255
        var blue:int=(value>>16)&255
        if red+green+blue==0:continue
        var x:int=index%Aura.WIDTH
        var y:int=floori(float(index)/float(Aura.WIDTH))
        for dy in SCALE:
            for dx in SCALE:
                var at:int=((y*SCALE+dy)*width+(x*SCALE+dx))*4
                pixels[at]=mini(255,int(pixels[at])+red)
                pixels[at+1]=mini(255,int(pixels[at+1])+green)
                pixels[at+2]=mini(255,int(pixels[at+2])+blue)
                pixels[at+3]=255
    return Image.create_from_data(out.get_width(),out.get_height(),false,Image.FORMAT_RGBA8,pixels)

func render_vfx(world,out:Image,offset:Vector2)->Image:
    var started:int=Time.get_ticks_usec()
    composite_us=0
    painter.clear()
    active_casts=0
    vfx_event_count=0
    active_layers=0
    particles=0
    trail_segments=0
    organic_segments=0
    field_segments=0
    for slot in 2:
        var state:Dictionary=casts[slot]
        if state.is_empty():continue
        var elapsed:int=_cast_elapsed(world,state)
        var time:float=float(elapsed)/60.0
        var current:Vector2=_sample(state,time,offset)
        var anchors:Dictionary={"origin":current,"hand":current,"target":current}
        var provider:Callable=func(name:String,t:float)->Vector2:
            return _sample(state,t,offset)
        if bool(state.active):active_casts+=1
        if bool(state.active) and time<P.duration(bank.aura_charge):_draw_preset(bank.aura_charge,time,anchors,provider)
        if time<P.duration(bank.aura_cast):
            var cast_preset:Dictionary=bank.aura_cast
            if not bool(state.active):
                cast_preset=cast_preset.duplicate(true)
                for layer in cast_preset.layers:
                    if layer.type=="trail":
                        layer.duration=maxf(.05,minf(float(layer.duration),float(state.last_age)/60.0-float(layer.start)))
                    else:layer.enabled=false
            _draw_preset(cast_preset,time,anchors,provider)
    var ids:Array=active_events.keys()
    ids.sort()
    var hit_counts:Dictionary={}
    for event_id in ids:
        var hit_event:Dictionary=active_events[event_id].event
        if String(hit_event.get("result",""))!="hit":continue
        var event_tick:int=int(hit_event.get("tick",0))
        hit_counts[event_tick]=int(hit_counts.get(event_tick,0))+1
    for event_id in ids:
        var state:Dictionary=active_events[event_id]
        var role:String=String(state.role)
        var preset:Dictionary=bank[role]
        var age:float=float(_event_age(world,state))/60.0
        if age>=P.duration(preset):continue
        var event:Dictionary=state.event
        var visual:Dictionary=event_visual(event,preset,int(hit_counts.get(int(event.get("tick",0)),0)),offset)
        var point:Vector2=visual.point
        var anchors:Dictionary={"origin":point,"hand":point,"target":point}
        _draw_preset(visual.preset,age,anchors,Callable())
        vfx_event_count+=1
    if active_layers>0:
        var composite_started:int=Time.get_ticks_usec()
        out=_composite(out)
        composite_us=Time.get_ticks_usec()-composite_started
    vfx_us=Time.get_ticks_usec()-started
    return out

func save()->PackedByteArray:
    var reaction_data:Array=[]
    for state in reactions:
        if state.is_empty():
            reaction_data.append({})
        else:
            reaction_data.append({"id":state.id,"event_tick":state.event_tick,"frozen_at":state.frozen_at,"anim_id":state.anim_id,"base_pose":state.base_pose.duplicate(true),"pose":state.pose.duplicate(true),"phase":state.phase,"last_age":state.last_age,"anim_steps":state.anim_steps,"snapshot":state.animator.snapshot()})
    return var_to_bytes({"version":1,"last_tick":last_tick,"last_event_count":last_event_count,"casts":casts.duplicate(true),"active_events":active_events.duplicate(true),"reactions":reaction_data})

func restore(bytes:PackedByteArray)->void:
    var data:Dictionary=bytes_to_var(bytes)
    assert(int(data.get("version",-1))==1)
    last_tick=int(data.last_tick)
    last_event_count=int(data.last_event_count)
    casts=data.casts.duplicate(true)
    active_events=data.active_events.duplicate(true)
    reactions=[{},{}]
    for slot in 2:
        var state:Dictionary=data.reactions[slot]
        if state.is_empty():continue
        var animator=Impact.new(Body.make_rig(),state.base_pose,Impact.Severity.HEAVY)
        animator.restore(state.snapshot)
        state["animator"]=animator
        state["visual_rig"]=Body.make_rig()
        reactions[slot]=state
