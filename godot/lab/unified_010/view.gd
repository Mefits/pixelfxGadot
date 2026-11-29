extends RefCounted
const Studio=preload("res://lab/hybrid_studio.gd")
const Body=preload("res://lab/body_ankle_069.gd")
const Depth=preload("res://lab/arm_depth_090.gd")
const Hand=preload("res://lab/aura_study_003/hand.gd")
const Aura=preload("res://lab/aura_study_001/aura.gd")
const Painter=preload("res://addons/pixelfx/native/painter.gd")
const Composite=preload("res://addons/pixelfx/native/image_composite.gd")
const Profiles=preload("res://lab/ability_study_001/profiles.gd")
const Drive=preload("res://lab/motion_stylization/acceleration_signal.gd")
const Shape=preload("res://lab/motion_stylization/directional_shape.gd")
const CharacterView=preload("res://lab/character_vfx/view.gd")
const CharacterBridge=preload("res://lab/character_vfx/bridge.gd")
const Presenter=preload("res://lab/aura_study_003/presentation.gd")
const SCALE:int=3
const WIDTH:int=792
const HEIGHT:int=360
const FLOOR:int=300
# Native raster at either 3 or 2 pixels/unit. The canvas stays fixed
# within a recording; the wider view fits the original v21 jump arcs.
var extended:bool=false
var density:int=3
var canvas_height:int=HEIGHT
var floor_px:int=FLOOR
var art_width:int=Aura.WIDTH
var art_height:int=Aura.HEIGHT
var body=Body.new(2)
var render_rigs:Array=[Body.make_rig(),Body.make_rig()]
var drives:Array=[Drive.new(),Drive.new()]
var shapes:Array=[Shape.new(),Shape.new()]
var stylized:bool=false
var smear_count:int=0
var raster
var native_aura
var hands:Array=[Hand.new(),Hand.new()]
var ink=Painter.new(Aura.WIDTH,Aura.HEIGHT)
var enabled:bool=true
var character_view=CharacterView.new()
var character_ready:bool=false
var character_enabled:bool=false
var character_decorate:bool=true
var character_active:bool=false
var presenter=Presenter.new()
var composer_fist_enabled:bool=false
var ability_vfx_enabled:bool=true
var ability_reaction_enabled:bool=true
var last_presentation_tick:int=-1
var transparent_stage:bool=false
var body_us:int=0
var fx_us:int=0
var aura_us:int=0
var camera_mid:float=0.
var camera_initialized:bool=false
var camera_zoomed:bool=false
# Only the last immutable spatial body image per slot is retained. Dynamic
# transition meshes are mutable and always take the uncached native path.
var _spatial_images:Array=[{},{}]

func _init():
    if ClassDB.class_exists("PixelFXBodyRaster"):raster=ClassDB.instantiate("PixelFXBodyRaster")
    if ClassDB.class_exists("PixelFXAuraRaster"):native_aura=ClassDB.instantiate("PixelFXAuraRaster")

func reset()->void:
    _spatial_images=[{},{}]
    if character_ready:character_view.reset()
    presenter.reset()
    ability_vfx_enabled=true
    ability_reaction_enabled=true
    last_presentation_tick=-1
    character_active=false
    camera_mid=0.
    camera_initialized=false
    camera_zoomed=false
    for d in drives:
        d.reset()
        d.onset_level=.35
    smear_count=0

func update_presentation(w)->void:
    # Keep Aura/ability raster density aligned with the same dynamic camera
    # zoom and floor used by the Unified Character renderer.
    presenter.configure_canvas(art_width,art_height,density,float(floor_px)/float(density))
    presenter.update(w,ability_reaction_enabled)
    last_presentation_tick=int(w.tick)

func save_presentation()->PackedByteArray:
    var drive_state:Array=[]
    for drive in drives:
        drive_state.append({
            "tick":drive.tick,"key":drive.key,"anchor":drive.anchor,"phase":drive.phase,
            "prior":drive.prior,"prior_world":drive.prior_world,"velocity":drive.velocity,
            "acceleration":drive.acceleration,"score":drive.score,"strength":drive.strength,
            "sensitivity":drive.sensitivity,"onset_level":drive.onset_level,
            "onset_tick":drive.onset_tick,"onset_world":drive.onset_world,
            "path":drive.path.duplicate(),"direction":drive.direction,"displacement":drive.displacement
        })
    return var_to_bytes({
        "version":5,"vfx_enabled":ability_vfx_enabled,"reaction_enabled":ability_reaction_enabled,
        "presenter":presenter.save(),"drives":drive_state,
        "camera_mid":camera_mid,"camera_initialized":camera_initialized,"camera_zoomed":camera_zoomed,
        "extended":extended,"enabled":enabled,"character_enabled":character_enabled,
        "character_decorate":character_decorate,"stylized":stylized,"transparent_stage":transparent_stage,
        "density":density,"canvas_height":canvas_height,"floor_px":floor_px,
        "art_width":art_width,"art_height":art_height
    })

