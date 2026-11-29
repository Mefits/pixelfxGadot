extends SceneTree
const R=preload("res://addons/pixelfx/original_runtime.gd")
const P=preload("res://addons/pixelfx/native/painter.gd")
func _initialize() -> void:
    call_deferred("_run")
func _run() -> void:
    var a=R.new()
    var b=R.new()
    var batch=R.new()
    if not a.open() or not b.open() or not batch.open() or not b.set_acceleration(true) or not b.has_draw_many() or not batch.has_draw_many():
        push_error("Original acceleration unavailable")
        quit(1)
        return
    var cases: Array=JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/original.json"))
    var bad:int=0
    var frames:int=0
    var batch_frames:int=0
    var act_reject_tested:bool=false
    for c in cases:
        var opts:Dictionary={"x":c.x,"y":c.y,"seed":(int(str(c.id).hash()) & 0x7fffffff)}
        var ha:int=a.create(c.id,opts,c.mode)
        var hb:int=b.create(c.id,opts,c.mode)
        var ha2:int=0
        var hc1:int=0
        var hc2:int=0
        if c.mode=="fx":
            var opts2:Dictionary=opts.duplicate()
            opts2.x=float(opts2.get("x",0.))+17.
            opts2.y=float(opts2.get("y",0.))+9.
            opts2.seed=int(opts.get("seed",1))+1
            ha2=a.create(c.id,opts2,"fx")
            hc1=batch.create(c.id,opts,"fx")
            hc2=batch.create(c.id,opts2,"fx")
        if ha==0 or hb==0:
            quit(1)
            return
        if c.mode=="fx" and (ha2==0 or hc1==0 or hc2==0):
            quit(1)
            return
        var p=P.new(int(c.w),int(c.h))
        var q=P.new(int(c.w),int(c.h))
        var at:int=0
        var ta:Array[float]=[]
        var tb:Array[float]=[]
        for f in c.frames:
            while at<int(f.index):
                if not a.update(ha,1.0/30.0) or not b.update(hb,1.0/30.0):
                    quit(1)
                    return
                if c.mode=="fx" and (not a.update(ha2,1.0/30.0) or not batch.update(hc1,1.0/30.0) or not batch.update(hc2,1.0/30.0)):
                    quit(1)
                    return
                at+=1
            p.clear()
            q.clear()
            var start:int=Time.get_ticks_usec()
            if not a.draw(ha,p,"",c.mode=="act"):
                push_error(a.error)
                quit(1)
                return
            ta.append((Time.get_ticks_usec()-start)/1000.0)
            start=Time.get_ticks_usec()
            if not b.draw(hb,q,"",c.mode=="act"):
                push_error(b.error)
                quit(1)
                return
            tb.append((Time.get_ticks_usec()-start)/1000.0)
            if p.color!=q.color or p.light!=q.light:
                bad+=1
                print("Native host mismatch ",c.id," frame ",f.index)
            if c.mode=="fx":
                p.ox=17
                p.oy=9
                q.ox=17
                q.oy=9
                for layer in ["back","front",""]:
                    p.clear()
                    q.clear()
                    for pixel in range(0,p.color.size(),97):
                        p.color[pixel]=0x00123456
                        q.color[pixel]=0x00123456
                        p.light[pixel]=0x00010203
                        q.light[pixel]=0x00010203
                    if not a.draw(ha,p,layer,false,false) or not a.draw(ha2,p,layer,false,false):
                        push_error("Sequential Original draw failed "+c.id+" "+layer+" "+a.error)
                        quit(1)
                        return
                    if not batch.draw_many(PackedInt32Array([hc1,hc2]),q,layer):
                        push_error("Batched Original draw failed "+c.id+" "+layer+" "+batch.error)
                        quit(1)
                        return
                    if p.color!=q.color or p.light!=q.light:
                        bad+=1
                        print("Original batch mismatch ",c.id," layer ",layer," frame ",f.index)
                    batch_frames+=1
            frames+=1
        if c.mode=="act" and not act_reject_tested:
            var hact:int=batch.create(c.id,opts,"act")
            var hfx_options:Dictionary={"x":57.,"y":39.,"seed":31337}
            var hfx:int=batch.create("impacts/hit-spark",hfx_options.duplicate(),"fx")
            var href:int=a.create("impacts/hit-spark",hfx_options.duplicate(),"fx")
            var reject_p=P.new(180,120)
            var reference_p=P.new(180,120)
            reject_p.ox=17
            reject_p.oy=9
            reference_p.ox=17
            reference_p.oy=9
            for pixel in range(0,reject_p.color.size(),97):
                reject_p.color[pixel]=0x00123456
                reject_p.light[pixel]=0x00010203
                reference_p.color[pixel]=0x00123456
                reference_p.light[pixel]=0x00010203
            var sessions_advanced:bool=hact>0 and hfx>0 and href>0
            if not sessions_advanced:
                bad+=1
                print("Original batch rejection fixture could not create all sessions")
            else:
                for tick in 6:
                    if not a.update(href,1.0/30.0) or not batch.update(hfx,1.0/30.0):
                        bad+=1
                        sessions_advanced=false
                        break
            if sessions_advanced:
                var before_color:PackedInt32Array=reject_p.color.duplicate()
                var before_light:PackedInt32Array=reject_p.light.duplicate()
                var before_state:Dictionary=batch.state(hfx)
                var accepted:bool=batch.draw_many(PackedInt32Array([hact]),reject_p,"front")
                if accepted or reject_p.color!=before_color or reject_p.light!=before_light:
                    bad+=1
                    print("Original batch accepted or mutated an actor session")
                var mixed_actor_accepted:bool=batch.draw_many(PackedInt32Array([hfx,hact]),reject_p,"front")
                if mixed_actor_accepted or reject_p.color!=before_color or reject_p.light!=before_light or batch.state(hfx)!=before_state:
                    bad+=1
                    print("Original batch partially drew before rejecting a later actor session")
                var mixed_invalid_accepted:bool=batch.draw_many(PackedInt32Array([hfx,2147483647]),reject_p,"front")
                if mixed_invalid_accepted or reject_p.color!=before_color or reject_p.light!=before_light or batch.state(hfx)!=before_state:
                    bad+=1
                    print("Original batch partially drew before rejecting a later invalid handle")
                var reference_ok:bool=a.draw(href,reference_p,"front",false,false)
                var batch_ok:bool=batch.draw_many(PackedInt32Array([hfx]),reject_p,"front")
                if not reference_ok or not batch_ok or reference_p.color!=reject_p.color or reference_p.light!=reject_p.light:
                    bad+=1
                    print("Rejected Original batch changed hidden FX state before a later valid draw")
            if href>0:a.destroy(href)
            if hfx>0:batch.destroy(hfx)
            if hact>0:batch.destroy(hact)
            act_reject_tested=true
        ta.sort()
        tb.sort()
        if ta.is_empty() or tb.is_empty():
            bad+=1
            print("Original fixture has no sampled frames ",c.id)
        else:
            var p95_index:int=mini(ta.size()-1,maxi(0,int(ceil(float(ta.size())*.95))-1))
            print("Original Painter host ",c.id," ",c.mode," p95 ms: ",ta[p95_index]," -> ",tb[p95_index])
        a.destroy(ha)
        b.destroy(hb)
        if ha2>0:a.destroy(ha2)
        if hc1>0:batch.destroy(hc1)
        if hc2>0:batch.destroy(hc2)
    if not act_reject_tested:
        bad+=1
        print("Original batch actor rejection fixture was not exercised")
    var mixed_a:PackedInt32Array=PackedInt32Array([
        a.create("impacts/hit-spark",{"x":57.,"y":39.,"seed":101},"fx"),
        a.create("impacts/parry",{"x":96.,"y":62.,"seed":202},"fx")
    ])
    var mixed_batch:PackedInt32Array=PackedInt32Array([
        batch.create("impacts/hit-spark",{"x":57.,"y":39.,"seed":101},"fx"),
        batch.create("impacts/parry",{"x":96.,"y":62.,"seed":202},"fx")
    ])
    var mixed_native:PackedInt32Array=PackedInt32Array([
        b.create("impacts/hit-spark",{"x":57.,"y":39.,"seed":101},"fx"),
        b.create("impacts/parry",{"x":96.,"y":62.,"seed":202},"fx")
    ])
    var native_batch_frames:int=0
    if mixed_a[0]<=0 or mixed_a[1]<=0 or mixed_batch[0]<=0 or mixed_batch[1]<=0 or mixed_native[0]<=0 or mixed_native[1]<=0:
        bad+=1
    else:
        var mix_p=P.new(180,120)
        var mix_q=P.new(180,120)
        var mix_r=P.new(180,120)
        mix_p.ox=17
        mix_p.oy=9
        mix_q.ox=17
        mix_q.oy=9
        mix_r.ox=17
        mix_r.oy=9
        for tick in 12:
            for handle in mixed_a:
                if not a.update(handle,1.0/30.0):bad+=1
            for handle in mixed_batch:
                if not batch.update(handle,1.0/30.0):bad+=1
            for handle in mixed_native:
                if not b.update(handle,1.0/30.0):bad+=1
        for order in [[0,1],[1,0]]:
            for layer in ["back","front",""]:
                mix_p.clear()
                mix_q.clear()
                mix_r.clear()
                for pixel in range(0,mix_p.color.size(),97):
                    mix_p.color[pixel]=0x00123456
                    mix_q.color[pixel]=0x00123456
                    mix_r.color[pixel]=0x00123456
                    mix_p.light[pixel]=0x00010203
                    mix_q.light[pixel]=0x00010203
                    mix_r.light[pixel]=0x00010203
                if not a.draw(mixed_a[order[0]],mix_p,layer,false,false) or not a.draw(mixed_a[order[1]],mix_p,layer,false,false):
                    bad+=1
                    continue
                if not batch.draw_many(PackedInt32Array([mixed_batch[order[0]],mixed_batch[order[1]]]),mix_q,layer):
                    bad+=1
                    continue
                if not b.draw_many(PackedInt32Array([mixed_native[order[0]],mixed_native[order[1]]]),mix_r,layer):
                    bad+=1
                    continue
                if mix_p.color!=mix_q.color or mix_p.light!=mix_q.light or mix_p.color!=mix_r.color or mix_p.light!=mix_r.light:
                    bad+=1
                    print("Mixed Original batch order mismatch ",order," layer ",layer)
                batch_frames+=1
                native_batch_frames+=1
    for handle in mixed_a:a.destroy(handle)
    for handle in mixed_batch:batch.destroy(handle)
    for handle in mixed_native:b.destroy(handle)
    var stats:Dictionary=b.acceleration_stats()
    print("Original Painter native calls: ",stats)
    if int(stats.get("calls",0))<100:
        bad+=1
    print("Original Painter host exact comparison: ",frames," frames; ",bad," failures")
    print("Original batched-vs-sequential exact comparison: ",batch_frames," layer frames")
    print("Original accelerated batched exact comparison: ",native_batch_frames," layer frames")
    quit(0 if bad==0 else 1)
