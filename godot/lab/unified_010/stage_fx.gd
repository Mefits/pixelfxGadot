extends RefCounted
## Presentation adapter for Unified Combat. Owns only scene nodes and original FX
## handles; World remains the sole authority for contact, damage and movement.
##
## Contract (main thread):
##   setup(parent, combat_sprite) after the centered=false Sprite2D is added.
##   set_environment_enabled(true) / set_original_enabled(true) are independent.
##   reset() on world reset; present(world, view.offset(), view.density,
##       Vector2i(image.get_width(), image.get_height()), view.floor_px) on redraw.
##   The host clears its combat background to transparent when environment_enabled
##   is true. Keep its native body/ability pixels. The original back pass also
##   needs transparency to be visible; the front pass works over either canvas.
##   Both switches default off so existing native capture paths stay unchanged.
##   The host Sprite2D must be axis-aligned with positive scale and no offset.
##   Call present after final camera and sprite placement. No per-render delta.
##   Optional QuickJS backend failure leaves the native combat view usable.
const Arena = preload("res://lab/environment/cosmic_ruins.tscn")
const Original = preload("res://addons/pixelfx/original_runtime.gd")
const Surface = preload("res://addons/pixelfx/native/surface.gd")
const AbilityProfiles = preload("res://lab/ability_study_001/profiles.gd")
const BASE = Vector2(640.,360.)
const BASE_FLOOR: float = 330.
const HZ: float = 60.
const MAX_AGE: int = 60
const MAX_ACTIVE: int = 4
const HIT_ID: String = "impacts/hit-spark"
const PARRY_ID: String = "impacts/parry"
const BLOCK_PALETTE = ["#102344","#24558a","#438cb8","#68bce8","#addefb","#e1f5ff","#ffffff"]

var environment_enabled: bool = false
var original_enabled: bool = false
var composer_fist_enabled: bool = false
var original_available: bool = false
var original_acceleration_enabled: bool = false
var original_error: String = ""
var original_active: int = 0
var original_us: int = 0
var environment_us: int = 0
var contacts_us: int = 0
var original_update_us: int = 0
var original_placement_us: int = 0
var original_draw_us: int = 0
var original_present_us: int = 0
var original_update_calls: int = 0
var original_draw_calls: int = 0
var original_present_calls: int = 0
var original_batch_calls: int = 0
var original_batch_effects: int = 0
var arena
var arena_host: Control
var sprite: Sprite2D
var host: Node2D
var original = Original.new()
var back_surface
var front_surface
var surface_size := Vector2i.ZERO
var instances: Dictionary = {}
var last_tick: int = -1
var last_original_key: PackedByteArray = PackedByteArray()
var last_original_back_visible: bool = false

func setup(parent: Node2D, combat_sprite: Sprite2D) -> void:
    assert(sprite==null and combat_sprite.get_parent()==parent)
    host=parent
    sprite=combat_sprite
    original_available=ClassDB.class_exists("PixelFXOriginal") and FileAccess.file_exists("res://generated/original_bundle.txt")
    if not original_available:
        original_error="Original runtime extension or bundle unavailable"
    if environment_enabled:
        _ensure_arena()
    if original_enabled:
        set_original_enabled(true)

func _ensure_arena() -> void:
    if arena!=null or sprite==null:
        return
    # The clipping host is ordered before the combat sprite, not at a negative
    # global z-index (which would put it behind the scene's own background).
    arena_host=Control.new()
    arena_host.mouse_filter=Control.MOUSE_FILTER_IGNORE
    arena_host.clip_contents=true
    arena_host.z_index=sprite.z_index
    host.add_child(arena_host)
    host.move_child(arena_host,sprite.get_index())
    arena=Arena.instantiate()
    arena.animate=false
    arena_host.add_child(arena)
    # Cosmic Ruins normally fits the entire viewport. Here its existing world
    # container is fitted explicitly to the smaller combat canvas instead.
    var fit=Callable(arena,"_fit")
    if arena.get_viewport().size_changed.is_connected(fit):
        arena.get_viewport().size_changed.disconnect(fit)
    arena.set_process(false)

func set_environment_enabled(value: bool) -> void:
    environment_enabled=value
    if value:
        _ensure_arena()
    if arena_host!=null:
        arena_host.visible=value
        if not value:
            arena.combat_lighting.clear()

