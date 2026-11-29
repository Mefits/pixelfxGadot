extends RefCounted

# Bind a Workshop recipe to the existing v2 socket and render-pass contract.
static func surface_profile(index:int)->Dictionary:
    var result:=load_profile("res://lab/character_vfx/profiles/modern_demo_fx.json")
    if result.is_empty() or index<0 or index>=P.SURFACE_NAMES.size():return {}
    var binding:Dictionary=result.ambient[0].duplicate(true)
    binding.preset=P.surface_demo(index)
    for layer in binding.preset.layers:
        if layer.anchor=="hand":layer.anchor="origin"
    binding.socket="chest" if index<3 or index==6 else "hand_near"
    binding.target_socket="hand_far"
    binding.transform={"offset":[0,0,0],"rotation_deg":[0,0,0],"scale":1.}
    binding.render_pass="behind_body" if index<3 else "front_body"
    binding.playback={"mode":"loop","phase":0.0,"period":2.4}
    result.id="pfx_next_"+str(index)
    result.name=P.SURFACE_NAMES[index]
    result.ambient=[binding]
    result.attachments=[]
    return result

const P=preload("res://addons/pixelfx/composer/preset.gd")
const S=preload("sockets.gd")
const MAX_BYTES=131072
# Schema 1 is the original smoke-only contract. Schema 2 is opt-in and
# retains the Composer schema 1 data format and the same two render passes.
const MAX_MODERN_WINDOWS=32
const MAX_MODERN_LAYERS=64
const MAX_MODERN_WORK=16384
const MAX_MODERN_PIXEL_WORK=8000000
const LAYER_KEYS=["type","enabled","anchor","follow","start","duration","color","size","end_size","alpha","end_alpha","speed","end_speed","count","spread","angle","gravity","glow","x","y","curve","collision"]
static func keys(d:Dictionary, names:Array)->bool:
    if d.size()!=names.size():return false
    for k in names:
        if not d.has(k):return false
    return true
static func id_ok(v:Variant,max_length:int=48)->bool:
    if not v is String or v.is_empty() or v.length()>max_length:return false
    for c in v:
        if not c in "abcdefghijklmnopqrstuvwxyz0123456789_-":return false
    return true
static func transform_ok(t:Variant)->bool:
    if not t is Dictionary or not keys(t,["offset","rotation_deg","scale"]):return false
    if not P.num(t.scale,.1,4.):return false
    for k in ["offset","rotation_deg"]:
        if not t[k] is Array or t[k].size()!=3:return false
        var limit:float=256. if k=="offset" else 360.
        for n in t[k]:
            if not P.num(n,-limit,limit):return false
    return true
static func socket_ok(id:Variant)->bool:
    return id is String and (id in S.JOINTS or id in S.DERIVED)
static func scaled(p:Dictionary,scale:float)->Dictionary:
    var copy:Dictionary=p.duplicate(true)
    for l in copy.layers:
        for k in ["size","end_size"]:
            l[k]=clampf(float(l[k])*scale,.5,80.)
        for k in ["speed","end_speed"]:
            l[k]=clampf(float(l[k])*scale,0.,200.)
        for k in ["x","y"]:
            l[k]=clampf(float(l[k])*scale,-100.,100.)
        l.gravity=clampf(float(l.gravity)*scale,-200.,300.)
        if P.is_stream(l):
            l.emitter.radius=clampf(float(l.emitter.radius)*scale,0.,40.)
        if l.type=="trail":
            l.trail.break_distance=clampf(float(l.trail.break_distance)*scale,4.,120.)
            l.trail.jitter=clampf(float(l.trail.jitter)*scale,0.,12.)
        if l.type in P.ORGANIC_TYPES:
            l.organic.length=clampf(float(l.organic.length)*scale,4.,96.)
            l.organic.wave=clampf(float(l.organic.wave)*scale,0.,32.)
        if l.type in P.FIELD_TYPES:
            l.field.length=clampf(float(l.field.length)*scale,4.,160.)
            l.field.thickness=clampf(float(l.field.thickness)*scale,.5,12.)
        for channel in l.get("curves",{}):
            if channel in ["size","speed"]:
                for point in l.curves[channel]:
                    point[1]=clampf(float(point[1])*scale,float(P.RANGES[channel][0]),float(P.RANGES[channel][1]))
    return copy
static func allowed_keys(d:Dictionary,required:Array,optional:Array=[])->bool:
    for k in required:
        if not d.has(k):return false
    for k in d:
        if not k in required and not k in optional:return false
    return true

static func aims(l:Dictionary)->bool:
    return (l.type in P.ORGANIC_TYPES and bool(l.organic.aim)) or (l.type in P.FIELD_TYPES and bool(l.field.aim))

static func needs_target(p:Dictionary)->bool:
    for l in p.layers:
        if l.anchor=="target" or aims(l) or l.type in ["flow_fold","front_fold","pressure_debris"]:return true
    return false

