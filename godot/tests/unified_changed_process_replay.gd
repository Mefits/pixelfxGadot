extends SceneTree
## Independent process validation for the new authored / spatial / prone
## paths. Authority creates trusted local snapshots only; no wire format.
const W=preload("res://lab/unified_motion/spatial_world.gd")
const Punch=preload("res://lab/training_punch.gd")
const View=preload("res://lab/unified_010/view.gd")
const CASES:Dictionary={"g20":[22.,90,19],"hook":[52.,90,10],"chain":[26.,105,23],"low":[26.,155,61],"brake":[150.,125,30],"moving_hook":[70.,115,20],"moving_g20":[150.,123,28]}
var failures:Array[String]=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
    if not ok and not failures.has(label):failures.append(label);print("FAIL ",label)
func write_json(path:String,d:Dictionary)->bool:
    var f:=FileAccess.open(path,FileAccess.WRITE)
    if f==null:return false
    f.store_string(JSON.stringify(d))
    f.close()
    return true
func read_json(path:String)->Dictionary:
    var f:=FileAccess.open(path,FileAccess.READ)
    if f==null:return {}
    var d:Variant=JSON.parse_string(f.get_as_text())
    f.close()
    return d if d is Dictionary else {}
func make(id:String):
    var w=W.new(CASES[id][0],true,2,true,1,{},id=="low",{},[{},{}],true,id in ["g20","hook","brake","moving_hook","moving_g20"])
    if id=="chain":
        var docs:Dictionary={}
        for i in 3:docs[i+1]=Punch.default_doc(Punch.IDS[i])
        assert(w.configure_training(docs))
    return w
func pair(id:String,t:int,late:bool=true)->Array:
    var a:Dictionary={}
    var b:Dictionary={}
    match id:
        "g20":
            if t==0:a.action="spatial_g20"
            if t==19:b.guard=late
        "hook":
            if t==0:a.action="spatial_hook"
            if t>=10 and (t!=10 or late):b={"forward":true,"sprint":true}
        "chain":
            if t==0:a.action="workshop_combo_1"
            if t==23 and late:a.action="workshop_combo_2"
            if t==31:a.action="workshop_combo_3"
        "low":
            var route:Dictionary={8:"launch",22:"chase",26:"air_cross",35:"air_pulse",44:"slam",61:W.LowAction}
            if route.has(t) and (t!=61 or late):a.action=route[t]
            if t in [59,60]:a={"forward":true,"sprint":true}
            if t>=125:b.back=true
        "brake":
            if t<22:a={"forward":true,"sprint":true}
            if t==22:a.action="spatial_g20"
            if t==30 and not late:a={"back":true}
        "moving_hook","moving_g20":
            var start:int=20 if id=="moving_hook" else 28
            if t<=start:a={"forward":true,"modifier":true}
            if t==start and late:a.action="spatial_hook" if id=="moving_hook" else "spatial_g20"
            if id=="moving_hook" and t>=36:b={"forward":true,"sprint":true}
    return [a,b]
func state_hash(w)->String:return w.save().hex_encode().sha256_text()
func event_hash(w)->String:return JSON.stringify(w.events).sha256_text()
func authority(id:String)->Dictionary:
    var w=make(id)
    var states:Array=[]
    var events:Array=[]
    var snapshot:String=""
    var mid:String=""
    var mid_at:int=-1
    var late:int=CASES[id][2]
    var v=View.new()
    v.extended=true
    for t in int(CASES[id][1]):
        if t==late:snapshot=Marshalls.raw_to_base64(w.save())
        if mid_at<0 and w.spatial_active(0) and w.spatial_slots[0].get("age",-1)==5:
            mid_at=t
            mid=Marshalls.raw_to_base64(w.save())
        var c:Array=pair(id,t)
        w.step(c[0],c[1])
        # FX/native presentation must not affect authoritative state.
        if t in [4,19,26,40,61,74,100]:
            var old:PackedByteArray=w.save()
            v.enabled=(t%2)==0
            v.stylized=(t%3)==0
            check(v.render(w)!=null,"native render "+id)
            check(old==w.save(),"read-only native render "+id)
        states.append(state_hash(w));events.append(event_hash(w))
    var results:Array=w.contacts.map(func(e):return e.result)
    var expected:Dictionary={"g20":[100,"block"],"hook":[82,"hit"],"chain":[78,"miss"],"low":[49,"hit"],"brake":[100,"miss"],"moving_hook":[82,"hit"],"moving_g20":[100,"miss"]}
    check(w.actors[1].hp==expected[id][0] and not results.is_empty() and results[-1]==expected[id][1],"real contact outcome "+id)
    if id.begins_with("moving_"):
        check(mid_at>=0,"cold moving bridge checkpoint "+id)
    return {"states":states,"events":events,"snapshot":snapshot,"mid":mid,"mid_at":mid_at,"hp":w.actors[1].hp,"contacts":w.contacts,"final":state_hash(w)}