func restore_presentation(bytes:PackedByteArray)->bool:
    var value=bytes_to_var(bytes)
    if typeof(value)!=TYPE_DICTIONARY:return false
    var state:Dictionary=value
    if int(state.get("version",-1))!=5:return false
    if not presenter.restore(state.get("presenter",PackedByteArray())):return false
    ability_vfx_enabled=bool(state.get("vfx_enabled",true))
    ability_reaction_enabled=bool(state.get("reaction_enabled",true))
    var drive_state:Array=state.get("drives",[])
    if drive_state.size()!=drives.size():return false
    for i in drives.size():
        var d:Dictionary=drive_state[i]
        var drive=drives[i]
        drive.tick=int(d.get("tick",-1))
        drive.key=str(d.get("key",""))
        drive.anchor=str(d.get("anchor",""))
        drive.phase=bool(d.get("phase",false))
        drive.prior=d.get("prior",Vector2.ZERO)
        drive.prior_world=d.get("prior_world",Vector2.ZERO)
        drive.velocity=d.get("velocity",Vector2.ZERO)
        drive.acceleration=float(d.get("acceleration",0.0))
        drive.score=float(d.get("score",0.0))
        drive.strength=float(d.get("strength",1.0))
        drive.sensitivity=float(d.get("sensitivity",1.0))
        drive.onset_level=float(d.get("onset_level",.35))
        drive.onset_tick=int(d.get("onset_tick",-1))
        drive.onset_world=d.get("onset_world",Vector2.ZERO)
        drive.path=d.get("path",PackedVector2Array())
        drive.direction=d.get("direction",Vector2.RIGHT)
        drive.displacement=d.get("displacement",Vector2.ZERO)
    camera_mid=float(state.get("camera_mid",camera_mid))
    camera_initialized=bool(state.get("camera_initialized",camera_initialized))
    camera_zoomed=bool(state.get("camera_zoomed",camera_zoomed))
    extended=bool(state.get("extended",extended))
    enabled=bool(state.get("enabled",enabled))
    character_enabled=bool(state.get("character_enabled",character_enabled))
    character_decorate=bool(state.get("character_decorate",character_decorate))
    stylized=bool(state.get("stylized",stylized))
    transparent_stage=bool(state.get("transparent_stage",transparent_stage))
    density=int(state.get("density",density))
    canvas_height=int(state.get("canvas_height",canvas_height))
    floor_px=int(state.get("floor_px",floor_px))
    _set_art_size(int(state.get("art_width",art_width)),int(state.get("art_height",art_height)))
    presenter.configure_canvas(art_width,art_height,density,float(floor_px)/float(density))
    last_presentation_tick=presenter.last_tick
    return true

func _set_art_size(width:int,height:int)->void:
    if width==art_width and height==art_height:return
    art_width=width
    art_height=height
    ink=Painter.new(art_width,art_height)
    for hand in hands:
        hand.seed=Painter.new(art_width,art_height)
        hand.detail=Painter.new(art_width,art_height)
        hand.impact=Painter.new(art_width,art_height)

func reaction_phase(slot:int)->String:
    return presenter.reaction_phase(slot)

func update_motion_fx(w)->void:
    for i in 2:
        var p=w.players[i]
        var action:String=w.actors[i].action
        var limb:String=""
        var allowed:bool=false
        if w.bank.has(action) and w.presentation_phase(i)=="NORMAL" and not (w.has_method("spatial_active") and w.spatial_active(i)):
            var marks:Dictionary=w.bank[action].markers
            for k in marks:
                for marker in marks[k]:
                    var anchor:String=marker.get("anchor","")
                    if marker.get("kind","")!="strike" or not (anchor.begins_with("hand_") or anchor.begins_with("foot_")):continue
                    if p.age>0 and p.age-1<int(k) and w.freeze==0:
                        limb=anchor
                        allowed=true
                        break
                if allowed:break
        var local:Vector2=p.rig.point(limb) if allowed else Vector2.ZERO
        var world:Vector2=w.tip(i,limb) if allowed else Vector2.ZERO
        drives[i].sample(w.tick,action+":"+str(p.serial) if allowed else "",limb,allowed,local,world)