func set_original_enabled(value: bool) -> bool:
    original_enabled=value
    if not value:
        _clear_original()
        _reset_original_frame_metrics()
        return true
    if sprite==null:
        return true
    if original.backend==null:
        original_acceleration_enabled=false
        original_available=original.open()
        if not original_available:
            original_error=original.error
            original_enabled=false
            _clear_original()
            _reset_original_frame_metrics()
            return false
        original_error=""
    if not original_acceleration_enabled:
        # Rendering-only opt-in: the native primitive path has exact parity
        # coverage for the hit/parry effects used by this StageFX adapter.
        # Older/portable extensions can decline and keep the JS Painter path.
        original_acceleration_enabled=original.set_acceleration(true)
    return true

func _clear_original() -> void:
    for item in instances.values():
        original.destroy(int(item.handle))
    instances.clear()
    original_active=0
    last_original_key=PackedByteArray()
    last_original_back_visible=false
    if is_instance_valid(back_surface):
        back_surface.hide()
    if is_instance_valid(front_surface):
        front_surface.hide()

func _reset_original_frame_metrics() -> void:
    original_update_us=0
    original_placement_us=0
    original_draw_us=0
    original_present_us=0
    original_update_calls=0
    original_draw_calls=0
    original_present_calls=0
    original_batch_calls=0
    original_batch_effects=0

func reset() -> void:
    _clear_original()
    last_tick=-1
    original_us=0
    environment_us=0
    contacts_us=0
    _reset_original_frame_metrics()
    if is_instance_valid(arena):
        arena.combat_lighting.clear()
        arena.set_time(0.)

func _ensure_surfaces(size: Vector2i) -> void:
    if back_surface==null:
        back_surface=Surface.new()
        back_surface.show_behind_parent=true
        sprite.add_child(back_surface)
        front_surface=Surface.new()
        sprite.add_child(front_surface)
    if surface_size!=size:
        back_surface.configure(size.x,size.y)
        front_surface.configure(size.x,size.y)
        surface_size=size

# Retained authoritative contacts and avatar-fist cast events are the source
# of truth, including after rollback or skipped visual frames. Last four live
# contacts win in log order.
# Contact ticks refer to the step before World increments tick; age zero is
# that step's first presented frame. Use the absolute fixed-tick clock,
# intentionally including hitstop, so late redraw and rollback need no hidden
# history of frozen ticks. The clock never feeds back into World.
func _contacts(w) -> Array:
    var selected: Array = []
    var seen_identity: Dictionary = {}
    var ci: int = w.contacts.size()-1
    var fi: int = w.fist_events.size()-1
    while ci>=0 or fi>=0:
        # Both journals append in fixed-tick order. At equal ticks, consume the
        # resolved contact log first; the fist journal is its duplicate source.
        var from_contact: bool = fi<0 or (ci>=0 and int(w.contacts[ci].get("tick",0))>=int(w.fist_events[fi].get("tick",0)))
        var ev: Dictionary
        if from_contact:
            ev=w.contacts[ci]
            ci-=1
        else:
            ev=w.fist_events[fi]
            fi-=1
        var age: int = int(w.tick)-int(ev.get("tick",w.tick))-1
        if age>=MAX_AGE:
            if from_contact:ci=-1
            else:fi=-1
            continue
        if age<0:continue
        # Aura 0.28 owns its fist and seven authored ability event roles through
        # the shared Composer. Keep Original StageFX for every other combat move.
        var attack:String=str(ev.get("attack",""))
        if (composer_fist_enabled and attack=="avatar_fist") or AbilityProfiles.has_action(attack):continue
        var point: Vector2 = Vector2(ev.get("point",Vector2.ZERO))
        var normal: Vector2=Vector2(ev.get("normal",Vector2(1. if int(ev.get("attacker",-1))==0 else -1.,0.)))
        # Contacts are authoritative over the duplicate fist journal. Dedup by
        # stable event identity first, then use a separate visual key so a
        # corrected result/point/normal replaces the previous presentation.
        var identity:String=str([ev.get("id",""),ev.get("tick",0),ev.get("attacker",-1),ev.get("target",-1),ev.get("attack","")])
        if str(ev.get("id","")).is_empty():identity+=str([ev.get("result",""),point.x,point.y,normal.x,normal.y])
        if seen_identity.has(identity):
            continue
        seen_identity[identity]=true
        if str(ev.get("result","")) not in ["hit","block","parry"] or not point.is_finite():continue
        var key:String=str([identity,ev.get("result",""),point.x,point.y,normal.x,normal.y])
        selected.append({"key":key,"event":ev,"age":age})
        if selected.size()>=MAX_ACTIVE:
            break
    selected.reverse()
    return selected

