extends RefCounted
const P=preload("res://addons/pixelfx/composer/preset.gd")
const R=preload("res://addons/pixelfx/composer/renderer.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const S=preload("sockets.gd")
const Profile=preload("profile.gd")
const Wings=preload("wings.gd")
const HISTORY=960
var data:Dictionary={}
var compiled:Dictionary={}
var history:Dictionary={}
var latest:int=-1
var first:int=0
var renderer=R.new()
var socket_snapshot:Dictionary={}
var enabled:Dictionary={}
var active_windows:int=0
var particles:int=0
var draw_us:int=0
var composer_us:int=0
var history_sample_calls:int=0
var missing:Array=[]
var hz:int=60

func configure(d:Dictionary,character_id:String,rate:int=60)->bool:
    if not Profile.problem(d).is_empty() or d.character_profile_id!=character_id or rate!=60:return false
    data=d.duplicate(true)
    compiled.clear()
    enabled.clear()
    for a in data.ambient:
        compiled[a.id]=Profile.scaled(a.preset,float(a.transform.scale))
        enabled[a.id]=a.enabled
    for a in data.attachments:enabled[a.id]=a.enabled
    hz=rate
    renderer.enable_acceleration(true)
    reset()
    return true
func reset()->void:
    history.clear()
    latest=-1
    first=0
    socket_snapshot={}
    missing=[]
func set_enabled(id:String,on:bool)->bool:
    if not enabled.has(id):return false
    enabled[id]=on
    return true
func record(tick:int,sockets:Dictionary)->void:
    if latest>=0 and tick<latest:
        for k in history.keys():
            if int(k)>tick:history.erase(k)
    if latest<0 or tick<first:
        history.clear()
        first=tick
    if latest>=0 and tick>latest+1:
        # A discontinuity is a new presentation epoch; no fabricated trail.
        history.clear()
        first=tick
    latest=tick
    socket_snapshot=sockets.duplicate(true)
    var sample:Dictionary={}
    missing=[]
    for a in data.get("ambient",[]):
        var q:Dictionary=S.transform(sockets.get(a.socket,{}),a.transform)
        if q.is_empty():missing.append(a.socket)
        else:sample[a.id]=q
    for a in data.get("attachments",[]):
        for id in a.sockets:
            if not sockets.has(id):missing.append(id)
    history[tick]=sample
    while first<latest-HISTORY+1:
        history.erase(first)
        first+=1

func sample(id:String,seconds:float)->Dictionary:
    history_sample_calls+=1
    if latest<0:return {}
    var at:float=clampf(seconds*hz,float(first),float(latest))
    var lo:int=floori(at)
    var hi:int=mini(lo+1,latest)
    var a:Dictionary=history.get(lo,{}).get(id,{})
    var b:Dictionary=history.get(hi,{}).get(id,{})
    if a.is_empty() or b.is_empty():return {}
    return {"position":Vector3(a.position).lerp(b.position,at-lo),"basis":Basis(a.basis).slerp(b.basis,at-lo),"scale":a.scale}

## The particle anchor callback consumes only a position. Do not allocate a
## full socket dictionary or interpolate a basis for every particle birth.
func sample_position(id:String,seconds:float,fallback:Vector3)->Vector3:
    history_sample_calls+=1
    if latest<0:return fallback
    var at:float=clampf(seconds*hz,float(first),float(latest))
    var lo:int=floori(at)
    var hi:int=mini(lo+1,latest)
    var a:Dictionary=history.get(lo,{}).get(id,{})
    var b:Dictionary=history.get(hi,{}).get(id,{})
    if a.is_empty() or b.is_empty():return fallback
    return Vector3(a.position).lerp(b.position,at-lo)

func windows(a:Dictionary,time:float)->Array:
    var age:float=time+float(a.playback.phase)
    var dur:float=P.duration(compiled[a.id])
    var period:float=a.playback.period
    if age<0.:return []
    if a.playback.mode=="one_shot":
        return [{"cycle":0,"start":-float(a.playback.phase),"age":age}] if age<dur else []
    var last:int=floori(age/period)
    var first_cycle:int=maxi(0,floori((age-dur)/period)+1)
    var out:Array=[]
    for n in range(first_cycle,last+1):
        var start:float=n*period-float(a.playback.phase)
        out.append({"cycle":n,"start":start,"age":time-start})
    return out

func draw(painter,pass_id:String,tick:int,origin:Vector2,floor_y:float)->void:
    var draw_stamp:int=Time.get_ticks_usec()
    active_windows=0
    particles=0
    draw_us=0
    composer_us=0
    history_sample_calls=0
    if latest<0:return
    # Time relative to simulation epoch, no reads of wall clock. Caller
    # supplies sequential samples (or re-records corrected rollback ticks).
    var time:float=float(tick)/hz
    var previous_defer_finish:bool=renderer.batch.defer_finish
    renderer.batch.defer_finish=true
    for a in data.get("ambient",[]):
        if not enabled.get(a.id,false) or a.render_pass!=pass_id or not socket_snapshot.has(a.socket):continue
        for window in windows(a,time):
            var birth:Dictionary=sample(a.id,float(window.start))
            if birth.is_empty():continue
            # Only seed and layer angle are changed below. Shallow-copy the
            # envelope and layer dictionaries; curves/emitter data are read-only
            # during Composer evaluation and need no recursive duplication.
            var preset:Dictionary=compiled[a.id].duplicate()
            preset.seed=RNG.hash32([int(preset.seed),str(a.id).hash(),int(window.cycle)])&0x7fffffff
            var layers:Array=[]
            # Composer is 2D. Local emission direction projected at cycle
            # start; actual birth positions are independently sampled below.
            for source_layer in preset.layers:
                var l:Dictionary=source_layer.duplicate()
                var angle:float=deg_to_rad(float(l.angle))
                var direction:Vector3=Basis(birth.basis)*Vector3(cos(angle),sin(angle),0.)
                if Vector2(direction.x,direction.y).length_squared()>.0001:
                    l.angle=rad_to_deg(atan2(direction.y,direction.x))
                layers.append(l)
            preset.layers=layers
            var effect_id:String=a.id
            var start:float=window.start
            var birth_position:Vector3=birth.position
            var provider:Callable=func(_name:String,t:float)->Vector2:
                return S.project(sample_position(effect_id,start+t,birth_position),origin)
            var composer_stamp:int=Time.get_ticks_usec()
            renderer.render(painter,preset,float(window.age),{},floor_y,provider,false)
            composer_us+=Time.get_ticks_usec()-composer_stamp
            active_windows+=1
            particles+=renderer.particles
    var flush_stamp:int=Time.get_ticks_usec()
    renderer.batch.flush()
    renderer.batch.defer_finish=previous_defer_finish
    composer_us+=Time.get_ticks_usec()-flush_stamp
    draw_us=Time.get_ticks_usec()-draw_stamp
func attachments(tick:int)->Array:
    var out:Array=[]
    for a in data.get("attachments",[]):
        if enabled.get(a.id,false):out.append_array(Wings.mesh(a,socket_snapshot,float(tick)/hz))
    return out
