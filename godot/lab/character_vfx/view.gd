extends RefCounted
const Bridge=preload("bridge.gd")
const Runtime=preload("runtime.gd")
const Profile=preload("res://lab/character_lab/profile.gd")
const FxProfile=preload("profile.gd")
const Wings=preload("wings.gd")
const Painter=preload("res://addons/pixelfx/native/painter.gd")
const Hand=preload("res://lab/aura_study_003/hand.gd")
var W:int=264
var H:int=120
var SCALE:int=3
var ORIGIN:Vector2=Vector2(132,100)
var CW:int=330
var CH:int=360
var raster
var aura
var hand=Hand.new()
var bridge=Bridge.new()
var fx=Runtime.new()
var fx_secondary=Runtime.new()
var behind=Painter.new(W,H)
var front=Painter.new(W,H)
var player_profile:Dictionary={}
var target_profile:Dictionary={}
var sidecar:Dictionary={}
var ability_on:bool=true
var smoke_on:bool=true
var wings_on:bool=true
var secondary_smoke_on:bool=true
var secondary_wings_on:bool=true
var secondary_ability_on:bool=true
var ready:bool=false
var ability_frames:Array=[{},{}]
var fighter_frames:Array=[{},{}]
var fighter_images:Array=[{},{}]
var world_tick:int=-1
var decorated:bool=false
var render_us:int=0
var bridge_us:int=0
var body_us:int=0
var native_raster_us:int=0
var raster_wall_us:int=0
var crop_us:int=0
var attachment_us:int=0
var cache_hits:int=0
var cache_misses:int=0
var native_body_pixels:int=0
var native_sample_tests:int=0
var native_buffer_growths:int=0
var crop_area_pixels:int=0
var fighter_body_us:Array=[0,0]
var fighter_native_raster_us:Array=[0,0]
var fighter_raster_wall_us:Array=[0,0]
var fighter_crop_us:Array=[0,0]
var fighter_attachment_us:Array=[0,0]
var fighter_native_body_pixels:Array=[0,0]
var fighter_native_sample_tests:Array=[0,0]
var fighter_native_buffer_growths:Array=[0,0]
var fighter_crop_area_pixels:Array=[0,0]
var fighter_cache_hits:Array=[0,0]
var fighter_cache_misses:Array=[0,0]
var fighter_raster_calls:Array=[0,0]
var fighter_smear_frames:Array=[0,0]
var smoke_us:int=0
var smoke_draw_us:int=0
var smoke_composer_us:int=0
var smoke_runtime_overhead_us:int=0
var smoke_composite_us:int=0
var smoke_history_sample_calls:int=0
var composite_bytes_us:int=0
var composite_image_us:int=0
var composite_crop_us:int=0
var composite_resize_us:int=0
var composite_blend_us:int=0
var composite_pixels:int=0
var fist_us:int=0
var crop_raster:bool=true
var particles:int=0
var window_count:int=0
var last_parts:int=0
var last_error:String=""
var last_ability:Dictionary={}
# Only schema 2 requests additive compositing. The legacy color path never
# reads the light buffer or changes its historical output.
var native_light_compositor_enabled:bool=true
var light_native_used:bool=false
var light_compositor:Object
func _init()->void:
    if ClassDB.class_exists("PixelFXBodyRaster"):raster=ClassDB.instantiate("PixelFXBodyRaster")
    if ClassDB.class_exists("PixelFXAuraRaster"):aura=ClassDB.instantiate("PixelFXAuraRaster")
    behind.track_bounds=true
    front.track_bounds=true
    hand.seed=Painter.new(W,H)
    hand.detail=Painter.new(W,H)
func configure_camera(camera_mid:float,density:int=3,canvas_height:int=360,floor_px:int=300)->void:
    var next_scale:int=clampi(density,1,3)
    var next_width:int=792/next_scale
    var next_height:int=canvas_height/next_scale
    if next_scale!=SCALE or next_width!=W or next_height!=H:
        SCALE=next_scale
        W=next_width
        H=next_height
        behind=Painter.new(W,H)
        front=Painter.new(W,H)
        behind.track_bounds=true
        front.track_bounds=true
        hand.seed=Painter.new(W,H)
        hand.detail=Painter.new(W,H)
        hand.impact=Painter.new(W,H)
    CW=110*SCALE
    CH=canvas_height
    ORIGIN=Vector2(396./SCALE-camera_mid,float(floor_px)/SCALE)
