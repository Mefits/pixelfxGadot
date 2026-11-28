extends RefCounted
const Bridge=preload("bridge.gd")
const Runtime=preload("runtime.gd")
const Profile=preload("res://lab/character_lab/profile.gd")
const FxProfile=preload("profile.gd")
const Wings=preload("wings.gd")
const Painter=preload("res://addons/pixelfx/native/painter.gd")
const Hand=preload("res://lab/aura_study_003/hand.gd")
const W=264
const H=120
const SCALE=3
const ORIGIN=Vector2(132,100)
const CW=330
const CH=360
var raster
var aura
var hand=Hand.new()
var bridge=Bridge.new()
var fx=Runtime.new()
var behind=Painter.new(W,H)
var front=Painter.new(W,H)
var player_profile:Dictionary={}
var target_profile:Dictionary={}
var sidecar:Dictionary={}
var ability_on:bool=true
var smoke_on:bool=true
var wings_on:bool=true
var render_us:int=0
var bridge_us:int=0
var body_us:int=0
var smoke_us:int=0
var fist_us:int=0
var crop_raster:bool=true
var particles:int=0
var window_count:int=0
var last_parts:int=0
var last_error:String=""
var last_ability:Dictionary={}
func _init()->void:
    if ClassDB.class_exists("PixelFXBodyRaster"):raster=ClassDB.instantiate("PixelFXBodyRaster")
    if ClassDB.class_exists("PixelFXAuraRaster"):aura=ClassDB.instantiate("PixelFXAuraRaster")
func setup()->bool:
    player_profile=Profile.load_profile("res://lab/character_lab/profiles/control.json")
    target_profile=player_profile.duplicate(true)
    if player_profile.is_empty():return false
    target_profile.palette[1]=[0xffd1ac91,0xff987b62,0xff67503f,0xff423327]
    sidecar=FxProfile.load_profile("res://lab/character_vfx/profiles/control_fx.json")
    return raster!=null and aura!=null and fx.configure(sidecar,player_profile.id)
func reset()->void:
    fx.reset()
    bridge.reset()
    last_ability={}
func image_of(q:Dictionary)->Image:
    return Image.create_from_data(q.width,q.height,false,Image.FORMAT_RGBA8,q.rgba)
func cfg_for(root_x:float,profile:Dictionary,debug:bool=false)->Dictionary:
    var materials:Array=Profile.materials(profile)
    materials.append_array(Wings.PALETTES)
    return {"width":CW,"height":CH,"origin":[float(CW)/2.-roundi(root_x*SCALE),ORIGIN.y*SCALE],"density":float(SCALE),"ink":0xff101820,"outline":1,"light":[-.48,-.64,.6],"seams":false,"debug":debug,"materials":materials}
func body_result(parts:Array,root_x:float,profile:Dictionary,debug:bool=false)->Dictionary:
    return raster.render(cfg_for(root_x,profile,debug),parts)
## Integer-translation crop, not LOD. Keep the same density, mesh, lighting
## and output pixel grid; leave a margin for native tone/outline neighbours.
func crop_bounds(parts:Array,cfg:Dictionary)->Rect2i:
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for p in parts:
        if p.type=="triangle":
            for vertex in [p.a,p.b,p.c]:
                var at:=Vector2(float(vertex[0]),float(vertex[1]))
                lo=lo.min(at)
                hi=hi.max(at)
        elif p.type=="ellipsoid":
            var at:=Vector2(float(p.center[0]),float(p.center[1]))
            var rad:float=maxf(float(p.radii[0]),maxf(float(p.radii[1]),float(p.radii[2])))
            lo=lo.min(at-Vector2.ONE*rad)
            hi=hi.max(at+Vector2.ONE*rad)
        else:return Rect2i(0,0,CW,CH)
    if not lo.is_finite() or not hi.is_finite():return Rect2i(0,0,CW,CH)
    var origin:=Vector2(float(cfg.origin[0]),float(cfg.origin[1]))
    var a:Vector2=lo*float(cfg.density)+origin-Vector2.ONE*4.
    var b:Vector2=hi*float(cfg.density)+origin+Vector2.ONE*4.
    var start:=Vector2i(floori(a.x),floori(a.y))
    var end:=Vector2i(ceili(b.x),ceili(b.y))
    return Rect2i(start,end-start).intersection(Rect2i(0,0,CW,CH))