func _create_event(row: Dictionary) -> Dictionary:
    var ev: Dictionary=row.event
    var at: Vector2=ev.point
    var kind: String=str(ev.result)
    # All chosen upstream effects are actor-free. Their source uses
    # local Y=-height with a local floor of zero; anchor at world ground
    # and pass the authoritative contact height, including aerial contacts.
    var normal: Vector2=ev.get("normal",Vector2(1. if int(ev.attacker)==0 else -1.,0.))
    var flip: bool=normal.x<0.
    var opts: Dictionary={"height":-at.y,"seed":int(str(row.key).hash())&0x7fffffff,"flip":flip}
    var id: String=PARRY_ID if kind=="parry" else HIT_ID
    if kind=="block":
        opts.palette=BLOCK_PALETTE
    var h: int=original.create(id,opts,"fx")
    if h==0:
        original_error=original.error
        return {}
    return {"handle":h,"age":0,"point":at,"flip":flip,"back_layer":original.has_back_layer(h),"duration":60 if kind=="parry" else 30}

func _has_original_handle(handle:int)->bool:
    for item in instances.values():
        if int(item.get("handle",0))==handle:return true
    return false

func _draw_original_handles(handles:PackedInt32Array,painter,layer:String)->bool:
    if handles.is_empty():return true
    var started:int=Time.get_ticks_usec()
    if original.has_draw_many():
        if original.draw_many(handles,painter,layer):
            original_batch_calls+=1
            original_batch_effects+=handles.size()
            original_draw_calls+=handles.size()
            original_draw_us+=Time.get_ticks_usec()-started
            return true
        var batch_error:String=original.error
        _clear_original()
        original_error=batch_error
        original_draw_us+=Time.get_ticks_usec()-started
        return false
    for handle in handles:
        if original.draw(handle,painter,layer,false,false):
            original_draw_calls+=1
        else:
            var draw_error:String=original.error
            _clear_original()
            original_error=draw_error
            original_draw_us+=Time.get_ticks_usec()-started
            return false
    original_draw_us+=Time.get_ticks_usec()-started
    return true

func _present_original(rows: Array, offset: Vector2, density: int, size: Vector2i) -> void:
    _reset_original_frame_metrics()
    if not original_enabled or original.backend==null:
        return
    var desired: Dictionary={}
    for row in rows:
        if int(row.age)<(60 if str(row.event.result)=="parry" else 30):
            desired[row.key]=row
    for key in instances.keys():
        if not desired.has(key) or int(instances[key].age)>int(desired[key].age):
            original.destroy(int(instances[key].handle))
            instances.erase(key)
    if desired.is_empty():
        _clear_original()
        return
    var signature_data:Array=[size,offset,density]
    # Preserve selected contact order in the cache key; two same-tick effects
    # can overlap, so changing their order is a real presentation change.
    for row in rows:
        if not desired.has(row.key):continue
        var ev:Dictionary=row.event
        var normal:Vector2=Vector2(ev.get("normal",Vector2(1. if int(ev.get("attacker",-1))==0 else -1.,0.)))
        signature_data.append([row.key,int(row.age),Vector2(ev.get("point",Vector2.ZERO)),normal,str(ev.get("result",""))])
    var signature:PackedByteArray=var_to_bytes(signature_data)
    if signature==last_original_key and original_active==desired.size() and is_instance_valid(back_surface) and is_instance_valid(front_surface) and back_surface.visible==last_original_back_visible and front_surface.visible==(desired.size()>0):
        return
    _ensure_surfaces(size)
    back_surface.scale=Vector2.ONE*density
    front_surface.scale=Vector2.ONE*density
    back_surface.painter.clear()
    front_surface.painter.clear()
    var complete:bool=true
    var back_handles:PackedInt32Array=PackedInt32Array()
    var front_handles:PackedInt32Array=PackedInt32Array()
    original.error=""
    for row in rows:
        var key: String=row.key
        if not desired.has(key):
            continue
        if not instances.has(key):
            var item: Dictionary=_create_event(row)
            if item.is_empty():
                complete=false
                continue
            instances[key]=item
        var item: Dictionary=instances[key]
        var h: int=int(item.handle)
        var ok: bool=true
        var update_started:int=Time.get_ticks_usec()
        while int(item.age)<int(row.age):
            if not original.update(h,1./HZ):
                ok=false
                break
            item.age=int(item.age)+1
            original_update_calls+=1
        original_update_us+=Time.get_ticks_usec()-update_started
        if ok:
            var at: Vector2=item.point
            var placement_started:int=Time.get_ticks_usec()
            ok=original.placement(h,{"x":at.x+offset.x,"y":at.y+offset.y,"flip":item.flip})
            original_placement_us+=Time.get_ticks_usec()-placement_started
        if ok:
            front_handles.append(h)
            if bool(item.get("back_layer",false)):back_handles.append(h)
        if not ok:
            complete=false
            original_error=original.error
            original.destroy(h)
            instances.erase(key)
    if not _draw_original_handles(back_handles,back_surface.painter,"back"):
        return
    if not front_handles.is_empty():
        var valid_front_handles:PackedInt32Array=PackedInt32Array()
        for h in front_handles:
            if _has_original_handle(h):valid_front_handles.append(h)
        front_handles=valid_front_handles
    if not _draw_original_handles(front_handles,front_surface.painter,"front"):
        return
    original_active=instances.size()
    if original_active>0:
        var present_started:int=Time.get_ticks_usec()
        var has_back_layers:bool=false
        for item in instances.values():
            if bool(item.get("back_layer",false)):
                has_back_layers=true
                break
        if has_back_layers:
            back_surface.present()
            back_surface.show()
            original_present_calls+=1
        else:
            back_surface.hide()
        front_surface.present()
        front_surface.show()
        original_present_calls+=1
        last_original_back_visible=has_back_layers
        original_present_us+=Time.get_ticks_usec()-present_started
    else:
        back_surface.hide()
        front_surface.hide()
        last_original_back_visible=false
    if complete and original_active==desired.size():last_original_key=signature
    else:last_original_key=PackedByteArray()