func setup()->bool:
    ready=false
    player_profile=Profile.load_profile("res://lab/character_lab/profiles/control.json")
    target_profile=player_profile.duplicate(true)
    if player_profile.is_empty():return false
    target_profile.palette[1]=[0xffd1ac91,0xff987b62,0xff67503f,0xff423327]
    sidecar=FxProfile.load_profile("res://lab/character_vfx/profiles/control_fx.json")
    ready=raster!=null and aura!=null and fx.configure(sidecar,player_profile.id) and fx_secondary.configure(sidecar,target_profile.id)
    if ready:
        # Enable the parity-verified native tessellator only for this
        # Character VFX bridge instance; other SpatialBody callers keep the
        # reference GDScript path by default.
        bridge.body.spatial.native_spatial_loft_enabled=true
        reset()
    return ready
# Transactional selection on the existing view: invalid profiles cannot
# replace either actor, clear history, or change presentation toggles.
func configure_sidecar(profile:Dictionary)->bool:
    if not ready or not FxProfile.problem(profile).is_empty():return false
    if profile.character_profile_id!=player_profile.id or profile.character_profile_id!=target_profile.id:return false
    var primary=Runtime.new()
    var secondary=Runtime.new()
    if not primary.configure(profile,player_profile.id) or not secondary.configure(profile,target_profile.id):return false
    fx=primary
    fx_secondary=secondary
    sidecar=profile.duplicate(true)
    reset()
    return true

