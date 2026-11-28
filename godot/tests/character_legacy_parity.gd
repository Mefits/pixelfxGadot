extends SceneTree
var failures:Array[String]=[]
var compared:int=0
var different_images:int=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=3:quit(2);return
    var out:String=args[0]
    var old_dir:String=args[1]
    var new_dir:String=args[2]
    DirAccess.make_dir_recursive_absolute(out)
    var counts:Dictionary={"turn":60,"guard":48,"hook":64}
    for pose in counts:
        for frame in counts[pose]:
            var name:String="%s-%03d.png"%[pose,frame]
            var a:=Image.new()
            var b:=Image.new()
            check(a.load(old_dir.path_join(name))==OK,"load old "+name)
            check(b.load(new_dir.path_join(name))==OK,"load new "+name)
            if a.is_empty() or b.is_empty():continue
            a.convert(Image.FORMAT_RGBA8)
            b.convert(Image.FORMAT_RGBA8)
            check(a.get_width()==1280 and a.get_height()==440,"old dimensions "+name)
            check(b.get_width()==1600 and b.get_height()==440,"new dimensions "+name)
            if a.get_height()!=b.get_height() or a.get_width()+320!=b.get_width():continue
            var ad:PackedByteArray=a.get_data()
            var bd:PackedByteArray=b.get_data()
            var different:bool=false
            for y in a.get_height():
                var old_row:PackedByteArray=ad.slice(y*a.get_width()*4,(y+1)*a.get_width()*4)
                var new_row:PackedByteArray=bd.slice(y*b.get_width()*4,y*b.get_width()*4+a.get_width()*4)
                if old_row!=new_row:
                    different=true
            compared+=1
            if different:different_images+=1
            check(not different,"legacy first four profile pixels differ "+name)
    var report={"old":old_dir,"new":new_dir,"images_compared":compared,"images_different":different_images,"failures":failures}
    var f:=FileAccess.open(out.path_join("legacy-parity.json"),FileAccess.WRITE)
    f.store_string(JSON.stringify(report,"  ",true))
    f.close()
    print("CHARACTER_LEGACY_PARITY ",JSON.stringify(report))
    quit(0 if failures.is_empty() and compared==172 else 1)
