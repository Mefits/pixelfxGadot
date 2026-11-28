extends RefCounted
## Per-clip presentation cache. Only the derived mesh is stored here; source
## samples, events, contact geometry and serialized state are never changed.
## Bound memory and avoid pre-baking expensive meshes at world creation.
const LIMIT:int=16
var entries:Dictionary={}
var recent:Array[int]=[]

func clear()->void:
    entries.clear()
    recent.clear()

static func freeze(value:Variant)->void:
    if value is Array:
        for child in value:freeze(child)
        value.make_read_only()
    elif value is Dictionary:
        for key in value:freeze(value[key])
        value.make_read_only()

func get_parts(index:int,rig,body,sample:Dictionary)->Array:
    if entries.has(index):
        recent.erase(index)
        recent.append(index)
        return entries[index]
    var parts:Array=body.make(rig,sample.pose)
    freeze(parts)
    if recent.size()>=LIMIT:
        entries.erase(recent.pop_front())
    entries[index]=parts
    recent.append(index)
    return parts
