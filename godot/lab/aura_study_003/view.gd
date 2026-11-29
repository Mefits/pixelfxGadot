extends "res://lab/aura_study_001/view.gd"
const Hand=preload("hand.gd")
const Presenter=preload("presentation.gd")
var hand_fx=Hand.new()
var presenter=Presenter.new()
var native_aura
var last_root_x:Array=[0.0,0.0]
var vx:Array=[0.0,0.0]
var primed:Array=[false,false]
var active_pixels:int=0
var active_pixels_by_slot:Array=[0,0]
var aura_render_count:int=0
var native_aura_us:int=0
var aura_geometry_us:int=0
var aura_probe_us:int=0
var aura_light_peak:int=0
var diagnostics_enabled:bool=false
var vfx_event_count:int=0
var vfx_enabled:bool=false
var reaction_enabled:bool=false
var reaction_us:int=0
var vfx_us:int=0
var pixel_fx_draw_us:int=0
var composite_us:int=0
var ability_update_us:int=0
var ability_vfx_us:int=0
var ability_tracks_rendered:int=0
var floor_clean:bool=true
var reaction_floor_gap:Array=[-1,-1]

func _init():
    super()
    if ClassDB.class_exists("PixelFXAuraRaster"):native_aura=ClassDB.instantiate("PixelFXAuraRaster")

func reset()->void:
    super.reset()
    primed=[false,false]
    last_root_x=[0.0,0.0]
    vx=[0.0,0.0]
    hand_fx.build_geometry({},Vector2.ZERO)
    presenter.reset()
    active_pixels=0
    active_pixels_by_slot=[0,0]
    aura_render_count=0
    native_aura_us=0
    aura_geometry_us=0
    aura_probe_us=0
    aura_light_peak=0
    diagnostics_enabled=false
    vfx_event_count=0
    reaction_us=0
    vfx_us=0
    pixel_fx_draw_us=0
    composite_us=0
    ability_update_us=0
    ability_vfx_us=0
    ability_tracks_rendered=0
    floor_clean=true

func save_presentation()->PackedByteArray:
    return var_to_bytes({"version":3,"mode":mode,"owner":owner,"vfx_enabled":vfx_enabled,"reaction_enabled":reaction_enabled,"primed":primed.duplicate(true),"last_root_x":last_root_x.duplicate(true),"vx":vx.duplicate(true),"presenter":presenter.save()})

func restore_presentation(bytes:PackedByteArray)->void:
    var data:Dictionary=bytes_to_var(bytes)
    assert(int(data.get("version",-1))==3)
    mode=int(data.mode)
    owner=int(data.owner)
    vfx_enabled=bool(data.vfx_enabled)
    reaction_enabled=bool(data.reaction_enabled)
    primed=data.primed.duplicate(true)
    last_root_x=data.last_root_x.duplicate(true)
    vx=data.vx.duplicate(true)
    presenter.restore(data.presenter)

func reaction_phase(slot:int)->String:
    return presenter.reaction_phase(slot)