func offset()->Vector2:
    return Vector2(float(WIDTH)/2./density-camera_mid,float(floor_px)/density)

func render_fighter_aura(out:Image,w,slot:int,body_image:Image,body_pos:Vector2i,winged:bool,include_impact:bool=true)->Image:
    if not enabled:return out
    var ability:Dictionary=character_view.ability_frames[slot] if character_active and slot<character_view.ability_frames.size() else CharacterBridge.ability_frame(w,slot,{})
    var geometry:Dictionary=ability.get("geometry",{})
    var impact_events:Array=ability.get("events",[])
    var hand=hands[slot]
    hand.build_geometry(geometry,offset(),not include_impact)
    # Combat records the event at the pre-increment tick; the first presented
    # frame is therefore world.tick - 1. Keep the six-tick Aura cue deterministic.
    if include_impact:hand.build_impact(impact_events,offset(),w.tick-1)
    if hand.growth<.025 and (not include_impact or impact_events.is_empty()):return out
    var has_body_aura:bool=hand.growth>=.025 and not winged
    var mask:PackedByteArray=body_image.get_data() if has_body_aura else PackedByteArray([0,0,0,0])
    var mask_width:int=body_image.get_width() if has_body_aura else 1
    var mask_height:int=body_image.get_height() if has_body_aura else 1
    var hip:Vector2=w.point(slot,"hips")+offset()
    var cfg:=PackedFloat64Array([art_width,art_height,density,mask_width,mask_height,body_pos.x,body_pos.y,float(floor_px)/density,hip.x,float(ability.get("facing",w.facing(slot))),w.tick,0.,2.3,.085 if has_body_aura else 0.])
    if native_aura.has_method("render_frame"):
        var pixels:PackedByteArray=native_aura.render_frame(out.get_data(),mask,hand.seed.color,hand.detail.color,hand.impact.color,cfg)
        if pixels.size()!=WIDTH*canvas_height*4:return null
        return Image.create_from_data(WIDTH,canvas_height,false,Image.FORMAT_RGBA8,pixels)
    if native_aura.has_method("render_with_impact"):
        var rendered:Array=native_aura.render_with_impact(out.get_data(),mask,hand.seed.color,hand.detail.color,hand.impact.color,cfg)
        if rendered.size()!=3:return null
        return Image.create_from_data(WIDTH,canvas_height,false,Image.FORMAT_RGBA8,rendered[0])
    # Never silently discard the authoritative hit/block/parry layer.
    return null

func camera(w)->void:
    canvas_height=420 if extended else HEIGHT
    var separation:float=absf(w.root_x(1)-w.root_x(0))
    # Hysteresis prevents a one-frame zoom toggle near the threshold. At the
    # wider arena scale the native raster is rendered at half density, which
    # is the intended pixel-art camera zoom rather than a simulation change.
    if camera_zoomed:
        if separation<310.:camera_zoomed=false
    elif separation>350.:
        camera_zoomed=true
    density=(1 if camera_zoomed else 2) if extended else 3
    floor_px=canvas_height-24 if extended else FLOOR
    floor_px=(floor_px/density)*density
    var aw:int=WIDTH/density
    var ah:int=canvas_height/density
    _set_art_size(aw,ah)
    presenter.configure_canvas(aw,ah,density,float(floor_px)/float(density))
    var target_mid:float=(w.root_x(0)+w.root_x(1))*.5
    if not camera_initialized:
        camera_mid=target_mid
        camera_initialized=true
    else:
        camera_mid=lerpf(camera_mid,target_mid,.18)

func spatial_color(parts:Array,slot:int)->Array:
    if slot==0:return parts
    # Copy only the changed primitive headers. Their nested coordinates
    # remain immutable; no recolor can leak to the other fighter or clip.
    var colored:Array=parts.duplicate()
    for k in colored.size():
        var part:Dictionary=colored[k]
        if part.material_id==1:
            var replacement:Dictionary=part.duplicate()
            replacement.material_id=3
            colored[k]=replacement
    return colored

func native_image(config:Dictionary,parts:Array,slot:int)->Image:
    var q:Dictionary=raster.render(config,parts)
    if not q.get("ok",false):return null
    var im:=Image.create_from_data(q.width,q.height,false,Image.FORMAT_RGBA8,q.rgba)
    if slot==1:im.flip_x()
    return im

