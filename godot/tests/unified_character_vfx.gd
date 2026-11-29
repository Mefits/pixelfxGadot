extends SceneTree

const Scene=preload("res://lab/unified_010/scene.tscn")
const CharacterBridge=preload("res://lab/character_vfx/bridge.gd")
const Painter=preload("res://addons/pixelfx/native/painter.gd")
const Batch=preload("res://addons/pixelfx/native/batch.gd")

class ContactFixture extends RefCounted:
    var tick:int=0
    var contacts:Array=[]
    var fist_events:Array=[]
    var events:Array=[]

var failures:Array[String]=[]
var output:String=""

func _initialize()->void:
    call_deferred("run")

func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):
        failures.append(label)
        print("FAIL ",label)

func percentile(samples:Array,p:float)->int:
    if samples.is_empty():return 0
    var sorted:Array=samples.duplicate()
    sorted.sort()
    var rank:int=clampi(int(ceil(float(sorted.size())*p))-1,0,sorted.size()-1)
    return int(sorted[rank])

func distribution(samples:Array)->Dictionary:
    if samples.is_empty():return {"n":0,"p50":0,"p95":0,"p99":0,"max":0}
    var sorted:Array=samples.duplicate()
    sorted.sort()
    return {"n":sorted.size(),"p50":percentile(sorted,.50),"p95":percentile(sorted,.95),"p99":percentile(sorted,.99),"max":int(sorted[-1])}

func changed_pixels(a:Image,b:Image)->int:
    if a==null or b==null or a.get_size()!=b.get_size():return -1
    var left:PackedByteArray=a.get_data()
    var right:PackedByteArray=b.get_data()
    var changed:int=0
    for i in range(0,left.size(),4):
        if left[i]!=right[i] or left[i+1]!=right[i+1] or left[i+2]!=right[i+2] or left[i+3]!=right[i+3]:changed+=1
    return changed

func first_nonzero_color(values:PackedInt32Array)->int:
    for value in values:
        if value!=0:return int(value)&0xffffffff
    return 0

func bounds_cover_pixels(painter)->bool:
    var bounds:Rect2i=painter.content_bounds()
    if not bounds.has_area():return false
    var pixels:int=0
    for y in painter.height:
        for x in painter.width:
            if painter.color[y*painter.width+x]==0:continue
            pixels+=1
            if x<bounds.position.x or y<bounds.position.y or x>=bounds.end.x or y>=bounds.end.y:return false
    return pixels>0 and bounds.position.x>=0 and bounds.position.y>=0 and bounds.end.x<=painter.width and bounds.end.y<=painter.height

func check_character_painter_bounds()->void:
    var direct=Painter.new(32,24)
    direct.track_bounds=true
    direct.disc(2,3,5,0xff33aaee,1.0)
    check(bounds_cover_pixels(direct),"direct Painter tracks clipped color bounds")
    var polygon=Painter.new(32,24)
    polygon.track_bounds=true
    polygon.poly([[3.2,4.1],[25.4,6.2],[18.3,20.7],[7.1,18.4]],0xff33aaee,.8)
    check(bounds_cover_pixels(polygon),"constant-color polygon fast path tracks clipped color bounds")
    if ClassDB.class_exists("PixelFXRaster"):
        var batch=Batch.new()
        check(batch.enable_acceleration(true),"Character Composer batch accelerator is available for bounds coverage")
        var accelerated=Painter.new(32,24)
        accelerated.track_bounds=true
        var draw=batch.begin(accelerated)
        draw.disc(-100,-100,2,0xff33aaee,1.0)
        draw.disc(2,3,5,0xff33aaee,1.0)
        batch.finish()
        check(bounds_cover_pixels(accelerated),"accelerated Painter commands track clipped color bounds")

func contact_event(id:String,tick:int,attacker:int,normal:Vector2=Vector2.RIGHT)->Dictionary:
    return {"id":id,"tick":tick,"attacker":attacker,"target":1-attacker,"attack":"avatar_fist","result":"hit","point":Vector2(100.+attacker,200.),"normal":normal}

func check_impact_color_variants(scene)->void:
    var hand=scene.view.hands[0]
    var event:Dictionary={"tick":0,"point":Vector2(50,50),"result":"hit"}
    hand.build_geometry({},Vector2.ZERO)
    hand.build_impact([event],Vector2.ZERO,0)
    var hit:PackedInt32Array=hand.impact.color.duplicate()
    event.result="block"
    hand.build_impact([event],Vector2.ZERO,0)
    var block:PackedInt32Array=hand.impact.color.duplicate()
    event.result="parry"
    hand.build_impact([event],Vector2.ZERO,0)
    var parry:PackedInt32Array=hand.impact.color.duplicate()
    check(first_nonzero_color(hit)==0xff4db8ff and first_nonzero_color(block)==0xffffc864 and first_nonzero_color(parry)==0xffce70ff,"Aura impact layer preserves warm hit, blue block and pink parry colors")