func render(w)->Image:
    var update_started:int=Time.get_ticks_usec()
    presenter.update(w,reaction_enabled)
    reaction_us=Time.get_ticks_usec()-update_started
    ability_update_us=presenter.ability_update_us
    var started:int=Time.get_ticks_usec()
    var out:=Image.create(Aura.WIDTH*SCALE,Aura.HEIGHT*SCALE,false,Image.FORMAT_RGBA8)
    out.fill(Color("#24313d"))
    out.fill_rect(Rect2i(0,FLOOR,out.get_width(),2),Color("#83949c"))
    var source_images:Array=[null,null]
    var source_positions:Array=[Vector2i.ZERO,Vector2i.ZERO]
    reaction_floor_gap=[-1,-1]
    for i in 2:
        var p=w.players[i]
        var rig=p.rig
        var angles:Dictionary=p.final_pose.angles
        var head_rotation:float=p.rig.rotations.head
        var reaction:Dictionary={}
        if reaction_enabled:
            reaction=presenter.reaction_for(i,p.final_pose)
            if not reaction.is_empty():
                rig=reaction.rig
                angles=reaction.pose.angles
                head_rotation=rig.rotations.head
        var parts:Array=body.make(rig.points,angles,head_rotation)
        Depth.apply(parts,p.style)
        for k in [0,2,3,8,9]:parts[k].material_id=1 if i==0 else 3
        for k in [5,6,7,11,12,13,15,17]:parts[k].material_id=2
        var q:Dictionary=raster.render(Studio.CFG,parts)
        if not q.get("ok",false):return null
        var im:=Image.create_from_data(q.width,q.height,false,Image.FORMAT_RGBA8,q.rgba)
        var ox:int=240
        if i==1:
            im.flip_x()
            ox=239
        var pos:=Vector2i(ORIGIN_X+roundi(w.root_x(i)*SCALE)-ox,FLOOR-219+roundi(float(w.actors[i].y)*SCALE))
        # Match the silhouette's support to the actual authoritative height.
        # Keep X and gameplay flight unchanged; no second root trajectory.
        if not reaction.is_empty() and reaction.phase in ["CONTACT","FALL","DOWN","RECOVER"] and float(w.actors[i].y)==0.0:
            var used:Rect2i=im.get_used_rect()
            if used.has_area():
                var align:float=1.0-smoothstep(0.0,12.0,float(reaction.get("recovery_age",0))) if reaction.phase=="RECOVER" else smoothstep(0.0,9.0,float(reaction.age))
                pos.y+=roundi(float(219-used.end.y)*align)
                reaction_floor_gap[i]=absi(FLOOR-(pos.y+used.end.y))
        out.blend_rect(im,Rect2i(0,0,im.get_width(),im.get_height()),pos)
        source_images[i]=im
        source_positions[i]=pos
    body_us=Time.get_ticks_usec()-started
    active_pixels=0
    active_pixels_by_slot=[0,0]
    aura_render_count=0
    native_aura_us=0
    aura_geometry_us=0
    aura_probe_us=0
    aura_light_peak=0
    var offset:=Vector2(float(ORIGIN_X)/SCALE,float(FLOOR)/SCALE)
    if mode>0:
        if native_aura==null:return null
        for i in 2:
            var cast:Dictionary=w.casts[i]
            if cast.is_empty():continue
            var source:Image=source_images[i]
            if source==null:continue
            var source_pos:Vector2i=source_positions[i]
            var hip:Vector2=w.point(i,"hips")+offset
            if not primed[i]:
                last_root_x[i]=hip.x
                primed[i]=true
            vx[i]=lerpf(vx[i],hip.x-last_root_x[i],.28)
            last_root_x[i]=hip.x
            var geometry:Dictionary=cast.get("geometry",{})
            var prepare_started:int=Time.get_ticks_usec()
            hand_fx.build_geometry(geometry,offset)
            aura_geometry_us+=Time.get_ticks_usec()-prepare_started
            var visual_tick:int=int(w.tick)-int(w.frozen_ticks)
            var cfg:=PackedFloat64Array([Aura.WIDTH,Aura.HEIGHT,SCALE,source.get_width(),source.get_height(),source_pos.x,source_pos.y,float(FLOOR)/SCALE,hip.x,w.facing(i),visual_tick,vx[i],2.3,.085 if mode==1 else .17])
            var native_started:int=Time.get_ticks_usec()
            var result:Array=native_aura.render(out.get_data(),source.get_data(),hand_fx.seed.color,hand_fx.detail.color,cfg)
            native_aura_us+=Time.get_ticks_usec()-native_started
            if result.size()!=3:return null
            out=Image.create_from_data(out.get_width(),out.get_height(),false,Image.FORMAT_RGBA8,result[0])
            aura_render_count+=1
            if diagnostics_enabled:
                var probe_started:int=Time.get_ticks_usec()
                var ink:PackedInt32Array=result[1]
                var light:PackedInt32Array=result[2]
                var count:int=0
                for y in Aura.HEIGHT:
                    for x in Aura.WIDTH:
                        var at:int=y*Aura.WIDTH+x
                        var light_value:int=light[at]
                        if light_value!=0:
                            aura_light_peak=maxi(aura_light_peak,maxi(int(light_value&255),maxi(int((light_value>>8)&255),int((light_value>>16)&255))))
                        if ink[at]!=0 or light_value!=0:
                            count+=1
                            if y>=int(FLOOR/SCALE):floor_clean=false
                var hand_count:int=hand_fx.seed.color.size()-hand_fx.seed.color.count(0)
                active_pixels_by_slot[i]=hand_count if count>0 else 0
                active_pixels+=active_pixels_by_slot[i]
                aura_probe_us+=Time.get_ticks_usec()-probe_started
    aura_us=native_aura_us+aura_geometry_us
    vfx_us=0
    pixel_fx_draw_us=0
    composite_us=0
    ability_vfx_us=0
    ability_tracks_rendered=0
    vfx_event_count=0
    if vfx_enabled:
        out=presenter.render_vfx(w,out,offset)
        vfx_us=presenter.vfx_us
        pixel_fx_draw_us=presenter.pixel_fx_draw_us
        composite_us=presenter.composite_us
        vfx_event_count=presenter.vfx_event_count
        ability_vfx_us=presenter.ability_vfx_us
        ability_tracks_rendered=presenter.ability_tracks_rendered
    return out
