extends RefCounted
const Walk=preload("res://lab/walk_control.gd")
const Jump=preload("res://lab/jump_control.gd")
const Snapshot=preload("res://lab/unified_motion/workshop_snapshot.gd")
const Kick=preload("res://lab/sparse_kick.gd")
const Round=preload("res://lab/roundhouse_kick.gd")
var frames:Array=[]
var marker:int=-1
var anchor:String=""
var final_state:Dictionary={}
var contact_window:Array=[]

func bake(source,settings:Dictionary={},roundhouse:bool=false,right_limit:float=INF)->bool:
    frames=[]
    marker=-1
    final_state={}
    var w=Walk.new({},source.profile)
    # Prepared programs are immutable during the clip; retain custom overrides.
    w.programs=source.programs.duplicate(true)
    var j=Jump.new()
    if not Snapshot.restore(w,j,Snapshot.save(source,j)):return false
    var a=Round.new() if roundhouse else Kick.new()
    a.configure(settings)
    var origin:float=w.x
    if not a.start(w,right_limit):return false
    marker=a.hit_tick
    anchor="foot_"+a.side(a.striking)
    contact_window=[a.contact_start(),a.contact_end()]
    capture(w,a,origin)
    while a.active:
        a.step(w,right_limit)
        capture(w,a,origin)
    final_state=Snapshot.save(w,j)
    return true

func capture(w,a,origin:float)->void:
    frames.append({"pose":w.pose.duplicate(true),"paths":w.paths.duplicate(true),"support_load":w.support_load.duplicate(),"root_delta":w.x-origin,"tip":a.strike_tip(w)-Vector2.RIGHT*w.x,"support_leg":a.support_leg,"phase":a.phase_name()})

func sample(age:int)->Dictionary:
    return frames[clampi(age,0,frames.size()-1)].duplicate(true)

func events(age:int)->Array:
    return [{"kind":"strike","anchor":anchor}] if age==marker else []
