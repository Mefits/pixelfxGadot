extends RefCounted
## Immutable sampled G20 kick. No runtime motion integrator or contact resolver.
const Seq=preload("res://lab/spatial_lab/spatial_kick_014.gd")
const Profile=preload("res://lab/spatial_lab/spatial_kick_profile_014.gd")
const Entry=preload("res://lab/spatial_lab/spatial_motion_entry.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Body=preload("res://lab/spatial_lab/spatial_body.gd")
const PartsCache=preload("res://lab/unified_motion/spatial_parts_cache.gd")
const Support=preload("res://lab/spatial_lab/spatial_support.gd")
var frames:Array=[]
var marker:int=-1
var rig=FK.new()
var body=Body.new()
var _parts_cache=PartsCache.new()
var error:String=""

func bake(art:Dictionary,mode:int=2,idle_phase:int=17)->bool:
    _parts_cache.clear()
    frames=[]
    error=""
    marker=-1
    if mode<1 or mode>3:return false
    var seq=Seq.new()
    seq.setup(art,mode,idle_phase)
    for t in range(Seq.PRE+seq.attack_end+Seq.RECOVERY+1):
        var q:Dictionary=seq.step(t)
        if not q.accepted:
            error="Rejected source sample %d"%t
            frames=[]
            return false
        if t<Seq.PRE:continue
        var s:Dictionary=seq.current.duplicate(true)
        s.support_side=q.side
        s.support_error=q.anchor_error
        frames.append(s)
    marker=Profile.HIT_TICKS[mode]
    return true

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
    return [{"kind":"strike","anchor":"foot_near"}] if age==marker else []
