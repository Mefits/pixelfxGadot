extends RefCounted
## Shared authoring settings within the one workspace user://.
## Only UI edits write; simulation reads an explicit validated copy.
const Jump=preload("res://lab/jump_control.gd")
const Tuning=preload("res://lab/attack_tuning.gd")
static var path:String="user://unified_workshop.cfg"
static func load_jump()->Dictionary:
    var f:=ConfigFile.new()
    if f.load(path)!=OK:return Jump.DEFAULTS.duplicate(true)
    var v=f.get_value("motion","jump",{})
    return v if v is Dictionary else Jump.DEFAULTS.duplicate(true)

static func write_jump(value:Dictionary)->void:
    var f:=ConfigFile.new()
    f.load(path)
    f.set_value("motion","jump",value)
    if f.save(path)!=OK:push_warning("Unable to save T/C jump settings")

static func bind_jump(panel)->void:
    var d:Dictionary=load_jump()
    for k in panel.sliders:
        panel.sliders[k].set_value_no_signal(float(d.get(k,Jump.DEFAULTS[k])))
        panel.update_value(panel.sliders[k].value,k)
    for k in panel.sliders:
        panel.sliders[k].value_changed.connect(func(_v):write_jump(panel.settings()))

static func load_attacks()->Array:
    var f:=ConfigFile.new()
    if f.load(path)!=OK:return [Tuning.defaults(false),Tuning.defaults(true)]
    var a=f.get_value("motion","attacks",[])
    if not a is Array or a.size()!=2 or not a[0] is Dictionary or not a[1] is Dictionary:return [Tuning.defaults(false),Tuning.defaults(true)]
    return [Tuning.normalize(a[0],false),Tuning.normalize(a[1],true)]

static func write_attacks(value:Array)->void:
    var f:=ConfigFile.new()
    f.load(path)
    f.set_value("motion","attacks",value)
    if f.save(path)!=OK:push_warning("Unable to save T/C attack settings")

static func bind_attacks(panel)->void:
    panel.profiles=load_attacks()
    panel.load_profile()
    panel.settings_changed.connect(func():write_attacks(panel.profiles))
