extends RefCounted
const P=preload("res://addons/pixelfx/composer/preset.gd")
const R=preload("res://addons/pixelfx/composer/renderer.gd")
const RNG=preload("res://addons/pixelfx/native/rng.gd")
const S=preload("sockets.gd")
const Profile=preload("profile.gd")
const Wings=preload("wings.gd")
const HISTORY=960
# Reserved frame key; a profile ID cannot contain a colon.
const MISSING_TRACK=":missing"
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

func modern()->bool:
    return int(data.get("schema",1))==2

# IDs cannot contain a colon; the target track cannot collide with another
# binding's origin track. Targets are raw sockets on this same character.
func track_key(id:String,anchor:String)->String:
    return id+":target" if anchor=="target" else id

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
    var last_missing:Dictionary={}
    # Read the previous recorded tick, never the tick being overwritten.
    # A rewind discards future frames; a gap starts a fresh epoch.
    var previous_missing:Dictionary=history.get(tick-1,{}).get(MISSING_TRACK,{}) if modern() else {}
    missing=[]
    for a in data.get("ambient",[]):
        var q:Dictionary=S.transform(sockets.get(a.socket,{}),a.transform)
        if q.is_empty():missing.append(a.socket)
        else:sample[a.id]=q
        if modern() and a.has("target_socket"):
            var target:Dictionary=sockets.get(a.target_socket,{})
            if target.is_empty():missing.append(a.target_socket)
            else:sample[track_key(a.id,"target")]={"position":target.position,"basis":target.basis,"scale":1.}
        if modern():
            var valid:bool=sample.has(a.id) and (not Profile.needs_target(compiled[a.id]) or sample.has(track_key(a.id,"target")))
            last_missing[a.id]=int(previous_missing.get(a.id,tick-1)) if valid else tick
    if modern():sample[MISSING_TRACK]=last_missing
    for a in data.get("attachments",[]):
        for id in a.sockets:
            if not sockets.has(id):missing.append(id)
    history[tick]=sample
    while first<latest-HISTORY+1:
        history.erase(first)
        first+=1

func sample(id:String,seconds:float,anchor:String="origin")->Dictionary:
    history_sample_calls+=1
    if latest<0:return {}
    var at:float=clampf(seconds*hz,float(first),float(latest))
    var lo:int=floori(at)
    var hi:int=mini(lo+1,latest)
    # An exact sample does not depend on the next tick's availability.
    # Keep legacy interpolation unchanged; tolerate only tiny FP roundoff.
    if modern() and absf(at-roundf(at))<.0000001:
        lo=roundi(at)
        hi=lo
        at=float(lo)
    var a:Dictionary=history.get(lo,{}).get(track_key(id,anchor),{})
    var b:Dictionary=history.get(hi,{}).get(track_key(id,anchor),{})
    if a.is_empty() or b.is_empty():return {}
    return {"position":Vector3(a.position).lerp(b.position,at-lo),"basis":Basis(a.basis).slerp(b.basis,at-lo),"scale":a.scale}

## The particle anchor callback consumes only a position. Do not allocate a
## full socket dictionary or interpolate a basis for every particle birth.
func sample_position(id:String,seconds:float,fallback:Vector3,anchor:String="origin")->Vector3:
    history_sample_calls+=1
    if latest<0:return fallback
    var at:float=clampf(seconds*hz,float(first),float(latest))
    var lo:int=floori(at)
    var hi:int=mini(lo+1,latest)
    if modern() and absf(at-roundf(at))<.0000001:
        lo=roundi(at)
        hi=lo
        at=float(lo)
    var a:Dictionary=history.get(lo,{}).get(track_key(id,anchor),{})
    var b:Dictionary=history.get(hi,{}).get(track_key(id,anchor),{})
    if a.is_empty() or b.is_empty():return fallback
    return Vector3(a.position).lerp(b.position,at-lo)

# The renderer's callback returns a Vector2, not an optional value. Reject an
# incomplete window before invoking it, rather than aliasing missing targets
# to the origin or drawing a spurious segment across missing samples.
# Pre-epoch queries clamp to the earliest retained pose, as in schema 1.
func complete_window(a:Dictionary,start:float)->bool:
    if latest<0:return false
    var lo:int=floori(clampf(start*hz,float(first),float(latest)))
    # The latest frame carries each binding's most recent missing tick.
    # It is reconstructed from the retained previous frame on replacement,
    # so the test is O(1) and does not add a rollback-sensitive side cache.
    var last_missing:Dictionary=history.get(latest,{}).get(MISSING_TRACK,{})
    return int(last_missing.get(a.id,latest))<lo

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
    if latest<0 or (modern() and tick!=latest):return
    # Time relative to simulation epoch, no reads of wall clock. Caller
    # supplies sequential samples (or re-records corrected rollback ticks).
    var time:float=float(tick)/hz
    var previous_defer_finish:bool=renderer.batch.defer_finish
    renderer.batch.defer_finish=true
    for a in data.get("ambient",[]):
        if not enabled.get(a.id,false) or a.render_pass!=pass_id or not socket_snapshot.has(a.socket):continue
        for window in windows(a,time):
            if modern() and not complete_window(a,float(window.start)):continue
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
                # Aimed layers interpret angle as an offset from the vector
                # between the two sampled sockets. Do not rotate it twice.
                if not modern() or not Profile.aims(l):
                    var orientation:Basis=birth.basis
                    if modern() and l.anchor=="target":
                        var anchor_birth:Dictionary=sample(a.id,float(window.start),"target")
                        if not anchor_birth.is_empty():orientation=anchor_birth.basis
                    var angle:float=deg_to_rad(float(l.angle))
                    var direction:Vector3=orientation*Vector3(cos(angle),sin(angle),0.)
                    if Vector2(direction.x,direction.y).length_squared()>.0001:
                        l.angle=rad_to_deg(atan2(direction.y,direction.x))
                layers.append(l)
            preset.layers=layers
            var effect_id:String=a.id
            var start:float=window.start
            var birth_position:Vector3=birth.position
            var provider:Callable
            if modern():
                var target_birth:Dictionary=sample(effect_id,start,"target") if a.has("target_socket") else {}
                var target_position:Vector3=target_birth.get("position",birth_position)
                provider=func(name:String,t:float)->Vector2:
                    if name=="target" and not target_birth.is_empty():
                        return S.project(sample_position(effect_id,start+t,target_position,"target"),origin)
                    # Composer also asks for a target for non-aimed field and
                    # organic layers; those layers ignore it by definition.
                    return S.project(sample_position(effect_id,start+t,birth_position),origin)
            else:
                provider=func(_name:String,t:float)->Vector2:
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
