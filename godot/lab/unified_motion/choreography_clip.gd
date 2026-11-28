extends RefCounted
## Immutable receiver of Choreography001 samples. Original player and hook
## document imported unchanged from dd071e8. No world movement or resolver.
const Player=preload("res://lab/authoring/choreography/player.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Entry=preload("res://lab/spatial_lab/spatial_motion_entry.gd")
const Body=preload("res://lab/spatial_lab/spatial_body.gd")
const PartsCache=preload("res://lab/unified_motion/spatial_parts_cache.gd")
const HOOK="res://lab/authoring/choreography/hook.json"
var frames:Array=[]
var marker:int=-1
var anchor:String=""
var signature:String=""
var error:String=""
var rig=FK.new()
var body=Body.new()
var _parts_cache=PartsCache.new()

func bake(document:Dictionary,now:Dictionary,prior:Dictionary)->bool:
    _parts_cache.clear()
    frames=[]
    marker=-1
    anchor=""
    signature=""
    error=Player.problem(document)
    if not error.is_empty():return false
    if document.events.size()!=1 or document.events[0].kind!="strike" or document.events[0].anchor!=document.effector:
        error="Expected one strike on the authored effector"
        return false
    var p=Player.new()
    if not p.start(document,now.duplicate(true),prior.duplicate(true),0):return false
    for age in p.frames.size():
        if not p.step():
            frames=[]
            error="Original player rejected age %d"%age
            return false
        var s:Dictionary=p.current.duplicate(true)
        s.phase=p.phase
        s.support_side=p.side
        s.support_error=0. if p.side=="air" else Vector3(s.toes[p.side]).distance_to(p.solver.contacts[p.side].anchor)
        s.target_error=p.target_error
        s.markers=p.events.duplicate(true)
        if not p.events.is_empty():
            marker=age
            anchor=p.events[0].joint
        frames.append(s)
    signature=p.signature
    return marker>=0

func sample(age:int)->Dictionary:
    return frames[clampi(age,0,frames.size()-1)].duplicate(true)

func load_frame(age:int)->Dictionary:
    var s:Dictionary=sample(age)
    Entry.write_exact(rig,s)
    return s

func point(age:int,id:String)->Vector2:
    var p:Vector3=frames[clampi(age,0,frames.size()-1)].xyz[id]
    return Vector2(p.x,p.y)

func toe(age:int,side:String)->Vector2:
    var p:Vector3=frames[clampi(age,0,frames.size()-1)].toes[side]
    return Vector2(p.x,p.y)

func parts(age:int)->Array:
    var index:int=clampi(age,0,frames.size()-1)
    var s:Dictionary=frames[index]
    Entry.write_exact(rig,s)
    return _parts_cache.get_parts(index,rig,body,s)

func events(age:int)->Array:
    # The Combat caller owns instance identity and resolves contacts.
    return [{"kind":"strike","anchor":anchor}] if age==marker and marker>=0 else []
