extends RefCounted
const P=preload("res://addons/pixelfx/composer/preset.gd")
const S=preload("sockets.gd")
const MAX_BYTES=131072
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
    return id in S.JOINTS or id in S.DERIVED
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
        l.emitter.radius=clampf(float(l.emitter.radius)*scale,0.,40.)
        for channel in l.get("curves",{}):
            if channel in ["size","speed"]:
                for point in l.curves[channel]:
                    point[1]=clampf(float(point[1])*scale,float(P.RANGES[channel][0]),float(P.RANGES[channel][1]))
    return copy
static func problem(d:Variant)->String:
    if not d is Dictionary or not keys(d,["schema","id","name","character_profile_id","ambient","attachments"]):return "profile envelope"
    if not P.num(d.schema,1,1) or not id_ok(d.id) or not id_ok(d.character_profile_id) or not d.name is String or d.name.strip_edges().is_empty() or d.name.length()>80:return "profile identity"
    if not d.ambient is Array or d.ambient.size()>32 or not d.attachments is Array or d.attachments.size()>16:return "profile capacity"
    var ids:Dictionary={}
    for a in d.ambient:
        if not a is Dictionary or not keys(a,["id","socket","enabled","transform","render_pass","playback","preset"]):return "ambient envelope"
        if not id_ok(a.id) or ids.has(a.id) or not socket_ok(a.socket) or not a.enabled is bool or not transform_ok(a.transform) or not a.render_pass in ["behind_body","front_body"]:return "ambient binding"
        ids[a.id]=true
        var q=a.playback
        if not q is Dictionary or not keys(q,["mode","phase","period"]) or not q.mode in ["loop","one_shot"] or not P.num(q.phase,0,10) or not P.num(q.period,0,10):return "playback"
        if not P.valid(a.preset):return "invalid Composer preset"
        # This vertical slice supports continuous smoke only. Do not silently
        # ignore additive light, target anchors, unsupported preset classes.
        for l in a.preset.layers:
            if l.type!="smoke" or not P.is_stream(l) or l.anchor!="origin" or float(l.glow)!=0. or l.collision or l.get("curves",{}).has("glow"):return "unsupported ambient layer"
        if q.mode=="loop":
            if float(q.period)<.2 or ceil(P.duration(a.preset)/float(q.period))>8:return "loop overlap budget"
        elif float(q.period)!=0.:return "one shot period"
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
