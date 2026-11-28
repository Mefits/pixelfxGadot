extends RefCounted
## Character Lab 0.01: versioned authoring data, never a gameplay profile.
const SHAPE_KEYS=["torso","neck","leg","upper","fore","shoulder","hip","chest","waist","limb","depth","head","hand","foot"]
const MIN_SCALE:float=.70
const MAX_SCALE:float=1.30
const MAX_BYTES:int=16384
const PALETTE=[[0xffe6ded7,0xffbdb3a8,0xff9e9081,0xff746759],[0xffa09d74,0xff827d50,0xff656139,0xff4a4628],[0xff655a4c,0xff50473b,0xff3c342c,0xff29231e]]
const LOOK={"collar":false,"hair":false,"joints":false,"hair_palette":[0xff625346,0xff45382e,0xff30251f,0xff211a17]}

static func look(d:Dictionary)->Dictionary:
    return d.get("appearance",LOOK).duplicate(true)

static func materials(d:Dictionary)->Array:
    var p:Array=d.palette.duplicate(true)
    p.append(look(d).hair_palette)
    return p

static func defaults()->Dictionary:
    var shape:Dictionary={}
    for key in SHAPE_KEYS:shape[key]=1.
    return {"version":1,"id":"control","name":"Control 069","shape":shape,"palette":PALETTE.duplicate(true)}

static func number(v)->bool:
    return (v is int or v is float) and is_finite(float(v))

static func problem(d:Dictionary)->String:
    if not number(d.get("version")) or d.version!=1:return "Unsupported character profile version"
    if d.size()!=5 and not (d.size()==6 and d.has("appearance")):return "Expected version, id, name, shape, palette, optional appearance"
    var id=d.get("id")
    if not id is String or id.length()<1 or id.length()>48:return "Invalid profile id"
    for i in id.length():
        var c:int=id.unicode_at(i)
        if not ((c>=97 and c<=122) or (c>=48 and c<=57) or c==95 or c==45):return "Invalid profile id"
    var label=d.get("name")
    if not label is String or label.strip_edges().is_empty() or label.length()>80:return "Invalid profile name"
    var shape=d.get("shape")
    if not shape is Dictionary or shape.size()!=SHAPE_KEYS.size():return "Expected complete shape"
    for key in SHAPE_KEYS:
        var v=shape.get(key)
        if not number(v) or float(v)<MIN_SCALE or float(v)>MAX_SCALE:return "Invalid shape: "+key
    var palette=d.get("palette")
    if not palette is Array or palette.size()!=3:return "Expected three material palettes"
    for row in palette:
        if not row is Array or row.size()!=4:return "Expected four packed colors per material"
        for color in row:
            if not number(color) or float(color)<0. or float(color)>4294967295. or float(color)!=floor(float(color)):return "Invalid packed uint32 color"
    if d.has("appearance"):
        var a=d.appearance
        if not a is Dictionary or a.size()!=4:return "Invalid appearance"
        for key in ["hair","collar","joints"]:
            if not a.get(key) is bool:return "Invalid appearance: "+key
        var ramp=a.get("hair_palette")
        if not ramp is Array or ramp.size()!=4:return "Invalid hair palette"
        for color in ramp:
            if not number(color) or float(color)<0. or float(color)>4294967295. or float(color)!=floor(float(color)):return "Invalid hair color"
    return ""

static func load_profile(path:String)->Dictionary:
    var f:=FileAccess.open(path,FileAccess.READ)
    if f==null or f.get_length()>MAX_BYTES:return {}
    var parsed=JSON.parse_string(f.get_as_text())
    if not parsed is Dictionary or not problem(parsed).is_empty():return {}
    parsed.version=1
    for key in SHAPE_KEYS:parsed.shape[key]=float(parsed.shape[key])
    for row in parsed.palette:
        for i in row.size():row[i]=int(row[i])
    if parsed.has("appearance"):
        for i in 4:parsed.appearance.hair_palette[i]=int(parsed.appearance.hair_palette[i])
    return parsed

# Save a new profile atomically enough for this single-writer studio.
# Reject existing IDs, including an interrupted prior staging file.
static func persist(path:String,d:Dictionary)->Error:
    if not problem(d).is_empty():return ERR_INVALID_DATA
    var staging:String=path+".tmp"
    if FileAccess.file_exists(path) or FileAccess.file_exists(staging):return ERR_ALREADY_EXISTS
    var f:=FileAccess.open(staging,FileAccess.WRITE)
    if f==null:return FileAccess.get_open_error()
    f.store_string(JSON.stringify(d,"  ",true,true))
    var err:Error=f.get_error()
    f.close()
    if err!=OK or load_profile(staging).is_empty():
        DirAccess.remove_absolute(staging)
        return ERR_FILE_CORRUPT
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(staging)
        return ERR_ALREADY_EXISTS
    err=DirAccess.rename_absolute(staging,path)
    if err!=OK:DirAccess.remove_absolute(staging)
    return err

static func unit_shape(shape:Dictionary)->bool:
    for key in SHAPE_KEYS:
        if float(shape[key])!=1.:return false
    return true