func reset()->void:
    fx.reset()
    fx_secondary.reset()
    bridge.reset()
    last_ability={}
    ability_frames=[{},{}]
    fighter_frames=[{},{}]
    fighter_images=[{},{}]
    world_tick=-1
    decorated=false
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
                var at:Vector2
                if vertex is Vector3:
                    at=Vector2(vertex.x,vertex.y)
                else:
                    at=Vector2(float(vertex[0]),float(vertex[1]))
                lo=lo.min(at)
                hi=hi.max(at)
        elif p.type=="spatial_loft":
            var a_value:Variant=p.get("a",null)
            var b_value:Variant=p.get("b",null)
            var basis:Array=p.get("basis",[])
            var sections:Array=p.get("sections",[])
            var ring_count:int=int(p.get("count",0))
            var a_is_vector:bool=a_value is Vector3
            var b_is_vector:bool=b_value is Vector3
            var a_is_array:bool=a_value is Array and a_value.size()==3
            var b_is_array:bool=b_value is Array and b_value.size()==3
            if (not a_is_vector and not a_is_array) or (not b_is_vector and not b_is_array) or \
                basis.size()!=9 or sections.size()<2 or sections.size()>24 or ring_count<2 or ring_count>24:
                return Rect2i(0,0,int(cfg.width),int(cfg.height))
            var loft_a:Vector3=a_value if a_is_vector else Vector3(float(a_value[0]),float(a_value[1]),float(a_value[2]))
            var loft_b:Vector3=b_value if b_is_vector else Vector3(float(b_value[0]),float(b_value[1]),float(b_value[2]))
            var loft_d:Vector3=loft_b-loft_a
            if not loft_a.is_finite() or not loft_b.is_finite() or loft_d.length_squared()<=.000001:
                return Rect2i(0,0,int(cfg.width),int(cfg.height))
            var axis:Vector3=loft_d.normalized()
            var frame_x:=Vector3(float(basis[0]),float(basis[3]),float(basis[6]))
            var frame_y:=Vector3(float(basis[1]),float(basis[4]),float(basis[7]))
            var frame_z:=Vector3(float(basis[2]),float(basis[5]),float(basis[8]))
            if not frame_x.is_finite() or not frame_y.is_finite() or not frame_z.is_finite() or \
                absf(frame_x.length_squared()-1.)>1e-5 or absf(frame_y.length_squared()-1.)>1e-5 or \
                absf(frame_z.length_squared()-1.)>1e-5 or absf(frame_x.dot(frame_y))>1e-5 or \
                absf(frame_x.dot(frame_z))>1e-5 or absf(frame_y.dot(frame_z))>1e-5:
                return Rect2i(0,0,int(cfg.width),int(cfg.height))
            var front:Vector3=frame_z-axis*axis.dot(frame_z)
            if front.length_squared()<.000001:front=frame_x-axis*axis.dot(frame_x)
            front=front.normalized()
            var right:Vector3=front.cross(axis).normalized()
            front=axis.cross(right)
            if right.length_squared()<.000001 or front.length_squared()<.000001:
                return Rect2i(0,0,int(cfg.width),int(cfg.height))
            var ring_total:int=mini(ring_count,sections.size())
            var loft_lo:=Vector2(INF,INF)
            var loft_hi:=Vector2(-INF,-INF)
            for i in ring_total:
                var row:Array=sections[roundi(float(i)*float(sections.size()-1)/float(ring_total-1))]
                if row.size()!=5:return Rect2i(0,0,int(cfg.width),int(cfg.height))
                var t:float=float(row[0])
                var width:float=maxf(float(row[1]),float(row[2]))
                var depth:float=float(row[3])
                if not is_finite(t) or not is_finite(width) or not is_finite(depth) or \
                    t< -2. or t>3. or width<=0. or width>512. or depth<=0. or depth>512.:
                    return Rect2i(0,0,int(cfg.width),int(cfg.height))
                var center:Vector3=loft_a+loft_d*t
                var extent:=Vector2(absf(right.x)*width+absf(front.x)*depth,
                    absf(right.y)*width+absf(front.y)*depth)+Vector2.ONE*.0001
                loft_lo=loft_lo.min(Vector2(center.x,center.y)-extent)
                loft_hi=loft_hi.max(Vector2(center.x,center.y)+extent)
            if not loft_lo.is_finite() or not loft_hi.is_finite():
                return Rect2i(0,0,int(cfg.width),int(cfg.height))
            lo=lo.min(loft_lo)
            hi=hi.max(loft_hi)
        elif p.type=="ellipsoid":
            var at:=Vector2(float(p.center[0]),float(p.center[1]))
            var rad:float=maxf(float(p.radii[0]),maxf(float(p.radii[1]),float(p.radii[2])))
            lo=lo.min(at-Vector2.ONE*rad)
            hi=hi.max(at+Vector2.ONE*rad)
        else:return Rect2i(0,0,int(cfg.width),int(cfg.height))
    if not lo.is_finite() or not hi.is_finite():return Rect2i(0,0,int(cfg.width),int(cfg.height))
    var origin:=Vector2(float(cfg.origin[0]),float(cfg.origin[1]))
    var a:Vector2=lo*float(cfg.density)+origin-Vector2.ONE*4.
    var b:Vector2=hi*float(cfg.density)+origin+Vector2.ONE*4.
    var start:=Vector2i(floori(a.x),floori(a.y))
    var end:=Vector2i(ceili(b.x),ceili(b.y))
    return Rect2i(start,end-start).intersection(Rect2i(0,0,int(cfg.width),int(cfg.height)))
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
    light_native_used=false
    var modern:bool=int(sidecar.get("schema",1))==2
    composite_color(out,painter,modern)
    if modern:composite_light(out,painter)