func body_blit(out:Image,parts:Array,root_x:float,profile:Dictionary)->bool:
    last_parts=maxi(last_parts,parts.size())
    var cfg:Dictionary=cfg_for(root_x,profile)
    var bounds:Rect2i=crop_bounds(parts,cfg) if crop_raster else Rect2i(0,0,CW,CH)
    if not bounds.has_area():return true
    cfg.width=bounds.size.x
    cfg.height=bounds.size.y
    cfg.origin=[float(cfg.origin[0])-bounds.position.x,float(cfg.origin[1])-bounds.position.y]
    var q:Dictionary=raster.render(cfg,parts)
    if not q.get("ok",false):
        last_error=str(q)
        return false
    var im:Image=image_of(q)
    var x:int=roundi(ORIGIN.x*SCALE)+roundi(root_x*SCALE)-CW/2
    out.blend_rect(im,Rect2i(Vector2i.ZERO,bounds.size),Vector2i(x,0)+bounds.position)
    return true
func composite(out:Image,painter)->void:
    var im:=Image.create_from_data(W,H,false,Image.FORMAT_RGBA8,painter.rgba_bytes())
    im.resize(W*SCALE,H*SCALE,Image.INTERPOLATE_NEAREST)
    out.blend_rect(im,Rect2i(0,0,W*SCALE,H*SCALE),Vector2i.ZERO)
func render(prepared:Dictionary,tick:int,other:Dictionary={},ability:Dictionary={})->Image:
    var start:int=Time.get_ticks_usec()
    if prepared.is_empty():last_error="empty character bridge";return null
    var out:=Image.create(W*SCALE,H*SCALE,false,Image.FORMAT_RGBA8)
    out.fill(Color("#27343e"))
    out.fill_rect(Rect2i(0,int(ORIGIN.y*SCALE),W*SCALE,2),Color("#83949c"))
    behind.clear()
    front.clear()
    body_us=0
    smoke_us=0
    fist_us=0
    fx.record(tick,prepared.sockets)
    for a in sidecar.ambient:fx.set_enabled(a.id,smoke_on and a.enabled)
    for a in sidecar.attachments:fx.set_enabled(a.id,wings_on and a.enabled)
    var stamp:int=Time.get_ticks_usec()
    fx.draw(behind,"behind_body",tick,ORIGIN,ORIGIN.y)
    particles=fx.particles
    window_count=fx.active_windows
    if smoke_on:composite(out,behind)
    smoke_us=Time.get_ticks_usec()-stamp
    stamp=Time.get_ticks_usec()
    var parts:Array=prepared.parts.duplicate()
    parts.append_array(fx.attachments(tick))
    var root_x:float=Vector3(prepared.sockets.hips.position).x
    if not body_blit(out,parts,root_x,player_profile):return null
    if not other.is_empty():
        if not body_blit(out,other.parts,Vector3(other.sockets.hips.position).x,target_profile):return null
    body_us=Time.get_ticks_usec()-stamp
    stamp=Time.get_ticks_usec()
    fx.draw(front,"front_body",tick,ORIGIN,ORIGIN.y)
    particles+=fx.particles
    window_count+=fx.active_windows
    if smoke_on:composite(out,front)
    smoke_us+=Time.get_ticks_usec()-stamp
    stamp=Time.get_ticks_usec()
    last_ability=ability.duplicate(true)
    var geom:Dictionary=ability.get("geometry",{})
    if ability_on and not geom.is_empty() and float(geom.g)>=.025:
        hand.build_geometry(geom,ORIGIN)
        # Original native Aura 003 fist geometry + compositor. Empty body mask
        # intentionally disables the old cloak: it must not silhouette wings.
        var mask:=PackedByteArray([0,0,0,0])
        var config:=PackedFloat64Array([W,H,SCALE,1,1,0,0,ORIGIN.y,root_x+ORIGIN.x,geom.facing,tick,0.,2.3,0.])
        var rendered:Array=aura.render(out.get_data(),mask,hand.seed.color,hand.detail.color,config)
        if rendered.size()!=3:last_error="native aura";return null
        out=Image.create_from_data(W*SCALE,H*SCALE,false,Image.FORMAT_RGBA8,rendered[0])
    render_us=Time.get_ticks_usec()-start
    fist_us=Time.get_ticks_usec()-stamp
    return out
func render_world(w)->Image:
    var stamp:int=Time.get_ticks_usec()
    var p:Dictionary=bridge.combat(w,0,player_profile)
    var q:Dictionary=bridge.combat(w,1,target_profile)
    bridge_us=Time.get_ticks_usec()-stamp
    if p.is_empty() or q.is_empty():last_error="combat bridge";return null
    return render(p,w.tick,q,Bridge.ability_frame(w,0,p.sockets))
