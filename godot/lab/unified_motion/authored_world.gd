extends "res://lab/unified_motion/world.gd"
## Opt-in replacement for the existing jab. Compile an M editor document
## once at match creation; never replace the live Kernel or World resolver.
const Asset=preload("res://lab/authoring/asset.gd")
var authoring_error:String=""
var authored_signature:String=""

static func document_problem(d:Dictionary)->String:
    var problem:String=Asset.problem(d)
    if not problem.is_empty():return problem
    if d.kind!="action" or d.id!="jab" or d.get("loop",false) or d.get("training_attack",false) or d.has("walk_role"):
        return "Only a non-looping M jab action is supported"
    if not d.get("release",{}).is_empty():return "Leg release unsupported in this bridge"
    for k in d.keys:
        for channel in k.angles:
            if not channel in Asset.CHANNELS:return "Only upper-body channels supported"
        if k.get("root",[0.,0.])!=[0.,0.]:return "Root track unsupported in this bridge"
    if d.events.size()!=1 or d.events[0].kind!="strike" or not d.events[0].anchor in ["hand_near","hand_far"]:
        return "Exactly one hand strike required"
    if roundi(float(d.events[0].t)*60.)<1:return "Contact must follow action entry"
    for g in d.goals:
        if not str(g.joint).begins_with("hand_") and not str(g.joint).begins_with("elbow_"):
            return "Only arm goals supported"
    return ""

func _init(gap:float=30.,stop_enabled:bool=true,profile:int=2,enabled:bool=true,document:Dictionary={}):
    super(gap,stop_enabled,profile,enabled)
    if document.is_empty():return
    authoring_error=document_problem(document)
    if not authoring_error.is_empty():return
    var asset:Dictionary=Asset.build(document,60)
    authored_signature=asset.signature
    bank.jab=asset.bank.jab
    # The existing kernels share this same bank. Do not rebuild gait,
    # guard, transitions or previous anchors. Goals are scoped to jab.
    for p in players:
        p.bank=bank
        p.art={"programs":{"jab":asset.goals.duplicate(true)},"signature":authored_signature}

func accepts_snapshot(bytes:PackedByteArray)->bool:
    var s:Variant=bytes_to_var(bytes)
    return s is Array and s.size()==3 and s[0]==11 and s[1]==authored_signature and s[2] is PackedByteArray

func save()->PackedByteArray:
    return var_to_bytes([11,authored_signature,super.save()])

func restore(bytes:PackedByteArray)->void:
    if not accepts_snapshot(bytes):
        push_error("Incompatible authored combat snapshot")
        return
    var s:Array=bytes_to_var(bytes)
    super.restore(s[2])
