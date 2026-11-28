extends SceneTree
const TICKS:int=330

func _initialize()->void:call_deferred("run")

func read_json(path:String)->Dictionary:
    var file:=FileAccess.open(path,FileAccess.READ)
    if file==null:return {}
    var value:Variant=JSON.parse_string(file.get_as_text())
    file.close()
    return value if value is Dictionary else {}

func run()->void:
    var dir:String=OS.get_user_data_dir().path_join("unified-process-replay")
    DirAccess.make_dir_recursive_absolute(dir)
    var authority_path:String=dir.path_join("authority.json")
    var replay_path:String=dir.path_join("replay.json")
    var godot:String=OS.get_executable_path()
    var project:String=ProjectSettings.globalize_path("res://")
    var script:String="res://tests/unified_process_replay_worker.gd"
    var output:Array=[]
    var code:int=OS.execute(godot,["--headless","--path",project,"--script",script,"--","authority",authority_path],output,true)
    if code!=0:
        push_error("Authority child process failed: "+str(code)+" "+str(output))
        quit(1)
        return
    var authority:Dictionary=read_json(authority_path)
    if authority.is_empty() or authority.get("states",[]).size()!=TICKS:
        push_error("Authority process produced an incomplete trace")
        quit(1)
        return
    output=[]
    code=OS.execute(godot,["--headless","--path",project,"--script",script,"--","replay",authority_path,replay_path],output,true)
    if code!=0:
        push_error("Replay child process failed: "+str(code)+" "+str(output))
        quit(1)
        return
    var replay:Dictionary=read_json(replay_path)
    var failures:Array[String]=[]
    print("WORKSHOP_TRACE ",JSON.stringify({"jumps":authority.jumps,"contacts":authority.contacts,"fx_readonly":authority.fx_readonly}))
    if authority.jumps.size()!=4 or not authority.jumps.any(func(j):return int(j[1])==0 and str(j[2])=="first") or not authority.jumps.any(func(j):return int(j[1])==1 and str(j[2])=="first") or not authority.jumps.any(func(j):return int(j[1])==1 and str(j[2])=="second"):failures.append("actual double jump and both fighter free jumps absent")
    if authority.contacts.map(func(e):return e.attack)!=["workshop_k_0","workshop_l_1","air_cross","avatar_fist"]:failures.append("actual F4, free-jump Air Cross and Aura markers absent")
    if authority.contacts.size()>=2 and (authority.contacts[0].tick!=99 or authority.contacts[1].tick!=161):failures.append("edited F4 timing not exercised")
    if authority.contacts.size()==4 and authority.contacts[2].result!="hit":failures.append("free JumpControl Air Cross did not use the single Combat resolver")
    if not authority.fx_readonly:failures.append("FX mutated simulation")
    if replay.is_empty():failures.append("replay process produced no result")
    else:
        if int(replay.pid)==int(authority.pid):failures.append("child processes were not independent")
        if int(replay.same_state_mismatches)!=0:failures.append("independent-process state hashes differ")
        if int(replay.same_event_mismatches)!=0:failures.append("independent-process events differ")
        if int(replay.late_state_mismatches)!=0:failures.append("late-input resimulation state hashes differ")
        if int(replay.late_event_mismatches)!=0:failures.append("late-input resimulation events differ")
        if not bool(replay.pre_late_snapshot_matches):failures.append("pre-late snapshot differs between processes")
        if not bool(replay.late_input_changes_prediction):failures.append("late input did not change predicted state")
        if not bool(replay.late_resim_final_matches):failures.append("late resimulation did not converge")
    print("UNIFIED_PROCESS_REPLAY ",JSON.stringify({"ticks":TICKS,"authority_pid":authority.get("pid",-1),"replay_pid":replay.get("pid",-1),"same_state_mismatches":replay.get("same_state_mismatches",-1),"same_event_mismatches":replay.get("same_event_mismatches",-1),"late_state_mismatches":replay.get("late_state_mismatches",-1),"late_event_mismatches":replay.get("late_event_mismatches",-1),"pre_late_snapshot_matches":replay.get("pre_late_snapshot_matches",false),"late_input_changes_prediction":replay.get("late_input_changes_prediction",false),"late_resim_final_matches":replay.get("late_resim_final_matches",false),"down_log":authority.get("down",[]),"failures":failures}))
    quit(0 if failures.is_empty() else 1)