static func modern_problem(p:Dictionary)->String:
    if not keys(p,["schema","name","seed","layers"]) or p.name.strip_edges().is_empty() or p.name.length()>80 or float(p.seed)!=floorf(float(p.seed)):return "modern preset envelope"
    for l in p.layers:
        if not allowed_keys(l,LAYER_KEYS,["curves","emitter","trail","organic","field"]):return "modern layer envelope"
        if not l.anchor in ["origin","target"] or l.collision:return "unsupported ambient anchor/collision"
        if float(l.count)!=floorf(float(l.count)):return "fractional layer count"
        if P.is_stream(l) and not keys(l.emitter,["rate","life","life_jitter","shape","radius"]):return "emitter envelope"
        if l.type=="trail":
            if not keys(l.trail,["life","rate","break_distance","style","jitter"]):return "trail envelope"
            # Trails always evaluate historical samples, not a followed point.
            if l.follow:return "trail follow unsupported"
        if l.type in P.ORGANIC_TYPES and not keys(l.organic,["arms","length","wave","frequency","taper","pulse","stretch","aim"]):return "organic envelope"
        if l.type in P.FIELD_TYPES and not keys(l.field,["thickness","length","aspect","rotation","distortion","aim"]):return "field envelope"
        if l.anchor=="target" and aims(l):return "target anchor cannot aim at itself"
    return ""

# Admission budget, not a timing estimate: bound overlapping layer instances,
# primitive generation and an estimated footprint proxy after scaling.
# Every admitted preset still uses the Composer's own hard per-layer bounds.
static func layer_work(l:Dictionary)->Vector2i:
    var size:float=maxf(float(l.size),float(l.end_size))
    for point in l.get("curves",{}).get("size",[]):size=maxf(size,float(point[1]))
    var lit:bool=float(l.glow)>0.
    for point in l.get("curves",{}).get("glow",[]):lit=lit or float(point[1])>0.
    var ops:int=1
    var footprint:float=pow(2.*size+3.,2.)
    if P.is_stream(l):
        ops=mini(P.birth_count(l),ceili(P.max_particle_life(l)*float(l.emitter.rate))+2)
        if lit:
            ops*=2
            footprint=pow(4.*size+3.,2.)
    elif l.type in P.PARTICLE_TYPES:
        ops=int(l.count)*(2 if lit else 1)
        if lit:footprint=pow(4.*size+3.,2.)
    elif l.type=="trail":
        var segments:int=mini(P.MAX_TRAIL_SEGMENTS+1,ceili(float(l.trail.life)*float(l.trail.rate))+2)
        ops=segments*(clampi(ceili(float(l.trail.break_distance)/1.5),1,32)+(1 if lit else 0))
        footprint=pow(2.8*size+3.,2.) if lit else pow(size+3.,2.)
        if l.trail.style=="electric":
            footprint=maxf(footprint,float(l.trail.jitter)*2.+5.)
    elif l.type=="tendril":
        var steps:int=clampi(ceili(float(l.organic.length)*(1.+float(l.organic.stretch))/2.),8,P.MAX_ORGANIC_SEGMENTS)
        ops=int(l.organic.arms)*steps*(16+(1 if lit else 0))
        footprint=pow(2.9*size+5.,2.) if lit else pow(1.45*size+5.,2.)
    elif l.type=="organic_mass":
        ops=50+(1 if lit else 0)
        footprint=pow(2.*size*(1.+float(l.organic.pulse))/(1.-float(l.organic.stretch))+3.,2.)
    elif l.type=="lightning":
        # Recursive bolt branches are depth-bounded in the Composer. Charge a
        # conservative cost independent of their random realized branch count.
        ops=mini(4,int(l.count))*ceili(size*32.)
        footprint=25.
    elif l.type in P.FIELD_TYPES:
        var n:int=mini(int(l.count),8)
        var w:int=clampi(ceili(float(l.field.thickness)),1,12)
        var light_stamps:int=0
        var light_radius:float=size
        var base_pixels:float=0.
        match l.type:
            "shockwave":
                ops=n*96*w
                light_stamps=1
            "orb":
                ops=n*96*w+3
                base_pixels=3.*pow(2.*size+3.,2.)
                light_stamps=1
                light_radius=size*1.5
            "beam":
                var steps:int=clampi(ceili(float(l.field.length)/3.),2,64)
                ops=steps*(12+w)
                light_stamps=floori(float(steps)/4.)
                light_radius=maxf(2.,size*2.)
            "vortex":
                ops=n*48*w
                light_stamps=1
                light_radius=size*.8
            "rift":
                ops=48*(12+2*w)
                light_stamps=12
                light_radius=maxf(2.,size*2.)
        # Strokes have linear pixel work; account for large distortions
        # and separate the much wider discs/glow stamps from the strokes.
        footprint=maxf(64.,2.*size*(1.+float(l.field.distortion))+float(l.field.length)+3.)
        base_pixels+=ops*footprint
        if lit:
            ops+=light_stamps
            base_pixels+=light_stamps*pow(2.*light_radius+3.,2.)
        return Vector2i(ops,mini(MAX_MODERN_PIXEL_WORK+1,ceili(base_pixels)))
    elif l.type=="ring" or l.type=="slash":
        ops=320+(1 if lit else 0)
        footprint=8.
        if lit:
            var glow_radius:float=size+4. if l.type=="ring" else size
            return Vector2i(ops,mini(MAX_MODERN_PIXEL_WORK+1,ceili(ops*footprint+pow(2.*glow_radius+3.,2.))))
    elif l.type=="glow":
        ops=2
    return Vector2i(ops,mini(MAX_MODERN_PIXEL_WORK+1,ceili(ops*footprint)))