func spatial_image(config:Dictionary,parts:Array,slot:int)->Image:
    var immutable:bool=parts.is_read_only()
    var last:Dictionary=_spatial_images[slot]
    if immutable and not last.is_empty() and last.density==density and is_same(last.parts,parts):
        return last.image
    var im:Image=native_image(config,spatial_color(parts,slot),slot)
    _spatial_images[slot]={"density":density,"parts":parts,"image":im} if immutable and im!=null else {}
    return im

# A cleared RGBA overlay is all zero. The native body/background canvas
# is opaque, so blending that transparent image is an exact no-op.
func composite_ink(out:Image,drew:bool)->void:
    if not drew:return
    var rgb:=Image.create_from_data(art_width,art_height,false,Image.FORMAT_RGBA8,ink.rgba_bytes())
    Composite.blend_scaled(out,rgb,density)

func render(w,update_camera:bool=true)->Image:
    if character_view!=null:character_view.reset_render_path_counters()
    if raster==null or native_aura==null:return null
    for hand in hands:hand.impact_events_drawn=0
    update_motion_fx(w)
    var start:int=Time.get_ticks_usec()
    if update_camera:camera(w)
    update_presentation(w)
    var pose_overrides:Array=[{},{}]
    for i in 2:
        var reaction:Dictionary=presenter.reaction_for(w,i,w.players[i].final_pose)
        if not reaction.is_empty():pose_overrides[i]=reaction.pose
    var out:=Image.create(WIDTH,canvas_height,false,Image.FORMAT_RGBA8)
    if not transparent_stage:
        out.fill(Color("#24313d"))
        out.fill_rect(Rect2i(0,floor_px,WIDTH,2),Color("#83949c"))
        out.fill_rect(Rect2i(0,floor_px+2,WIDTH,canvas_height-floor_px-2),Color("#19252f"))
    character_active=false
    if character_enabled:
        if not character_ready:character_ready=character_view.setup()
        if not character_ready:return null
        character_active=character_view.begin_world(w,camera_mid,density,canvas_height,floor_px,enabled and character_decorate,pose_overrides)
        if not character_active:return null
        character_view.draw_pass(out,"behind_body")
    var aura_total_us:int=0
    for i in 2:
        # The same Combat state, camera and Aura compositor own both paths.
        # Preserve the established smear geometry on its specific authored frames.
        var use_smear:bool=enabled and stylized and drives[i].phase and drives[i].onset_tick>=0 and drives[i].score>.005 and w.presentation_phase(i)=="NORMAL" and not w.spatial_active(i) and not w.uses_down_geometry(i)
        if character_active and not use_smear:
            var rendered:Dictionary=character_view.fighter_raster(i,raster)
            if rendered.is_empty():return null
            var character_image:Image=rendered.image
            var character_pos:Vector2i=rendered.position
            out.blend_rect(character_image,Rect2i(Vector2i.ZERO,character_image.get_size()),character_pos)
            if enabled:
                var aura_start:int=Time.get_ticks_usec()
                var aura_image:Image=render_fighter_aura(out,w,i,character_image,character_pos,bool(rendered.get("winged",false)),not ability_vfx_enabled or not composer_fist_enabled)
                if aura_image==null:return null
                out=aura_image
                aura_total_us+=Time.get_ticks_usec()-aura_start
        else:
            if character_active and use_smear:character_view.mark_smear(i)
            var p=w.players[i]
            var parts:Array
            var spatial:bool=w.has_method("spatial_active") and w.spatial_active(i)
            if spatial:
                parts=w.spatial_parts(i)
            elif w.uses_down_geometry(i):
                var pose:Dictionary=w.presentation_pose(i)
                var rr=render_rigs[i]
                rr.evaluate(pose)
                parts=body.make(rr.points,pose.angles,rr.rotations.head)
            else:
                var reaction:Dictionary=presenter.reaction_for(w,i,p.final_pose)
                if not reaction.is_empty():
                    var rr=reaction.rig
                    parts=body.make(rr.points,reaction.pose.angles,rr.rotations.head)
                else:
                    parts=body.make(p.rig.points,p.final_pose.angles,p.rig.rotations.head)
            if enabled and stylized and w.presentation_phase(i)=="NORMAL" and not spatial and not w.uses_down_geometry(i):
                parts=shapes[i].build(parts,drives[i],true,1.85)
                if shapes[i].changed:smear_count+=1
            if not spatial:
                Depth.apply(parts,p.style)
                for k in [0,2,3,8,9]:parts[k].material_id=1 if i==0 else 3
                for k in [5,6,7,11,12,13,15,17]:parts[k].material_id=2
            var config:Dictionary=Studio.CFG.duplicate(true)
            var x_origin:int=90 if spatial else 80
            var y_origin:int=120 if spatial else 73
            config.width=x_origin*2*density
            config.height=(y_origin+17)*density
            config.origin=[x_origin*density,y_origin*density]
            config.density=density
            config.outline=density
            var im:Image
            if spatial:
                im=spatial_image(config,parts,i)
            else:
                _spatial_images[i]={}
                im=native_image(config,parts,i)
            if im==null:return null
            var ox:int=x_origin*density
            if i==1:ox=x_origin*density-1
            var pos:=Vector2i(roundi((w.root_x(i)+offset().x)*density)-ox,floor_px-y_origin*density+roundi(float(w.actors[i].y)*density))
            out.blend_rect(im,Rect2i(0,0,im.get_width(),im.get_height()),pos)
            if enabled:
                var aura_start:int=Time.get_ticks_usec()
                var aura_image:Image=render_fighter_aura(out,w,i,im,pos,false,not ability_vfx_enabled or not composer_fist_enabled)
                if aura_image==null:return null
                out=aura_image
                aura_total_us+=Time.get_ticks_usec()-aura_start
    if character_active:character_view.draw_pass(out,"front_body")
    body_us=Time.get_ticks_usec()-start-aura_total_us
    start=Time.get_ticks_usec()
    aura_us=aura_total_us
    if enabled:
        # Existing ability geometry, purely presentation. No second contact.
        ink.clear()
        var drew_ink:bool=false
        for e in w.entities:
            if e.spent:continue
            var p:Dictionary=Profiles.DATA[e.attack]
            var g:Dictionary=p.interaction
            var a:Vector2=w.tip(e.owner,p.motion.anchor)+offset()
            if e.detached:
                drew_ink=true
                a=Vector2(e.p)+offset()
                var tail:Vector2=a-Vector2(w.facing(e.owner)*10.,0.)
                ink.beam(tail.x,tail.y,a.x,a.y,4.,0xffff9b38)
                ink.circle(a.x,a.y,g.radius,0xffffbd65)
                ink.circle(a.x,a.y,g.radius*.55,0xfff8ffff)
            elif g.kind=="blade" and e.age>=g.first and e.age<=g.last:
                drew_ink=true
                var hand:Vector2=w.tip(e.owner,p.motion.anchor)
                var b:Vector2=w.blade_end(hand,w.point(e.owner,str(p.motion.anchor).replace("hand_","elbow_")),w.facing(e.owner),g.length)+offset()
                ink.beam(a.x,a.y,b.x,b.y,g.radius*2.,0xfff1a16b)
                ink.beam(a.x,a.y,b.x,b.y,maxf(1.,g.radius),0xfff6ffff)
            elif g.kind=="hand" and e.age>=g.first and e.age<=g.last:
                drew_ink=true
                ink.circle(a.x,a.y,g.radius,0xff67d5ff)
        # A short event-based impact accent. Not a persistent hitbox.
        for k in range(maxi(0,w.contacts.size()-8),w.contacts.size()):
            var ev:Dictionary=w.contacts[k]
            # Avatar-fist impacts are now rendered by Aura 003 above. Keep the
            # legacy accent only for other authored attacks to avoid doubling.
            if str(ev.get("attack",""))=="avatar_fist" or Profiles.has_action(str(ev.get("attack",""))):continue
            var age:int=w.tick-int(ev.tick)-1
            if ev.result not in ["hit","block","parry"] or age<0 or age>6:continue
            drew_ink=true
            var a:Vector2=Vector2(ev.point)+offset()
            var col:int=0xffe0f1ff if ev.result=="block" else 0xff78c7ff
            for j in 7:
                var b:Vector2=a+Vector2.from_angle(float(j)*TAU/7.)*(3.+age*1.6)
                ink.line(a.x,a.y,b.x,b.y,col,maxf(.1,1.-age/7.))
        composite_ink(out,drew_ink)
    if enabled and ability_vfx_enabled:
        var vfx_offset:Vector2=Vector2(float(WIDTH)*.5/float(density)-camera_mid,float(floor_px)/float(density))
        out=presenter.render_vfx(w,out,vfx_offset,composer_fist_enabled)
    fx_us=Time.get_ticks_usec()-start+aura_total_us
    return out