func replay(id:String,a:Dictionary)->Dictionary:
    var same=make(id)
    var predicted=make(id)
    var late:int=CASES[id][2]
    var mismatches:int=0
    var late_mismatches:int=0
    var mid_mismatches:int=0
    var predicted_changed:bool=false
    for t in int(CASES[id][1]):
        if t==late:check(state_hash(predicted)==Marshalls.base64_to_raw(str(a.snapshot)).hex_encode().sha256_text(),"pre-late state "+id)
        var c:Array=pair(id,t)
        same.step(c[0],c[1])
        if state_hash(same)!=a.states[t] or event_hash(same)!=a.events[t]:mismatches+=1
        c=pair(id,t,false)
        predicted.step(c[0],c[1])
        if t>=late and state_hash(predicted)!=a.states[t]:predicted_changed=true
    var restored=make(id)
    restored.restore(Marshalls.base64_to_raw(str(a.snapshot)))
    for t in range(late,int(CASES[id][1])):
        var c:Array=pair(id,t)
        restored.step(c[0],c[1])
        if state_hash(restored)!=a.states[t] or event_hash(restored)!=a.events[t]:late_mismatches+=1
    if int(a.mid_at)>=0:
        var cold=make(id)
        cold.restore(Marshalls.base64_to_raw(str(a.mid)))
        for t in range(int(a.mid_at),int(CASES[id][1])):
            var c:Array=pair(id,t)
            cold.step(c[0],c[1])
            if state_hash(cold)!=a.states[t] or event_hash(cold)!=a.events[t]:mid_mismatches+=1
    check(mismatches==0 and late_mismatches==0 and mid_mismatches==0 and predicted_changed,"independent process replay "+id)
    check(state_hash(restored)==a.final,"late final convergence "+id)
    return {"same":mismatches,"late":late_mismatches,"cold_mid":mid_mismatches,"prediction_changed":predicted_changed,"hp":a.hp,"contacts":a.contacts}
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()>=2 and args[0]=="authority":
        var cases:Dictionary={}
        for id in CASES:cases[id]=authority(id)
        check(write_json(args[1],{"pid":OS.get_process_id(),"cases":cases,"failures":failures}),"write authority")
        quit(0 if failures.is_empty() else 1);return
    if args.size()>=3 and args[0]=="replay":
        var a:Dictionary=read_json(args[1])
        if a.is_empty():quit(2);return
        var cases:Dictionary={}
        for id in CASES:cases[id]=replay(id,a.cases[id])
        check(int(a.pid)!=OS.get_process_id(),"independent processes")
        check(write_json(args[2],{"pid":OS.get_process_id(),"authority_pid":a.pid,"cases":cases,"failures":failures}),"write replay")
        quit(0 if failures.is_empty() else 1);return
    var out:String=args[0] if args.size()==1 else OS.get_user_data_dir().path_join("changed-replay")
    DirAccess.make_dir_recursive_absolute(out)
    var script:String="res://tests/unified_changed_process_replay.gd"
    var common:Array=["--headless","--path",ProjectSettings.globalize_path("res://"),"--script",script,"--"]
    var a_path:String=out.path_join("authority.json")
    var r_path:String=out.path_join("replay.json")
    var output:Array=[]
    var code:int=OS.execute(OS.get_executable_path(),common+["authority",a_path],output,true)
    check(code==0,"authority child "+str(output))
    if code==0:
        output=[]
        code=OS.execute(OS.get_executable_path(),common+["replay",a_path,r_path],output,true)
        check(code==0,"replay child "+str(output))
    var r:Dictionary=read_json(r_path)
    check(not r.is_empty() and r.get("failures",["missing"]).is_empty(),"replay report")
    print("UNIFIED_CHANGED_PROCESS_REPLAY ",JSON.stringify({"report":r,"failures":failures}))
    quit(0 if failures.is_empty() else 1)