static func problem(d:Variant)->String:
    if not d is Dictionary or not keys(d,["schema","id","name","character_profile_id","ambient","attachments"]):return "profile envelope"
    if not (P.num(d.schema,1,1) or P.num(d.schema,2,2)) or not id_ok(d.id) or not id_ok(d.character_profile_id) or not d.name is String or d.name.strip_edges().is_empty() or d.name.length()>80:return "profile identity"
    if not d.ambient is Array or d.ambient.size()>32 or not d.attachments is Array or d.attachments.size()>16:return "profile capacity"
    var ids:Dictionary={}
    var modern:bool=int(d.schema)==2
    var total_windows:int=0
    var total_layers:int=0
    var total_work:int=0
    var total_pixel_work:int=0
    for a in d.ambient:
        if not a is Dictionary:return "ambient envelope"
        var required:Array=["id","socket","enabled","transform","render_pass","playback","preset"]
        if not allowed_keys(a,required,["target_socket"] if modern else []):return "ambient envelope"
        if not id_ok(a.id) or ids.has(a.id) or not socket_ok(a.socket) or not a.enabled is bool or not transform_ok(a.transform) or not a.render_pass in ["behind_body","front_body"]:return "ambient binding"
        ids[a.id]=true
        var q=a.playback
        if not q is Dictionary or not keys(q,["mode","phase","period"]) or not q.mode in ["loop","one_shot"] or not P.num(q.phase,0,10) or not P.num(q.period,0,10):return "playback"
        if not P.valid(a.preset):return "invalid Composer preset"
        if modern:
            var issue:String=modern_problem(a.preset)
            if not issue.is_empty():return issue
            if a.has("target_socket") and not socket_ok(a.target_socket):return "target socket"
            if needs_target(a.preset) and not a.has("target_socket"):return "target socket required"
        else:
            # Preserve the legacy strict smoke-only contract.
            for l in a.preset.layers:
                if l.type!="smoke" or not P.is_stream(l) or l.anchor!="origin" or float(l.glow)!=0. or l.collision or l.get("curves",{}).has("glow"):return "unsupported ambient layer"
        var overlap:int=1
        if q.mode=="loop":
            if float(q.period)<.2:return "loop overlap budget"
            overlap=ceili(P.duration(a.preset)/float(q.period))
            if overlap>8:return "loop overlap budget"
        elif float(q.period)!=0.:return "one shot period"
        if modern:
            total_windows+=overlap
            total_layers+=overlap*a.preset.layers.size()
            # Count disabled layers too: the public enable API must not allow
            # a profile to escape the admission budget after configuration.
            var scaled_preset:Dictionary=scaled(a.preset,float(a.transform.scale))
            if not P.valid(scaled_preset):return "scaled Composer preset"
            for l in scaled_preset.layers:
                var cost:Vector2i=layer_work(l)
                total_work+=overlap*cost.x
                total_pixel_work+=overlap*cost.y
            if total_windows>MAX_MODERN_WINDOWS or total_layers>MAX_MODERN_LAYERS or total_work>MAX_MODERN_WORK or total_pixel_work>MAX_MODERN_PIXEL_WORK:return "modern workload budget"
    var wing_count:int=0
    for a in d.attachments:
        if not a is Dictionary or not keys(a,["id","kind","sockets","enabled","transform","render_pass","asset_id","animation_id"]):return "attachment envelope"
        if not id_ok(a.id) or ids.has(a.id) or not a.enabled is bool or not transform_ok(a.transform):return "attachment binding"
        ids[a.id]=true
        if a.kind!="spatial_surface" or a.render_pass!="shared_depth" or a.asset_id!="energy_wing_pair" or a.animation_id!="idle_wings":return "unsupported attachment asset"
        if not a.sockets is Array or a.sockets!=["back_near","back_far"]:return "wing socket pair"
        wing_count+=1
    if wing_count>1:return "wing budget"
    return ""
static func load_profile(path:String)->Dictionary:
    var f:=FileAccess.open(path,FileAccess.READ)
    if f==null or f.get_length()>MAX_BYTES:return {}
    var d=JSON.parse_string(f.get_as_text())
    return d if problem(d).is_empty() else {}