func composite_color(out:Image,painter,modern:bool)->void:
    var bounds:Rect2i=Rect2i(0,0,W,H)
    if not modern and painter.track_bounds:
        bounds=painter.content_bounds()
        if not bounds.has_area():return
    var stamp:int=Time.get_ticks_usec()
    var bytes:PackedByteArray=painter.rgba_bytes()
    composite_bytes_us+=Time.get_ticks_usec()-stamp
    stamp=Time.get_ticks_usec()
    var im:=Image.create_from_data(W,H,false,Image.FORMAT_RGBA8,bytes)
    composite_image_us+=Time.get_ticks_usec()-stamp
    stamp=Time.get_ticks_usec()
    if modern:
        # Direct native lightning writes do not maintain tracked bounds.
        # Actual alpha coverage is authoritative for modern color layers.
        bounds=im.get_used_rect()
        if not bounds.has_area():return
    var cropped:Image=im.get_region(bounds)
    composite_crop_us+=Time.get_ticks_usec()-stamp
    stamp=Time.get_ticks_usec()
    var scaled_size:Vector2i=bounds.size*SCALE
    cropped.resize(scaled_size.x,scaled_size.y,Image.INTERPOLATE_NEAREST)
    composite_resize_us+=Time.get_ticks_usec()-stamp
    stamp=Time.get_ticks_usec()
    out.blend_rect(cropped,Rect2i(Vector2i.ZERO,scaled_size),bounds.position*SCALE)
    composite_blend_us+=Time.get_ticks_usec()-stamp
    composite_pixels+=scaled_size.x*scaled_size.y

# Match the established Aura compositor: saturated RGB addition, and opaque
# alpha only on a pixel receiving nonzero RGB light. Independent of color
# bounds, including light-only pixels outside the color silhouette.
func composite_light(out:Image,painter)->void:
    if painter.light.count(0)==painter.light.size():return
    if out.get_format()!=Image.FORMAT_RGBA8 or out.get_size()!=Vector2i(W*SCALE,H*SCALE):return
    var pixels:PackedByteArray=out.get_data()
    if native_light_compositor_enabled:
        if light_compositor==null and ClassDB.class_exists("PixelFXRaster"):
            light_compositor=ClassDB.instantiate("PixelFXRaster")
        if light_compositor!=null and light_compositor.has_method("add_light_scaled"):
            var composed:PackedByteArray=light_compositor.add_light_scaled(pixels,painter.light,W,H,SCALE)
            if composed.size()==pixels.size():
                out.set_data(W*SCALE,H*SCALE,false,Image.FORMAT_RGBA8,composed)
                light_native_used=true
                return
    var width:int=W*SCALE
    for index in painter.light.size():
        var value:int=painter.light[index]
        var red:int=value&255
        var green:int=(value>>8)&255
        var blue:int=(value>>16)&255
        if red+green+blue==0:continue
        var x:int=index%W
        var y:int=floori(float(index)/float(W))
        for dy in SCALE:
            for dx in SCALE:
                var at:int=((y*SCALE+dy)*width+x*SCALE+dx)*4
                pixels[at]=mini(255,int(pixels[at])+red)
                pixels[at+1]=mini(255,int(pixels[at+1])+green)
                pixels[at+2]=mini(255,int(pixels[at+2])+blue)
                pixels[at+3]=255
    out.set_data(W*SCALE,H*SCALE,false,Image.FORMAT_RGBA8,pixels)