func check_stage_event_selection(stage)->void:
    var fixture:=ContactFixture.new()
    fixture.tick=100
    var p1:=contact_event("p1",99,0)
    var p2:=contact_event("p2",99,1,Vector2.LEFT)
    fixture.contacts=[p1,p2]
    fixture.fist_events=[p1.duplicate(true),p2.duplicate(true)]
    var rows:Array=stage._contacts(fixture)
    check(rows.size()==2,"StageFX deduplicates contact and fist journals")
    check(rows.size()==2 and int(rows[0].event.attacker)==0 and int(rows[1].event.attacker)==1,"StageFX preserves deterministic same-tick contact order")
    var previous_key:String=rows[0].key if not rows.is_empty() else ""
    fixture.contacts[0]["normal"]=Vector2.LEFT
    rows=stage._contacts(fixture)
    check(rows.size()==2 and rows[0].key!=previous_key and Vector2(rows[0].event.normal)==Vector2.LEFT,"StageFX uses corrected contact data over stale duplicate fist data")
    fixture.contacts[0]["result"]="miss"
    rows=stage._contacts(fixture)
    check(rows.size()==1 and int(rows[0].event.attacker)==1,"StageFX suppresses stale duplicate hit after corrected miss")
    check(CharacterBridge.recent_impact_events(fixture,0).is_empty(),"Character Aura suppresses stale duplicate hit after corrected miss")
    fixture.tick=100
    fixture.contacts=[]
    for tick in range(0,30):fixture.contacts.append(contact_event("old-%d"%tick,tick,tick%2))
    fixture.contacts.append(contact_event("recent",99,0))
    fixture.fist_events=[]
    rows=stage._contacts(fixture)
    check(rows.size()==1 and str(rows[0].event.id)=="recent","StageFX scans only the live tail of long contact journals")
    fixture.contacts=[]
    for tick in range(90,98):fixture.contacts.append(contact_event("live-%d"%tick,tick,tick%2))
    rows=stage._contacts(fixture)
    check(rows.size()==4 and int(rows[0].event.tick)==94 and int(rows[3].event.tick)==97,"StageFX retains the last four live contacts in log order")

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1:
        push_error("output directory required")
        quit(2)
        return
    output=args[0]
    DirAccess.make_dir_recursive_absolute(output)

    var scene=Scene.instantiate()
    if scene==null or scene.get_script()==null or not scene.has_method("reset"):
        push_error("Unified Combat scene script did not load")
        quit(1)
        return
    scene.gap=52.
    scene.paused=true
    root.add_child(scene)
    await process_frame
    if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
    check_stage_event_selection(scene.stage)
    check_impact_color_variants(scene)
    check_character_painter_bounds()

    check(scene.character_vfx_ready,"Character Lab / PixelFX renderer setup")
    check(scene.view.extended and scene.view.density in [1,2],"compatible Unified camera profile")
    check(scene.view.native_aura!=null and (scene.view.native_aura.has_method("render_frame") or scene.view.native_aura.has_method("render_with_impact")),"Native Aura exposes the impact-aware compositor")
    scene.character_vfx_enabled=true
    check(scene.character_vfx_active,"F12 preview renders the UnifiedWorld")
    check(scene.character_vfx_reason.is_empty(),"grounded planar preview has no fallback")
    check(is_equal_approx(scene.character_vfx_view.ORIGIN.x,396./scene.view.density-scene.view.camera_mid),"preview camera follows Unified camera")
    check(is_equal_approx(scene.character_vfx_view.ORIGIN.y,float(scene.view.floor_px)/scene.view.density),"preview floor anchor")

    var idle_image:Image=scene.sprite.texture.get_image() if scene.sprite.texture!=null else null
    check(idle_image!=null and idle_image.get_size()==Vector2i(792,420),"Unified preview output dimensions")
    if idle_image!=null:check(idle_image.save_png(output.path_join("unified-character-vfx-idle.png"))==OK,"idle PNG capture")
    var before:PackedByteArray=scene.world.save()
    scene.redraw()
    check(before==scene.world.save(),"render leaves authoritative snapshot unchanged")
    check(CharacterBridge.has_property(scene.world,"casts"),"cached world property lookup finds declared cast stream")
    check(not CharacterBridge.has_property(scene.world,"not_a_real_world_property"),"cached world property lookup preserves missing-property result")
    var primary_runtime=scene.character_vfx_view.fx
    var primary_compiled_before:Dictionary=primary_runtime.compiled.duplicate(true)
    var prior_runtime_defer:bool=primary_runtime.renderer.batch.defer_finish
    primary_runtime.renderer.batch.defer_finish=true
    var runtime_probe:=Painter.new(scene.character_vfx_view.W,scene.character_vfx_view.H)
    primary_runtime.draw(runtime_probe,"behind_body",scene.world.tick,scene.character_vfx_view.ORIGIN,scene.character_vfx_view.ORIGIN.y)
    primary_runtime.draw(runtime_probe,"front_body",scene.world.tick,scene.character_vfx_view.ORIGIN,scene.character_vfx_view.ORIGIN.y)
    check(primary_runtime.renderer.batch.defer_finish,"Character smoke draw restores the caller's deferred batch state")
    primary_runtime.renderer.batch.flush()
    primary_runtime.renderer.batch.defer_finish=prior_runtime_defer
    var idle_presentation_samples:Array=[]
    var idle_body_samples:Array=[]
    var idle_fx_samples:Array=[]
    for frame in 24:
        scene.world.step({}, {})
        scene.redraw()
        idle_body_samples.append(scene.view.body_us)
        idle_fx_samples.append(scene.view.fx_us)
        idle_presentation_samples.append(scene.view.body_us+scene.view.fx_us+scene.stage.contacts_us+scene.stage.environment_us+scene.stage.original_us)
        await process_frame
    scene.reset()
    var movement_presentation_samples:Array=[]
    var movement_body_samples:Array=[]
    var movement_fx_samples:Array=[]
    for frame in 24:
        scene.world.step({"forward":true}, {"forward":true})
        scene.redraw()
        movement_body_samples.append(scene.view.body_us)
        movement_fx_samples.append(scene.view.fx_us)
        movement_presentation_samples.append(scene.view.body_us+scene.view.fx_us+scene.stage.contacts_us+scene.stage.environment_us+scene.stage.original_us)
        await process_frame
    scene.reset()

    # E starts the real Unified avatar_fist cast and its resolved hit event.
    var saw_hand:bool=false
    var saw_hit:bool=false
    var attack_image:Image=null
    var hit_event:Dictionary={}
    var hit_pixel_delta:int=0
    var impact_pixel_delta:int=0
    var hit_impact_pixels:int=0
    var hit_impact_events:int=0
    var attack_presentation_samples:Array=[]
    var attack_body_samples:Array=[]
    var attack_fx_samples:Array=[]
    var stage_original_active_at_hit:int=0
    var stage_original_draw_calls_at_hit:int=0
    var stage_original_batch_calls_at_hit:int=0
    var stage_original_batch_effects_at_hit:int=0
    var stage_original_us_at_hit:int=0
    var stage_environment_us_at_hit:int=0
    var hit_presentation_samples:Array=[]
    var hit_bridge_samples:Array=[]
    var hit_make_parts_samples:Array=[]
    var hit_smoke_samples:Array=[]
    var hit_original_samples:Array=[]
    var stage_original_error_at_hit:String=""
    var back_surface_visible_at_hit:bool=false
    var front_surface_visible_at_hit:bool=false
    for frame in 24:
        if frame==0:scene.pending[0]=512
        scene.advance()
        scene.redraw()
        attack_body_samples.append(scene.view.body_us)
        attack_fx_samples.append(scene.view.fx_us)
        attack_presentation_samples.append(scene.view.body_us+scene.view.fx_us+scene.stage.contacts_us+scene.stage.environment_us+scene.stage.original_us)
        var frame_data:Dictionary=scene.character_vfx_view.last_ability
        var cast_geometry:Dictionary=scene.world.casts[0].get("geometry",{}) if not scene.world.casts[0].is_empty() else {}
        if not cast_geometry.is_empty() and float(cast_geometry.get("g",0.))>.025:saw_hand=true
        var frame_events:Array=frame_data.get("events",[])
        if not frame_events.is_empty() and not saw_hit:
            saw_hit=true
            hit_presentation_samples.append(scene.view.body_us+scene.view.fx_us+scene.stage.contacts_us+scene.stage.environment_us+scene.stage.original_us)
            hit_bridge_samples.append(scene.character_vfx_view.bridge_us)
            hit_make_parts_samples.append(scene.character_vfx_view.bridge.make_parts_us)
            hit_smoke_samples.append(scene.character_vfx_view.smoke_us)
            hit_original_samples.append(scene.stage.original_us)
            hit_event=frame_events[0]
            attack_image=scene.sprite.texture.get_image() if scene.sprite.texture!=null else null
            hit_pixel_delta=changed_pixels(idle_image,attack_image)
            var fighter:Dictionary=scene.character_vfx_view.fighter_raster(0)
            var body_image:Image=fighter.image
            var body_pos:Vector2i=fighter.position
            var winged:bool=bool(fighter.get("winged",false))
            var without_impact:=Image.create(scene.view.WIDTH,scene.view.canvas_height,false,Image.FORMAT_RGBA8)
            without_impact.fill(Color(0,0,0,0))
            var with_impact:=Image.create(scene.view.WIDTH,scene.view.canvas_height,false,Image.FORMAT_RGBA8)
            with_impact.fill(Color(0,0,0,0))
            without_impact.blend_rect(body_image,Rect2i(Vector2i.ZERO,body_image.get_size()),body_pos)
            with_impact.blend_rect(body_image,Rect2i(Vector2i.ZERO,body_image.get_size()),body_pos)
            var no_impact_image:Image=scene.view.render_fighter_aura(without_impact,scene.world,0,body_image,body_pos,winged,false)
            var with_impact_image:Image=scene.view.render_fighter_aura(with_impact,scene.world,0,body_image,body_pos,winged,true)
            impact_pixel_delta=changed_pixels(no_impact_image,with_impact_image)
            hit_impact_events=scene.view.hands[0].impact_events_drawn
            for color in scene.view.hands[0].impact.color:
                if color!=0:hit_impact_pixels+=1
            stage_original_active_at_hit=scene.stage.original_active
            stage_original_draw_calls_at_hit=scene.stage.original_draw_calls
            stage_original_batch_calls_at_hit=scene.stage.original_batch_calls
            stage_original_batch_effects_at_hit=scene.stage.original_batch_effects
            stage_original_us_at_hit=scene.stage.original_us
            stage_environment_us_at_hit=scene.stage.environment_us
            stage_original_error_at_hit=scene.stage.original_error
            back_surface_visible_at_hit=scene.stage.back_surface!=null and scene.stage.back_surface.visible
            front_surface_visible_at_hit=scene.stage.front_surface!=null and scene.stage.front_surface.visible
            scene.redraw()
            scene.redraw()
            check(scene.stage.original_update_calls==0 and scene.stage.original_draw_calls==0 and scene.stage.original_present_calls==0 and scene.stage.original_batch_calls==0,"same-tick redraw reuses Original PixelFX surfaces")
            check(scene.stage.back_surface!=null,"Original back surface exists for visibility invalidation test")
            if scene.stage.back_surface!=null:
                scene.stage.back_surface.show()
                scene.redraw()
                check(not scene.stage.back_surface.visible and scene.stage.front_surface.visible and scene.stage.original_present_calls==1 and scene.stage.original_batch_calls==1,"Original surface visibility changes invalidate the cached composite")
                scene.redraw()
                check(scene.stage.original_update_calls==0 and scene.stage.original_draw_calls==0 and scene.stage.original_present_calls==0 and scene.stage.original_batch_calls==0,"Original depth cache is reusable after visibility repair")
    check(saw_hand,"Aura fist follows the authoritative Unified cast geometry")
    check(saw_hit,"Aura preview receives the resolved Unified hit event")
    check(attack_presentation_samples.size()==24,"24-frame attack and hit performance sample")
    check(scene.character_vfx_active,"preview remains active through the resolved hit")
    check(not hit_event.is_empty() and hit_event.get("attack","")=="avatar_fist" and typeof(hit_event.get("point",Vector2.ZERO))==TYPE_VECTOR2,"Aura hit spark uses the authoritative cast contact point")
    var target:int=int(hit_event.get("target",-1))
    check(target==1 and scene.world.airborne(target),"the struck fighter receives the authoritative launch reaction")
    check(attack_image!=null and attack_image.get_size()==Vector2i(792,420),"hit preview dimensions")
    check(hit_impact_events>0,"Aura 003 builds an impact from the resolved contact event")
    check(hit_impact_pixels>0,"Aura 003 impact layer contains visible pixels")
    check(impact_pixel_delta>0,"result-colored impact changes the native Aura composite")
    check(hit_pixel_delta>0,"resolved Aura impact changes the Unified character image")
    if attack_image!=null:check(attack_image.save_png(output.path_join("unified-character-vfx-hit.png"))==OK,"hit PNG capture")
    check(scene.stage.environment_enabled and scene.stage.arena_host!=null and scene.stage.arena_host.visible,"Cosmic Ruins environment is composited behind Combat")
    check(scene.stage.original_enabled and scene.stage.original_available,"PixelFX Original runtime is available and enabled")
    if ClassDB.class_exists("PixelFXOriginal") and ClassDB.class_has_method("PixelFXOriginal","set_acceleration"):
        check(scene.stage.original_acceleration_enabled,"StageFX enables exact-parity C++ Original primitive acceleration")
    check(stage_original_active_at_hit>0,"OriginalRuntime creates a hit effect from the resolved contact")
    var hit_layer_probe:int=scene.stage.original.create("impacts/hit-spark",{},"fx")
    var parry_layer_probe:int=scene.stage.original.create("impacts/parry",{},"fx")
    var shield_layer_probe:int=scene.stage.original.create("impacts/shield-block",{},"fx")
    check(hit_layer_probe>0 and not scene.stage.original.has_back_layer(hit_layer_probe),"Original hit-spark declares front-only rendering")
    check(parry_layer_probe>0 and not scene.stage.original.has_back_layer(parry_layer_probe),"Original parry declares front-only rendering")
    check(shield_layer_probe>0 and scene.stage.original.has_back_layer(shield_layer_probe),"Original shield-block retains its real back layer")
    if hit_layer_probe>0:scene.stage.original.destroy(hit_layer_probe)
    if parry_layer_probe>0:scene.stage.original.destroy(parry_layer_probe)
    if shield_layer_probe>0:scene.stage.original.destroy(shield_layer_probe)
    check(not back_surface_visible_at_hit and front_surface_visible_at_hit,"front-only hit effect uses the correct depth pass")
    check(stage_original_draw_calls_at_hit==stage_original_active_at_hit,"front-only Original hit renders once without an empty back pass")
    check(stage_original_batch_calls_at_hit==1 and stage_original_batch_effects_at_hit==stage_original_active_at_hit,"single Original hit uses one shared buffer batch")
    await process_frame
    if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
    var require_viewport_capture:bool=OS.get_environment("PROJECT_N_LAB_REQUIRE_CAPTURE")=="1"
    var viewport_image:Image=null
    if DisplayServer.get_name()!="headless":
        var viewport_texture:ViewportTexture=get_root().get_texture()
        if viewport_texture!=null:viewport_image=viewport_texture.get_image()
    if viewport_image!=null:
        check(viewport_image.get_size()==Vector2i(960,540),"full Godot viewport dimensions")
        check(viewport_image.save_png(output.path_join("unified-stagefx-viewport.png"))==OK,"full StageFX viewport PNG capture")
    if require_viewport_capture:check(viewport_image!=null,"CI requires a real full Godot viewport capture")
    scene.view.camera_mid=(scene.world.root_x(0)+scene.world.root_x(1))*.5
    scene.redraw()

    # Both fighters may cast in the same authoritative tick. The presentation
    # adapter must keep the two event streams and two hand masks independent.
    scene.reset()
    scene.pending[0]=512
    scene.pending[1]=512
    var trade_seen:Array=[false,false]
    var trade_impact_pixels:Array=[0,0]
    var trade_impact_events:Array=[0,0]
    var trade_frames:int=0
    var trade_presentation_samples:Array=[]
    var trade_body_samples:Array=[]
    var trade_fx_samples:Array=[]
    var trade_bridge_samples:Array=[]
    var trade_make_parts_samples:Array=[]
    var trade_smoke_samples:Array=[]
    var trade_original_samples:Array=[]
    for frame in 24:
        scene.advance()
        scene.redraw()
        trade_frames+=1
        trade_body_samples.append(scene.view.body_us)
        trade_fx_samples.append(scene.view.fx_us)
        trade_bridge_samples.append(scene.character_vfx_view.bridge_us)
        trade_make_parts_samples.append(scene.character_vfx_view.bridge.make_parts_us)
        trade_smoke_samples.append(scene.character_vfx_view.smoke_us)
        trade_original_samples.append(scene.stage.original_us)
        trade_presentation_samples.append(scene.view.body_us+scene.view.fx_us+scene.stage.contacts_us+scene.stage.environment_us+scene.stage.original_us)
        for slot in 2:
            for event in scene.character_vfx_view.ability_frames[slot].get("events",[]):
                if str(event.get("result","")) in ["hit","block","parry"]:trade_seen[slot]=true
            for color in scene.view.hands[slot].impact.color:
                if color!=0:trade_impact_pixels[slot]+=1
            trade_impact_events[slot]=scene.view.hands[slot].impact_events_drawn
        if trade_seen[0] and trade_seen[1]:break
    check(trade_seen[0] and trade_seen[1],"simultaneous avatar-fist events reach both fighter adapters")
    check(trade_impact_events[0]>0 and trade_impact_events[1]>0,"simultaneous Aura impact bursts are built for both fighters")
    check(trade_impact_pixels[0]>0 and trade_impact_pixels[1]>0,"simultaneous Aura impact renders both independent colored layers")
    var trade_attackers:Dictionary={}
    for event in scene.world.contacts:
        if event.attack=="avatar_fist" and event.result in ["hit","block","parry"]:trade_attackers[int(event.attacker)]=true
    check(trade_attackers.has(0) and trade_attackers.has(1),"simultaneous casts resolve through the single Combat contact log")
    check(scene.stage.original_active>=2,"Original PixelFX creates separate effects for both resolved contacts")
    var trade_original_active:int=scene.stage.original_active
    var trade_original_draw_calls:int=scene.stage.original_draw_calls
    var trade_original_batch_calls:int=scene.stage.original_batch_calls
    var trade_original_batch_effects:int=scene.stage.original_batch_effects
    check(trade_original_draw_calls==scene.stage.original_active,"simultaneous front-only Original effects skip empty back passes")
    check(trade_original_batch_calls==1 and trade_original_batch_effects==trade_original_active,"simultaneous Original effects share one front-buffer transfer")
    var trade_image:Image=scene.sprite.texture.get_image() if scene.sprite.texture!=null else null
    if trade_image!=null:check(trade_image.save_png(output.path_join("unified-character-vfx-trade.png"))==OK,"simultaneous Aura PNG capture")
    await process_frame
    if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
    var trade_viewport_available:bool=false
    if DisplayServer.get_name()!="headless":
        var trade_viewport:ViewportTexture=get_root().get_texture()
        if trade_viewport!=null:
            var trade_capture:Image=trade_viewport.get_image()
            if trade_capture!=null:
                trade_viewport_available=true
                check(trade_capture.save_png(output.path_join("unified-stagefx-trade-viewport.png"))==OK,"simultaneous full StageFX viewport capture")
    if require_viewport_capture:check(trade_viewport_available,"CI requires a simultaneous two-fighter Godot viewport capture")
    before=scene.world.save()
    scene.redraw()
    check(before==scene.world.save(),"cast rendering leaves authoritative snapshot unchanged")

    # Sample the simultaneous impact and its recovery over 120 fixed ticks, then restore
    # the exact combat snapshot so the performance probe cannot alter the test.
    var performance_snapshot:PackedByteArray=scene.world.save()
    var original_samples:Array=[]
    var environment_samples:Array=[]
    var contact_samples:Array=[]
    var original_update_samples:Array=[]
    var original_placement_samples:Array=[]
    var original_draw_samples:Array=[]
    var original_present_samples:Array=[]
    var body_samples:Array=[]
    var character_view_body_samples:Array=[]
    var character_smoke_samples:Array=[]
    var character_smoke_draw_samples:Array=[]
    var character_composer_samples:Array=[]
    var character_smoke_runtime_samples:Array=[]
    var character_smoke_composite_samples:Array=[]
    var character_history_sample_calls:Array=[]
    var character_composite_bytes_samples:Array=[]
    var character_composite_image_samples:Array=[]
    var character_composite_crop_samples:Array=[]
    var character_composite_resize_samples:Array=[]
    var character_composite_blend_samples:Array=[]
    var character_composite_pixels_samples:Array=[]
    var fx_samples:Array=[]
    var aura_samples:Array=[]
    var bridge_samples:Array=[]
    var shape_rows_samples:Array=[]
    var make_parts_samples:Array=[]
    var appearance_samples:Array=[]
    var native_raster_samples:Array=[]
    var raster_wall_samples:Array=[]
    var crop_samples:Array=[]
    var attachment_samples:Array=[]
    var body_pixel_samples:Array=[]
    var sample_test_samples:Array=[]
    var crop_area_samples:Array=[]
    var active_body_samples:Array=[]
    var active_character_view_body_samples:Array=[]
    var active_smoke_samples:Array=[]
    var active_fx_samples:Array=[]
    var active_aura_samples:Array=[]
    var active_bridge_samples:Array=[]
    var active_total_samples:Array=[]
    var cache_hits_total:int=0
    var cache_misses_total:int=0
    var buffer_growth_total:int=0
    var fighter_body_samples:Array=[[],[]]
    var fighter_native_samples:Array=[[],[]]
    var fighter_attachment_samples:Array=[[],[]]
    var fighter_raster_wall_samples:Array=[[],[]]
    var fighter_crop_samples:Array=[[],[]]
    var fighter_pixels_samples:Array=[[],[]]
    var fighter_sample_tests_samples:Array=[[],[]]
    var fighter_crop_area_samples:Array=[[],[]]
    var fighter_bridge_samples:Array=[[],[]]
    var fighter_shape_rows_samples:Array=[[],[]]
    var fighter_make_parts_samples:Array=[[],[]]
    var fighter_appearance_samples:Array=[[],[]]
    var fighter_shape_selection_samples:Array=[[],[]]
    var fighter_buffer_growth_total:Array=[0,0]
    var fighter_cache_hits_total:Array=[0,0]
    var fighter_cache_misses_total:Array=[0,0]
    var fighter_bridge_cache_hits_total:Array=[0,0]
    var fighter_bridge_cache_misses_total:Array=[0,0]
    var fighter_raster_frames:Array=[0,0]
    var fighter_smear_frames:Array=[0,0]
    var fighter_other_non_raster_frames:Array=[0,0]
    var total_samples:Array=[]
    for frame in 120:
        scene.advance()
        scene.redraw()
        contact_samples.append(scene.stage.contacts_us)
        environment_samples.append(scene.stage.environment_us)
        var character=scene.character_vfx_view
        body_samples.append(scene.view.body_us)
        fx_samples.append(scene.view.fx_us)
        aura_samples.append(scene.view.aura_us)
        character_view_body_samples.append(character.body_us)
        character_smoke_samples.append(character.smoke_us)
        character_smoke_draw_samples.append(character.smoke_draw_us)
        character_composer_samples.append(character.smoke_composer_us)
        character_smoke_runtime_samples.append(character.smoke_runtime_overhead_us)
        character_smoke_composite_samples.append(character.smoke_composite_us)
        character_history_sample_calls.append(character.smoke_history_sample_calls)
        character_composite_bytes_samples.append(character.composite_bytes_us)
        character_composite_image_samples.append(character.composite_image_us)
        character_composite_crop_samples.append(character.composite_crop_us)
        character_composite_resize_samples.append(character.composite_resize_us)
        character_composite_blend_samples.append(character.composite_blend_us)
        character_composite_pixels_samples.append(character.composite_pixels)
        bridge_samples.append(character.bridge_us)
        shape_rows_samples.append(character.bridge.shape_rows_us)
        make_parts_samples.append(character.bridge.make_parts_us)
        appearance_samples.append(character.bridge.appearance_us)
        native_raster_samples.append(character.native_raster_us)
        raster_wall_samples.append(character.raster_wall_us)
        crop_samples.append(character.crop_us)
        attachment_samples.append(character.attachment_us)
        body_pixel_samples.append(character.native_body_pixels)
        sample_test_samples.append(character.native_sample_tests)
        buffer_growth_total+=character.native_buffer_growths
        crop_area_samples.append(character.crop_area_pixels)
        cache_hits_total+=character.cache_hits
        cache_misses_total+=character.cache_misses
        total_samples.append(scene.view.body_us+scene.view.fx_us+scene.stage.contacts_us+scene.stage.environment_us+scene.stage.original_us)
        if scene.stage.original_active>0:
            original_samples.append(scene.stage.original_us)
            original_update_samples.append(scene.stage.original_update_us)
            original_placement_samples.append(scene.stage.original_placement_us)
            original_draw_samples.append(scene.stage.original_draw_us)
            original_present_samples.append(scene.stage.original_present_us)
            active_body_samples.append(scene.view.body_us)
            active_character_view_body_samples.append(character.body_us)
            active_smoke_samples.append(character.smoke_us)
            active_fx_samples.append(scene.view.fx_us)
            active_aura_samples.append(scene.view.aura_us)
            active_bridge_samples.append(character.bridge_us)
            active_total_samples.append(scene.view.body_us+scene.view.fx_us+scene.stage.contacts_us+scene.stage.environment_us+scene.stage.original_us)
        for slot in 2:
            fighter_bridge_samples[slot].append(character.bridge.bridge_us_by_slot[slot])
            fighter_shape_rows_samples[slot].append(character.bridge.shape_rows_us_by_slot[slot])
            fighter_make_parts_samples[slot].append(character.bridge.make_parts_us_by_slot[slot])
            fighter_appearance_samples[slot].append(character.bridge.appearance_us_by_slot[slot])
            fighter_shape_selection_samples[slot].append(character.bridge.preview_rig_us_by_slot[slot])
            fighter_bridge_cache_hits_total[slot]+=character.bridge.cache_hits[slot]
            fighter_bridge_cache_misses_total[slot]+=character.bridge.cache_misses[slot]
            var raster_attempts:int=character.fighter_raster_calls[slot]
            var smear_calls:int=character.fighter_smear_frames[slot]
            check(raster_attempts<=1 and smear_calls<=1 and not (raster_attempts>0 and smear_calls>0),"one mutually-exclusive Character render path per fighter/frame")
            if raster_attempts>0:
                fighter_raster_frames[slot]+=1
                fighter_body_samples[slot].append(character.fighter_body_us[slot])
                fighter_native_samples[slot].append(character.fighter_native_raster_us[slot])
                fighter_attachment_samples[slot].append(character.fighter_attachment_us[slot])
                fighter_raster_wall_samples[slot].append(character.fighter_raster_wall_us[slot])
                fighter_crop_samples[slot].append(character.fighter_crop_us[slot])
                fighter_pixels_samples[slot].append(character.fighter_native_body_pixels[slot])
                fighter_sample_tests_samples[slot].append(character.fighter_native_sample_tests[slot])
                fighter_crop_area_samples[slot].append(character.fighter_crop_area_pixels[slot])
                fighter_buffer_growth_total[slot]+=character.fighter_native_buffer_growths[slot]
                fighter_cache_hits_total[slot]+=character.fighter_cache_hits[slot]
                fighter_cache_misses_total[slot]+=character.fighter_cache_misses[slot]
            elif smear_calls>0:
                fighter_smear_frames[slot]+=1
            else:
                fighter_other_non_raster_frames[slot]+=1
    check(original_samples.size()>=12,"OriginalRuntime remains active through sampled impact frames")
    check(total_samples.size()==120,"120 fixed-tick performance and recovery sample")
    for slot in 2:
        check(fighter_raster_frames[slot]+fighter_smear_frames[slot]+fighter_other_non_raster_frames[slot]==120,"fighter render-path samples account for every frame")
    scene.world.restore(performance_snapshot)
    scene.redraw()
    check(scene.world.save()==performance_snapshot,"presentation sampling restores the exact Combat snapshot")
    check(scene.stage.original_active==trade_original_active and scene.stage.original_draw_calls==trade_original_active and scene.stage.original_batch_calls==1,"StageFX rebuilds both Original effects in one batch after rollback")
    check(scene.stage.front_surface.visible and not scene.stage.back_surface.visible,"Original depth surfaces restore the front-only state after rollback")

    # Execute an actual jump through the same world, not a synthetic actor edit.
    scene.reset()
    scene.pending[0]=256
    var airborne_seen:bool=false
    for frame in 40:
        scene.advance()
        before=scene.world.save()
        scene.redraw()
        check(before==scene.world.save(),"airborne presentation state isolation")
        check(scene.character_vfx_active and scene.character_vfx_reason.is_empty(),"shared Character renderer remains active during jump")
        if scene.world.airborne(0):
            airborne_seen=true
            var hand:Vector3=scene.character_vfx_view.fighter_frames[0].sockets.hand_far.position
            check(Vector2(hand.x,hand.y).distance_to(scene.world.tip(0,"hand_far"))<.001,"airborne authoritative socket")
    check(airborne_seen,"real airborne motion")
    var airborne_size:Vector2i=scene.sprite.texture.get_size() if scene.sprite.texture!=null else Vector2i.ZERO
    check(airborne_size==Vector2i(792,420),"airborne keeps the Unified output size")

    var metrics:Dictionary={
        "failures":failures,
        "renderer_ready":scene.character_vfx_ready,
        "camera_mid":scene.view.camera_mid,
        "density":scene.view.density,
        "strike_geometry_seen":saw_hand,
        "hit_event_seen":saw_hit,
        "hit_event_result":str(hit_event.get("result","")),
        "hit_pixel_delta":hit_pixel_delta,
        "impact_pixel_delta":impact_pixel_delta,
        "hit_impact_pixels":hit_impact_pixels,
        "hit_impact_events":hit_impact_events,
        "trade_seen":trade_seen,
        "trade_impact_pixels":trade_impact_pixels,
        "trade_impact_events":trade_impact_events,
        "stage_environment":scene.stage.environment_enabled,
        "stage_original":scene.stage.original_enabled,
        "stage_original_available":scene.stage.original_available,
        "stage_original_acceleration_enabled":scene.stage.original_acceleration_enabled,
        "stage_original_active_at_hit":stage_original_active_at_hit,
        "stage_original_draw_calls_at_hit":stage_original_draw_calls_at_hit,
        "stage_original_batch_calls_at_hit":stage_original_batch_calls_at_hit,
        "stage_original_batch_effects_at_hit":stage_original_batch_effects_at_hit,
        "trade_original_draw_calls":trade_original_draw_calls,
        "trade_original_batch_calls":trade_original_batch_calls,
        "trade_original_batch_effects":trade_original_batch_effects,
        "performance_frames":total_samples.size(),
        "performance_warmup_frames_before_sample":idle_presentation_samples.size()+movement_presentation_samples.size()+attack_presentation_samples.size()+trade_frames,
        "performance_sample_start":"after simultaneous two-fighter trade; 120 fixed ticks include active impact and recovery",
        "trade_frames":trade_frames,
        "active_original_frames":original_samples.size(),
        "idle_frames":idle_presentation_samples.size(),
        "idle_presentation_us_p95":percentile(idle_presentation_samples,.95),
        "idle_body_us_p95":percentile(idle_body_samples,.95),
        "idle_fx_us_p95":percentile(idle_fx_samples,.95),
        "movement_frames":movement_presentation_samples.size(),
        "movement_presentation_us_p95":percentile(movement_presentation_samples,.95),
        "movement_body_us_p95":percentile(movement_body_samples,.95),
        "movement_fx_us_p95":percentile(movement_fx_samples,.95),
        "attack_frames":attack_presentation_samples.size(),
        "attack_presentation_us_p95":percentile(attack_presentation_samples,.95),
        "attack_body_us_p95":percentile(attack_body_samples,.95),
        "attack_fx_us_p95":percentile(attack_fx_samples,.95),
        "stage_original_error_at_hit":stage_original_error_at_hit,
        "stage_environment_us_at_hit":stage_environment_us_at_hit,
        "stage_original_us_at_hit":stage_original_us_at_hit,
        "stage_original_active_us_p95":percentile(original_samples,.95),
        "stage_contacts_us_p95":percentile(contact_samples,.95),
        "stage_original_active_update_us_p95":percentile(original_update_samples,.95),
        "stage_original_active_placement_us_p95":percentile(original_placement_samples,.95),
        "stage_original_active_draw_us_p95":percentile(original_draw_samples,.95),
        "stage_original_active_present_us_p95":percentile(original_present_samples,.95),
        "stage_environment_us_p95":percentile(environment_samples,.95),
        "character_body_us_p95":percentile(body_samples,.95),
        "character_body_original_active_us_p95":percentile(active_body_samples,.95),
        "character_view_body_us_p95":percentile(character_view_body_samples,.95),
        "character_view_body_original_active_us_p95":percentile(active_character_view_body_samples,.95),
        "character_smoke_us_p95":percentile(character_smoke_samples,.95),
        "character_smoke_draw_us_p95":percentile(character_smoke_draw_samples,.95),
        "character_composer_render_us_p95":percentile(character_composer_samples,.95),
        "character_smoke_runtime_overhead_us_p95":percentile(character_smoke_runtime_samples,.95),
        "character_smoke_composite_us_p95":percentile(character_smoke_composite_samples,.95),
        "character_history_sample_calls_p95":percentile(character_history_sample_calls,.95),
        "character_composite_bytes_us_p95":percentile(character_composite_bytes_samples,.95),
        "character_composite_image_us_p95":percentile(character_composite_image_samples,.95),
        "character_composite_crop_us_p95":percentile(character_composite_crop_samples,.95),
        "character_composite_resize_us_p95":percentile(character_composite_resize_samples,.95),
        "character_composite_blend_us_p95":percentile(character_composite_blend_samples,.95),
        "character_composite_pixels_p95":percentile(character_composite_pixels_samples,.95),
        "character_smoke_original_active_us_p95":percentile(active_smoke_samples,.95),
        "character_fx_us_p95":percentile(fx_samples,.95),
        "character_fx_original_active_us_p95":percentile(active_fx_samples,.95),
        "character_aura_us_p95":percentile(aura_samples,.95),
        "character_aura_original_active_us_p95":percentile(active_aura_samples,.95),
        "character_bridge_us_p95":percentile(bridge_samples,.95),
        "character_bridge_original_active_us_p95":percentile(active_bridge_samples,.95),
        "character_shape_rows_us_p95":percentile(shape_rows_samples,.95),
        "character_make_parts_us_p95":percentile(make_parts_samples,.95),
        "character_appearance_us_p95":percentile(appearance_samples,.95),
        "character_native_raster_us_p95":percentile(native_raster_samples,.95),
        "character_raster_wall_us_p95":percentile(raster_wall_samples,.95),
        "character_crop_us_p95":percentile(crop_samples,.95),
        "character_attachment_us_p95":percentile(attachment_samples,.95),
        "character_native_body_pixels_p95":percentile(body_pixel_samples,.95),
        "character_native_sample_tests_p95":percentile(sample_test_samples,.95),
        "character_native_buffer_growths_total":buffer_growth_total,
        "character_crop_area_pixels_p95":percentile(crop_area_samples,.95),
        "character_cache_hits_total":cache_hits_total,
        "character_cache_misses_total":cache_misses_total,
        "fighter_0_body_us_p95":percentile(fighter_body_samples[0],.95),
        "fighter_1_body_us_p95":percentile(fighter_body_samples[1],.95),
        "fighter_0_native_raster_us_p95":percentile(fighter_native_samples[0],.95),
        "fighter_1_native_raster_us_p95":percentile(fighter_native_samples[1],.95),
        "fighter_0_attachment_us_p95":percentile(fighter_attachment_samples[0],.95),
        "fighter_1_attachment_us_p95":percentile(fighter_attachment_samples[1],.95),
        "fighter_0_raster_wall_us_p95":percentile(fighter_raster_wall_samples[0],.95),
        "fighter_1_raster_wall_us_p95":percentile(fighter_raster_wall_samples[1],.95),
        "fighter_0_crop_us_p95":percentile(fighter_crop_samples[0],.95),
        "fighter_1_crop_us_p95":percentile(fighter_crop_samples[1],.95),
        "fighter_0_body_pixels_p95":percentile(fighter_pixels_samples[0],.95),
        "fighter_1_body_pixels_p95":percentile(fighter_pixels_samples[1],.95),
        "fighter_0_sample_tests_p95":percentile(fighter_sample_tests_samples[0],.95),
        "fighter_1_sample_tests_p95":percentile(fighter_sample_tests_samples[1],.95),
        "fighter_0_crop_area_pixels_p95":percentile(fighter_crop_area_samples[0],.95),
        "fighter_1_crop_area_pixels_p95":percentile(fighter_crop_area_samples[1],.95),
        "fighter_0_bridge_us_p95":percentile(fighter_bridge_samples[0],.95),
        "fighter_1_bridge_us_p95":percentile(fighter_bridge_samples[1],.95),
        "fighter_0_shape_rows_us_p95":percentile(fighter_shape_rows_samples[0],.95),
        "fighter_1_shape_rows_us_p95":percentile(fighter_shape_rows_samples[1],.95),
        "fighter_0_make_parts_us_p95":percentile(fighter_make_parts_samples[0],.95),
        "fighter_1_make_parts_us_p95":percentile(fighter_make_parts_samples[1],.95),
        "fighter_0_appearance_us_p95":percentile(fighter_appearance_samples[0],.95),
        "fighter_1_appearance_us_p95":percentile(fighter_appearance_samples[1],.95),
        "fighter_0_shape_selection_us_p95":percentile(fighter_shape_selection_samples[0],.95),
        "fighter_1_shape_selection_us_p95":percentile(fighter_shape_selection_samples[1],.95),
        "fighter_0_raster_attempt_frames":fighter_raster_frames[0],
        "fighter_1_raster_attempt_frames":fighter_raster_frames[1],
        "fighter_0_smear_frames":fighter_smear_frames[0],
        "fighter_1_smear_frames":fighter_smear_frames[1],
        "fighter_0_other_non_raster_frames":fighter_other_non_raster_frames[0],
        "fighter_1_other_non_raster_frames":fighter_other_non_raster_frames[1],
        "fighter_0_cache_hits_total":fighter_cache_hits_total[0],
        "fighter_1_cache_hits_total":fighter_cache_hits_total[1],
        "fighter_0_cache_misses_total":fighter_cache_misses_total[0],
        "fighter_1_cache_misses_total":fighter_cache_misses_total[1],
        "fighter_0_bridge_cache_hits_total":fighter_bridge_cache_hits_total[0],
        "fighter_1_bridge_cache_hits_total":fighter_bridge_cache_hits_total[1],
        "fighter_0_bridge_cache_misses_total":fighter_bridge_cache_misses_total[0],
        "fighter_1_bridge_cache_misses_total":fighter_bridge_cache_misses_total[1],
        "fighter_0_native_buffer_growths_total":fighter_buffer_growth_total[0],
        "fighter_1_native_buffer_growths_total":fighter_buffer_growth_total[1],
        "combined_presentation_us_p95":percentile(total_samples,.95),
        "combined_original_active_presentation_us_p95":percentile(active_total_samples,.95),
        "performance_distributions":{
            "idle_presentation":distribution(idle_presentation_samples),
            "idle_body":distribution(idle_body_samples),
            "idle_fx":distribution(idle_fx_samples),
            "movement_presentation":distribution(movement_presentation_samples),
            "movement_body":distribution(movement_body_samples),
            "movement_fx":distribution(movement_fx_samples),
            "attack_presentation":distribution(attack_presentation_samples),
            "attack_body":distribution(attack_body_samples),
            "attack_fx":distribution(attack_fx_samples),
            "hit_presentation":distribution(hit_presentation_samples),
            "hit_bridge":distribution(hit_bridge_samples),
            "hit_make_parts":distribution(hit_make_parts_samples),
            "hit_smoke":distribution(hit_smoke_samples),
            "hit_original":distribution(hit_original_samples),
            "trade_presentation":distribution(trade_presentation_samples),
            "trade_body":distribution(trade_body_samples),
            "trade_fx":distribution(trade_fx_samples),
            "trade_bridge":distribution(trade_bridge_samples),
            "trade_make_parts":distribution(trade_make_parts_samples),
            "trade_smoke":distribution(trade_smoke_samples),
            "trade_original":distribution(trade_original_samples),
            "combined_presentation":distribution(total_samples),
            "combined_original_active_presentation":distribution(active_total_samples),
            "character_body":distribution(body_samples),
            "character_view_body":distribution(character_view_body_samples),
            "character_bridge":distribution(bridge_samples),
            "character_shape_rows":distribution(shape_rows_samples),
            "character_make_parts":distribution(make_parts_samples),
            "character_appearance":distribution(appearance_samples),
            "character_smoke":distribution(character_smoke_samples),
            "character_composer_render":distribution(character_composer_samples),
            "character_smoke_composite":distribution(character_smoke_composite_samples),
            "character_native_raster":distribution(native_raster_samples),
            "character_raster_wall":distribution(raster_wall_samples),
            "character_crop":distribution(crop_samples),
            "stage_original_active":distribution(original_samples),
            "stage_original_draw":distribution(original_draw_samples),
            "fighter_0_bridge":distribution(fighter_bridge_samples[0]),
            "fighter_1_bridge":distribution(fighter_bridge_samples[1]),
            "fighter_0_make_parts":distribution(fighter_make_parts_samples[0]),
            "fighter_1_make_parts":distribution(fighter_make_parts_samples[1]),
            "fighter_0_shape_rows":distribution(fighter_shape_rows_samples[0]),
            "fighter_1_shape_rows":distribution(fighter_shape_rows_samples[1])
        },
        "viewport_capture_available":viewport_image!=null,
        "trade_viewport_capture_available":trade_viewport_available,
        "airborne_seen":airborne_seen,
        "presentation_error":scene.character_vfx_reason,
        "output_size":[792,420]
    }
    check(primary_runtime.compiled==primary_compiled_before,"Character smoke evaluation leaves compiled presets immutable")
    var file:=FileAccess.open(output.path_join("unified_character_vfx_metrics.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(metrics))
    file.close()
    print("UNIFIED_CHARACTER_VFX ",JSON.stringify(metrics))
    scene.queue_free()
    quit(0 if failures.is_empty() else 1)