func _arena_point(point: Vector2, offset: Vector2, density: int, frame_scale: Vector2) -> Vector2:
    return (point+offset)*float(density)/frame_scale

func _present_environment(w, rows: Array, offset: Vector2, density: int, frame: Vector2i, floor_px: int) -> void:
    if not environment_enabled or arena==null:
        return
    arena_host.position=sprite.position
    arena_host.size=Vector2(frame)*sprite.scale
    # Align authored Cosmic Ruins plane y=330 to the authoritative visual
    # floor, and clip the extra bottom margin inside the combat rectangle.
    var frame_scale:=Vector2(float(frame.x)/BASE.x,float(floor_px)/BASE_FLOOR)
    arena.world.position=Vector2.ZERO
    arena.world.scale=frame_scale*sprite.scale
    arena.set_time(float(w.tick)/HZ)
    var lights: Array=[]
    var reach: float=float(density)/frame_scale.x
    for row in rows:
        var age: float=float(row.age)/HZ
        if age>=.28:
            continue
        var ev: Dictionary=row.event
        var kind: String=str(ev.result)
        var power: float=pow(1.-age/.28,2.)
        var tint:=Color("#ffb36b") if kind=="hit" else Color("#9bdbff")
        lights.append({"position":_arena_point(ev.point,offset,density,frame_scale),"radius":38.*reach,"color":tint,"energy":power*.85})
    # Original compatibility API does not expose its internal JS Lights list.
    # These are explicit artistic receiver cues from authoritative geometry,
    # using the existing Environment publisher, not extracted original lights.
    for slot in w.casts.size():
        var geom: Dictionary=w.casts[slot].get("geometry",{})
        if geom.is_empty():
            continue
        var growth: float=clampf(float(geom.get("g",0.)),0.,1.)
        if growth<=.025:
            continue
        lights.append({"position":_arena_point(geom.center,offset,density,frame_scale),"radius":(24.+28.*growth)*reach,"color":Color("#ff934a"),"energy":growth*.62})
    arena.publish_combat_lights([],lights)

func present(w, offset: Vector2, density: int, frame: Vector2i, floor_px: int) -> void:
    original_us=0
    environment_us=0
    contacts_us=0
    _reset_original_frame_metrics()
    if sprite==null or not is_instance_valid(sprite) or density<=0 or frame.x<=0 or frame.y<=0 or floor_px<=0:
        return
    if int(w.tick)<last_tick:
        _clear_original()
    last_tick=int(w.tick)
    if not environment_enabled and not original_enabled:
        return
    var contact_started: int=Time.get_ticks_usec()
    var rows: Array=_contacts(w)
    contacts_us=Time.get_ticks_usec()-contact_started
    var started: int=Time.get_ticks_usec()
    _present_environment(w,rows,offset,density,frame,floor_px)
    environment_us=Time.get_ticks_usec()-started
    started=Time.get_ticks_usec()
    _present_original(rows,offset,density,Vector2i(frame.x/density,frame.y/density))
    original_us=Time.get_ticks_usec()-started