## Shared UnifiedView seam: the caller owns world stepping, camera, background,
## output image and combat FX. All geometry/sockets here are world-space.
## Call after camera(), before the body loop, then draw_pass behind, raster
## each fighter into the existing canvas, and draw_pass front. No second world
## or composite background is created. When decorate=false only geometry runs.
func begin_world(w,camera_mid:float,density:int,canvas_height:int,floor_px:int,decorate:bool=true,pose_overrides:Array=[])->bool:
    last_error=""
    world_tick=-1
    if not ready:
        last_error="character presentation not configured"
        return false
    configure_camera(camera_mid,density,canvas_height,floor_px)
    bridge.reset_metrics()
    var stamp:int=Time.get_ticks_usec()
    var override_a:Dictionary=pose_overrides[0] if pose_overrides.size()>0 and typeof(pose_overrides[0])==TYPE_DICTIONARY else {}
    var override_b:Dictionary=pose_overrides[1] if pose_overrides.size()>1 and typeof(pose_overrides[1])==TYPE_DICTIONARY else {}
    fighter_frames=[bridge.combat(w,0,player_profile,override_a),bridge.combat(w,1,target_profile,override_b)]
    bridge_us=Time.get_ticks_usec()-stamp
    if fighter_frames[0].is_empty() or fighter_frames[1].is_empty():
        last_error="combat bridge"
        return false
    world_tick=w.tick
    ability_frames=[Bridge.ability_frame(w,0,fighter_frames[0].sockets),Bridge.ability_frame(w,1,fighter_frames[1].sockets)]
    last_ability=ability_frames[0]
    particles=0
    window_count=0
    last_parts=0
    body_us=0
    native_raster_us=0
    raster_wall_us=0
    crop_us=0
    attachment_us=0
    cache_hits=0
    cache_misses=0
    native_body_pixels=0
    native_sample_tests=0
    native_buffer_growths=0
    crop_area_pixels=0
    for slot in 2:
        fighter_body_us[slot]=0
        fighter_native_raster_us[slot]=0
        fighter_raster_wall_us[slot]=0
        fighter_crop_us[slot]=0
        fighter_attachment_us[slot]=0
        fighter_native_body_pixels[slot]=0
        fighter_native_sample_tests[slot]=0
        fighter_native_buffer_growths[slot]=0
        fighter_crop_area_pixels[slot]=0
        fighter_cache_hits[slot]=0
        fighter_cache_misses[slot]=0
        fighter_raster_calls[slot]=0
        fighter_smear_frames[slot]=0
    smoke_us=0
    smoke_draw_us=0
    smoke_composer_us=0
    smoke_runtime_overhead_us=0
    smoke_composite_us=0
    smoke_history_sample_calls=0
    composite_bytes_us=0
    composite_image_us=0
    composite_crop_us=0
    composite_resize_us=0
    composite_blend_us=0
    composite_pixels=0
    if decorated and not decorate:
        fx.reset()
        fx_secondary.reset()
    decorated=decorate
    if decorated:
        for i in 2:
            var runtime=fx if i==0 else fx_secondary
            runtime.record(world_tick,fighter_frames[i].sockets)
            for a in sidecar.ambient:runtime.set_enabled(a.id,(smoke_on if i==0 else secondary_smoke_on) and a.enabled)
            for a in sidecar.attachments:runtime.set_enabled(a.id,(wings_on if i==0 else secondary_wings_on) and a.enabled)
    return true

func mark_smear(slot:int)->void:
    if slot>=0 and slot<2:fighter_smear_frames[slot]+=1

func reset_render_path_counters()->void:
    for slot in 2:
        fighter_raster_calls[slot]=0
        fighter_smear_frames[slot]=0

## Composite only the selected transparent pass into the caller's canvas.
## The shared host draws body/attachments between these two passes.
func draw_pass(out:Image,pass_id:String)->void:
    if not decorated or world_tick<0 or not pass_id in ["behind_body","front_body"]:return
    var stamp:int=Time.get_ticks_usec()
    var painter=behind if pass_id=="behind_body" else front
    painter.clear()
    var windows:int=0
    for runtime in [fx,fx_secondary]:
        runtime.draw(painter,pass_id,world_tick,ORIGIN,ORIGIN.y)
        smoke_draw_us+=runtime.draw_us
        smoke_composer_us+=runtime.composer_us
        smoke_runtime_overhead_us+=maxi(0,runtime.draw_us-runtime.composer_us)
        smoke_history_sample_calls+=runtime.history_sample_calls
        particles+=runtime.particles
        windows+=runtime.active_windows
    window_count+=windows
    if windows>0:
        var composite_stamp:int=Time.get_ticks_usec()
        composite(out,painter)
        smoke_composite_us+=Time.get_ticks_usec()-composite_stamp
    smoke_us+=Time.get_ticks_usec()-stamp

