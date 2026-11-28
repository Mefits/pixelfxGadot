extends SceneTree
const World=preload("res://lab/unified_motion/workshop_world.gd")
const View=preload("res://lab/unified_010/view.gd")
const TICKS:int=330
const LATE_TICK:int=25

func commands(t:int,include_late:bool=true)->Array:
    var left:Dictionary={}
    var right:Dictionary={}
    if t==210:left.edge=256;right.edge=256
    if t==224:left.edge=1
    if t==12:right.edge=256
    if t==LATE_TICK and include_late:right.edge=256
    if t==90:left.edge=1024
    if t==150:right.edge=2048
    if t==290:left.edge=512
    return [left,right]

func make_world():
    var w=World.new(26.,true,2,true,1,{},true,{"flight_seconds":.9,"second_height_scale":.65})
    w.configure_workshop_attacks([{"prep_ticks":7,"strike_ticks":3},{"prep_ticks":8,"strike_ticks":4}])
    return w

func state_hash(w)->String:
    return w.save().hex_encode().sha256_text()

func event_hash(w)->String:
    return JSON.stringify(w.events).sha256_text()

func write_json(path:String,data:Dictionary)->bool:
    var file:=FileAccess.open(path,FileAccess.WRITE)
    if file==null:return false
    file.store_string(JSON.stringify(data))
    file.close()
    return true

func _initialize()->void:call_deferred("run")

func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.is_empty() or (args[0]=="authority" and args.size()!=2) or (args[0]=="replay" and args.size()!=3):
        push_error("Expected authority <output> or replay <authority> <output>")
        quit(2)
        return
    var mode:String=args[0]
    if mode=="authority":
        var w=make_world()
        var view=View.new()
        var fx_readonly:bool=true
        var states:Array=[]
        var events:Array=[]
        var snapshot:String=""
        for t in TICKS:
            if t==LATE_TICK:snapshot=Marshalls.raw_to_base64(w.save())
            var pair:Array=commands(t,true)
            w.step(pair[0],pair[1])
            if t>=205:
                var before:PackedByteArray=w.save()
                view.update_motion_fx(w)
                if w.save()!=before:fx_readonly=false
            states.append(state_hash(w))
            events.append(event_hash(w))
        var result:Dictionary={"pid":OS.get_process_id(),"ticks":TICKS,"late_tick":LATE_TICK,"snapshot":snapshot,"states":states,"events":events,"final":state_hash(w),"down":w.knockdown_log.duplicate(true),"jumps":w.jump_log,"contacts":w.contacts,"fx_readonly":fx_readonly}
        quit(0 if write_json(args[1],result) else 3)
        return
    if mode!="replay":
        push_error("Unknown mode "+mode)
        quit(2)
        return
    var source:=FileAccess.open(args[1],FileAccess.READ)
    if source==null:push_error("Authority trace missing");quit(3);return
    var authority:Dictionary=JSON.parse_string(source.get_as_text())
    source.close()
    var same=make_world()
    var same_state_mismatches:int=0
    var same_event_mismatches:int=0
    for t in TICKS:
        var pair:Array=commands(t,true)
        same.step(pair[0],pair[1])
        if state_hash(same)!=authority.states[t]:same_state_mismatches+=1
        if event_hash(same)!=authority.events[t]:same_event_mismatches+=1
    var predicted=make_world()
    var predicted_hash_at_late:String=""
    for t in TICKS:
        if t==LATE_TICK:predicted_hash_at_late=state_hash(predicted)
        var pair:Array=commands(t,false)
        predicted.step(pair[0],pair[1])
    var predicted_final:String=state_hash(predicted)
    var snapshot:PackedByteArray=Marshalls.base64_to_raw(str(authority.snapshot))
    var restored=make_world()
    restored.restore(snapshot)
    var late_state_mismatches:int=0
    var late_event_mismatches:int=0
    for t in range(LATE_TICK,TICKS):
        var pair:Array=commands(t,true)
        restored.step(pair[0],pair[1])
        if state_hash(restored)!=authority.states[t]:late_state_mismatches+=1
        if event_hash(restored)!=authority.events[t]:late_event_mismatches+=1
    var result:Dictionary={"pid":OS.get_process_id(),"authority_pid":authority.pid,"same_state_mismatches":same_state_mismatches,"same_event_mismatches":same_event_mismatches,"late_state_mismatches":late_state_mismatches,"late_event_mismatches":late_event_mismatches,"pre_late_snapshot_matches":predicted_hash_at_late==snapshot.hex_encode().sha256_text(),"late_input_changes_prediction":predicted_final!=str(authority.final),"late_resim_final_matches":state_hash(restored)==str(authority.final),"down_log":restored.knockdown_log.duplicate(true),"final":state_hash(restored)}
    quit(0 if write_json(args[2],result) else 3)