## Return a clipped, transparent native image and its exact destination
## rectangle origin. The image is already world-facing (do NOT flip it or
## add the actor root/y a second time). The same image can be used by native
## Aura as a mask; when winged, the host should disable the body cloak.
func fighter_raster(slot:int,host_raster=null)->Dictionary:
    if slot<0 or slot>=2 or world_tick<0 or fighter_frames[slot].is_empty():return {}
    var stamp:int=Time.get_ticks_usec()
    fighter_raster_calls[slot]+=1
    var frame:Dictionary=fighter_frames[slot]
    var profile:Dictionary=player_profile if slot==0 else target_profile
    var parts:Array=frame.parts
    var winged:bool=false
    var attachment_stamp:int=Time.get_ticks_usec()
    if decorated:
        var runtime=fx if slot==0 else fx_secondary
        var attachments:Array=runtime.attachments(world_tick)
        if not attachments.is_empty():
            parts=parts.duplicate()
            parts.append_array(attachments)
            winged=true
    var attachment_elapsed:int=Time.get_ticks_usec()-attachment_stamp
    attachment_us+=attachment_elapsed
    fighter_attachment_us[slot]+=attachment_elapsed
    last_parts=maxi(last_parts,parts.size())
    if parts.size()>512:
        last_error="character primitive budget"
        cache_misses+=1
        fighter_cache_misses[slot]+=1
        var budget_elapsed:int=Time.get_ticks_usec()-stamp
        body_us+=budget_elapsed
        fighter_body_us[slot]+=budget_elapsed
        return {}
    var materials:Array=Profile.materials(profile)
    materials.append_array(Wings.PALETTES)
    var cfg:Dictionary={"width":W*SCALE,"height":H*SCALE,"origin":[roundi(ORIGIN.x*SCALE),roundi(ORIGIN.y*SCALE)],"density":float(SCALE),"ink":0xff101820,"outline":1,"light":[-.48,-.64,.6],"seams":false,"debug":false,"materials":materials}
    var renderer=host_raster if host_raster!=null else raster
    var image_key:Array=[cfg.width,cfg.height,cfg.origin,SCALE,world_tick if winged else -1,winged]
    var last:Dictionary=fighter_images[slot]
    if not last.is_empty() and is_same(last.frame,frame) and is_same(last.renderer,renderer) and last.key==image_key:
        cache_hits+=1
        fighter_cache_hits[slot]+=1
        var cache_elapsed:int=Time.get_ticks_usec()-stamp
        body_us+=cache_elapsed
        fighter_body_us[slot]+=cache_elapsed
        return last.result
    cache_misses+=1
    fighter_cache_misses[slot]+=1
    var crop_stamp:int=Time.get_ticks_usec()
    var bounds:Rect2i=crop_bounds(parts,cfg)
    var crop_elapsed:int=Time.get_ticks_usec()-crop_stamp
    crop_us+=crop_elapsed
    fighter_crop_us[slot]+=crop_elapsed
    if not bounds.has_area():
        var empty_elapsed:int=Time.get_ticks_usec()-stamp
        body_us+=empty_elapsed
        fighter_body_us[slot]+=empty_elapsed
        return {"image":Image.create(1,1,false,Image.FORMAT_RGBA8),"position":Vector2i.ZERO,"sockets":frame.sockets,"winged":winged}
    crop_area_pixels+=bounds.size.x*bounds.size.y
    fighter_crop_area_pixels[slot]+=bounds.size.x*bounds.size.y
    cfg.width=bounds.size.x
    cfg.height=bounds.size.y
    cfg.origin=[float(cfg.origin[0])-bounds.position.x,float(cfg.origin[1])-bounds.position.y]
    var raster_stamp:int=Time.get_ticks_usec()
    var q:Dictionary=renderer.render(cfg,parts)
    var raster_elapsed:int=Time.get_ticks_usec()-raster_stamp
    raster_wall_us+=raster_elapsed
    fighter_raster_wall_us[slot]+=raster_elapsed
    native_raster_us+=int(q.get("cpu_us",0))
    fighter_native_raster_us[slot]+=int(q.get("cpu_us",0))
    native_body_pixels+=int(q.get("body_pixels",0))
    fighter_native_body_pixels[slot]+=int(q.get("body_pixels",0))
    native_sample_tests+=int(q.get("sample_tests",0))
    fighter_native_sample_tests[slot]+=int(q.get("sample_tests",0))
    native_buffer_growths+=int(q.get("buffer_growths",0))
    fighter_native_buffer_growths[slot]+=int(q.get("buffer_growths",0))
    if not q.get("ok",false):
        last_error=str(q)
        var failed_elapsed:int=Time.get_ticks_usec()-stamp
        body_us+=failed_elapsed
        fighter_body_us[slot]+=failed_elapsed
        return {}
    var result:Dictionary={"image":image_of(q),"position":bounds.position,"sockets":frame.sockets,"winged":winged}
    fighter_images[slot]={"frame":frame,"renderer":renderer,"key":image_key,"result":result}
    var elapsed:int=Time.get_ticks_usec()-stamp
    body_us+=elapsed
    fighter_body_us[slot]+=elapsed
    return result

func render(prepared:Dictionary,tick:int,other:Dictionary={},ability:Dictionary={})->Image:
    var start:int=Time.get_ticks_usec()
    if prepared.is_empty():last_error="empty character bridge";return null
    var out:=Image.create(W*SCALE,H*SCALE,false,Image.FORMAT_RGBA8)
    out.fill(Color("#24313d"))
    out.fill_rect(Rect2i(0,int(ORIGIN.y*SCALE),W*SCALE,2),Color("#83949c"))
    out.fill_rect(Rect2i(0,int(ORIGIN.y*SCALE)+2,W*SCALE,H*SCALE-int(ORIGIN.y*SCALE)-2),Color("#19252f"))
    behind.clear()
    front.clear()
    body_us=0
    smoke_us=0
    smoke_draw_us=0
    smoke_composer_us=0
    smoke_runtime_overhead_us=0
    smoke_composite_us=0
    smoke_history_sample_calls=0
    composite_bytes_us=0
    composite_image_us=0
    composite_crop_us=0
    composite_resize_us=0
    composite_blend_us=0
    composite_pixels=0
    fist_us=0
    fx.record(tick,prepared.sockets)
    for a in sidecar.ambient:fx.set_enabled(a.id,smoke_on and a.enabled)
    for a in sidecar.attachments:fx.set_enabled(a.id,wings_on and a.enabled)
    var stamp:int=Time.get_ticks_usec()
    fx.draw(behind,"behind_body",tick,ORIGIN,ORIGIN.y)
    smoke_draw_us+=fx.draw_us
    smoke_composer_us+=fx.composer_us
    smoke_runtime_overhead_us+=maxi(0,fx.draw_us-fx.composer_us)
    smoke_history_sample_calls+=fx.history_sample_calls
    particles=fx.particles
    window_count=fx.active_windows
    if smoke_on:
        var composite_stamp:int=Time.get_ticks_usec()
        composite(out,behind)
        smoke_composite_us+=Time.get_ticks_usec()-composite_stamp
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
    smoke_draw_us+=fx.draw_us
    smoke_composer_us+=fx.composer_us
    smoke_runtime_overhead_us+=maxi(0,fx.draw_us-fx.composer_us)
    smoke_history_sample_calls+=fx.history_sample_calls
    particles+=fx.particles
    window_count+=fx.active_windows
    if smoke_on:
        var composite_stamp:int=Time.get_ticks_usec()
        composite(out,front)
        smoke_composite_us+=Time.get_ticks_usec()-composite_stamp
    smoke_us+=Time.get_ticks_usec()-stamp
    stamp=Time.get_ticks_usec()
    last_ability=ability.duplicate(true)
    var geom:Dictionary=ability.get("geometry",{})
    var impact_events:Array=ability.get("events",[])
    if ability_on:
        hand.build_geometry(geom,ORIGIN)
        hand.build_impact(impact_events,ORIGIN,tick-1)
    else:
        hand.build_geometry({},ORIGIN)
    if ability_on and (not geom.is_empty() or not impact_events.is_empty()):
        # Original native Aura 003 fist geometry + compositor. Empty body mask
        # intentionally disables the old cloak: it must not silhouette wings.
        var mask:=PackedByteArray([0,0,0,0])
        var face:float=float(geom.get("facing",ability.get("facing",1.)))
        var config:=PackedFloat64Array([W,H,SCALE,1,1,0,0,ORIGIN.y,root_x+ORIGIN.x,face,tick,0.,2.3,0.])
        var rendered:Array
        if aura.has_method("render_with_impact"):
            rendered=aura.render_with_impact(out.get_data(),mask,hand.seed.color,hand.detail.color,hand.impact.color,config)
        else:
            last_error="native aura impact API unavailable"
            return null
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
