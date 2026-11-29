extends SceneTree
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const SpatialBody=preload("res://lab/spatial_lab/spatial_body.gd")
const Body=preload("res://lab/body_ankle_069.gd")
const Training=preload("res://lab/training_control.gd")
const Depth=preload("res://lab/arm_depth_090.gd")
const CharacterView=preload("res://lab/character_vfx/view.gd")
const CFG={"width":480,"height":270,"origin":[240,219],"density":3,"ink":0xff000000,"outline":3,"light":[-.48,-.64,.6],"seams":false,"debug":true,"materials":[[0xffe6ded7,0xffbdb3a8,0xff9e9081,0xff746759],[0xffa09d74,0xff827d50,0xff656139,0xff4a4628],[0xff655a4c,0xff50473b,0xff3c342c,0xff29231e],[0xff7278e2,0xff4c53bb,0xff35398b,0xff27265c]]}
var failures:Array[String]=[]
var raster
var out:String
var min_pixels:int=2147483647
var max_primitives:int=0
var max_normal_error:float=0.
var min_iou:float=1.
var cases:int=0
var parity_cases:int=0
var rgba_cases:int=0
var crop_cases:int=0
var depth_mismatch_cases:int=0
var sample_mismatch_cases:int=0
var spatial_triangle_mismatch_cases:int=0
var geometry_mismatch_cases:int=0
var max_geometry_delta:float=0.
var max_position_delta:float=0.
var max_normal_delta:float=0.
var first_geometry_mismatch:Array=[]
var max_depth_delta:float=0.
var max_depth_diff_pixels:int=0
var total_depth_diff_pixels:int=0
var depth_delta_samples:Array[float]=[]
var depth_diff_coverage_mismatches:int=0
var depth_diff_rgba_mismatches:int=0
var depth_mismatch_positions:Array=[]
var max_sample_delta:int=0
var overlap_probe_done:bool=false
var overlap_probe:Dictionary={}
var reference_make_samples:Array[int]=[]
var native_make_samples:Array[int]=[]
var reference_render_samples:Array[int]=[]
var native_render_samples:Array[int]=[]
var reference_primitive_samples:Array[int]=[]
var native_primitive_samples:Array[int]=[]
var crop_view
func _initialize()->void:call_deferred("run")
func check(ok:bool,msg:String)->void:
    if not ok and not failures.has(msg):failures.append(msg)
func render(parts:Array)->Dictionary:
    return render_config(CFG,parts)
func render_config(config:Dictionary,parts:Array)->Dictionary:
    var q:Dictionary=raster.render(config,parts)
    check(q.get("ok",false),"native render "+str(q.get("error","")))
    return q
func render_geometry(parts:Array)->Dictionary:
    var config:Dictionary=CFG.duplicate(true)
    config.debug_spatial_geometry=true
    return render_config(config,parts)
func image(q:Dictionary)->Image:
    return Image.create_from_data(q.width,q.height,false,Image.FORMAT_RGBA8,q.rgba)
func write(q:Dictionary,name:String)->void:
    if q.get("ok",false):check(image(q).save_png(out.path_join(name))==OK,"save "+name)
func inspect(parts:Array)->void:
    max_primitives=maxi(max_primitives,parts.size())
    check(parts.size()<=512,"native primitive budget")
    for p in parts:
        check(int(p.part_id)>=1 and int(p.part_id)<=19,"stable ownership")
        var expected:int=1 if int(p.part_id)-1 in [0,2,3,8,9] else (2 if int(p.part_id)-1 in [5,6,7,11,12,13,15,17] else 0)
        check(p.material_id==expected,"stable material")
        if p.type!="triangle":continue
        for key in ["na","nb","nc"]:
            var n:=Vector3(p[key][0],p[key][1],p[key][2])
            var error:float=absf(n.length()-1.)
            max_normal_error=maxf(max_normal_error,error)
            check(n.is_finite() and error<.00001,"unit normal")
func overlap_test()->void:
    var p:Dictionary={"part_id":3,"material_id":1,"profile":2.,"sections":[[0.,2.,2.,2.,0.],[1.,2.,2.,2.,0.]]}
    var near:Array=[]
    var far:Array=[]
    # Exactly camera-aligned tube: analytic loft rejects zero XY length,
    # but the spatial caps must cover the center with positive front Z.
    SpatialBody.loft(near,p,Vector3(0,-20,1),Vector3(0,-20,8),Basis.IDENTITY,2)
    p.part_id=9
    SpatialBody.loft(far,p,Vector3(0,-20,-8),Vector3(0,-20,-1),Basis.IDENTITY,2)
    var a:Dictionary=render(far+near)
    var b:Dictionary=render(near+far)
    if not a.get("ok",false) or not b.get("ok",false):return
    var center:int=(int(CFG.origin[1])-20*int(CFG.density))*int(CFG.width)+int(CFG.origin[0])
    check(a.part[center]==3 and b.part[center]==3,"front owns overlap regardless submission order")
    check(absf(a.depth[center]-8.)<.0001,"end-on cap front Z")
    check(a.part==b.part and a.depth==b.depth,"order-invariant non-tied surfaces")
    check(a.body_pixels>30,"end-on visible area")
    write(a,"end-on.png")
func spatial_loft_validation_test()->void:
    var part:Dictionary={"part_id":3,"material_id":1,"profile":2.,"sections":[[0.,2.,2.,2.,0.],[1.,2.,2.,2.,0.]]}
    var descriptors:Array=[]
    SpatialBody.spatial_loft(descriptors,part,Vector3(0,-20,1),Vector3(0,-20,8),Basis.IDENTITY,2)
    var valid:Dictionary=render(descriptors)
    check(valid.get("ok",false) and int(valid.get("body_pixels",0))>0,"native spatial_loft descriptor parses and rasterizes")
    var bad_basis:Array=descriptors.duplicate(true)
    bad_basis[0].basis[0]=2.
    check(not raster.render(CFG,bad_basis).get("ok",false),"spatial_loft rejects non-orthonormal Basis")
    var bad_count:Array=descriptors.duplicate(true)
    bad_count[0].count=1
    check(not raster.render(CFG,bad_count).get("ok",false),"spatial_loft rejects invalid ring count")
    var missing_count:Array=descriptors.duplicate(true)
    missing_count[0].erase("count")
    check(not raster.render(CFG,missing_count).get("ok",false),"spatial_loft rejects missing ring count")
func compare_mask(a:Dictionary,b:Dictionary)->float:
    var union_count:int=0
    var intersection:int=0
    for i in a.part.size():
        if a.part[i]>0 or b.part[i]>0:union_count+=1
        if a.part[i]>0 and b.part[i]>0:intersection+=1
    return float(intersection)/maxi(1,union_count)
func percentile(samples:Array,p:float)->int:
    if samples.is_empty():return 0
    var sorted:Array=samples.duplicate()
    sorted.sort()
    return int(sorted[clampi(int(ceil(float(sorted.size())*p))-1,0,sorted.size()-1)])
func percentile_float(samples:Array,p:float)->float:
    if samples.is_empty():return 0.
    var sorted:Array=samples.duplicate()
    sorted.sort()
    return float(sorted[clampi(int(ceil(float(sorted.size())*p))-1,0,sorted.size()-1)])
func changed_pixels(a:Image,b:Image)->int:
    if a.get_size()!=b.get_size():return -1
    var left:PackedByteArray=a.get_data()
    var right:PackedByteArray=b.get_data()
    var changed:int=0
    for i in range(0,left.size(),4):
        if left[i]!=right[i] or left[i+1]!=right[i+1] or left[i+2]!=right[i+2] or left[i+3]!=right[i+3]:changed+=1
    return changed
func check_exact_render(reference:Dictionary,native:Dictionary,label:String)->bool:
    if not reference.get("ok",false) or not native.get("ok",false):return false
    var pixels:int=changed_pixels(image(reference),image(native))
    if pixels==0:rgba_cases+=1
    check(pixels==0,label+" byte-identical RGBA (changed pixels="+str(pixels)+")")
    check(reference.part==native.part,label+" exact part/depth ownership")
    var depth_diff:int=0
    var depth_delta:float=0.
    var reference_rgba:PackedByteArray=reference.rgba
    var native_rgba:PackedByteArray=native.rgba
    for i in reference.depth.size():
        var delta:float=absf(float(reference.depth[i])-float(native.depth[i]))
        if delta>0.:
            depth_diff+=1
            depth_delta=maxf(depth_delta,delta)
            depth_delta_samples.append(delta)
            total_depth_diff_pixels+=1
            if reference.part[i]!=native.part[i]:depth_diff_coverage_mismatches+=1
            var byte_index:int=i*4
            if reference_rgba[byte_index]!=native_rgba[byte_index] or reference_rgba[byte_index+1]!=native_rgba[byte_index+1] or \
                reference_rgba[byte_index+2]!=native_rgba[byte_index+2] or reference_rgba[byte_index+3]!=native_rgba[byte_index+3]:
                depth_diff_rgba_mismatches+=1
            if depth_mismatch_positions.size()<12:depth_mismatch_positions.append([i%int(CFG.width),i/int(CFG.width)])
    max_depth_diff_pixels=maxi(max_depth_diff_pixels,depth_diff)
    max_depth_delta=maxf(max_depth_delta,depth_delta)
    if depth_diff>0:depth_mismatch_cases+=1
    check(depth_diff==0,label+" exact depth buffer (changed="+str(depth_diff)+", max_delta="+str(depth_delta)+")")
    check(reference.material==native.material and reference.tone==native.tone,label+" exact material/tone buffers")
    var sample_delta:int=abs(int(reference.sample_tests)-int(native.sample_tests))
    max_sample_delta=maxi(max_sample_delta,sample_delta)
    if sample_delta>0:sample_mismatch_cases+=1
    check(sample_delta==0,label+" exact raster sample count (reference="+str(reference.sample_tests)+", native="+str(native.sample_tests)+")")
    return pixels==0 and reference.part==native.part and depth_diff==0 and \
        reference.material==native.material and reference.tone==native.tone and reference.sample_tests==native.sample_tests
func check_spatial_geometry(reference_parts:Array,native:Dictionary,label:String)->bool:
    var expected:=PackedFloat64Array()
    for p in reference_parts:
        if p.type!="triangle":continue
        for key in ["a","b","c","na","nb","nc"]:
            var v:Vector3=p[key]
            expected.append(v.x)
            expected.append(v.y)
            expected.append(v.z)
    var actual:PackedFloat64Array=native.get("spatial_geometry",PackedFloat64Array())
    var expected_triangles:int=int(expected.size()/18)
    var actual_triangles:int=int(actual.size()/18)
    var first:Array=[]
    var changed:int=0
    var position_delta:float=0.
    var normal_delta:float=0.
    for i in mini(expected.size(),actual.size()):
        if expected[i]==actual[i]:continue
        changed+=1
        var delta:float=absf(expected[i]-actual[i])
        if i%18<9:position_delta=maxf(position_delta,delta)
        else:normal_delta=maxf(normal_delta,delta)
        if first.is_empty():first=[int(i/18),i%18,expected[i],actual[i]]
    max_position_delta=maxf(max_position_delta,position_delta)
    max_normal_delta=maxf(max_normal_delta,normal_delta)
    var max_delta:float=maxf(position_delta,normal_delta)
    if expected_triangles!=actual_triangles or changed>0:
        geometry_mismatch_cases+=1
        max_geometry_delta=maxf(max_geometry_delta,max_delta)
        if first_geometry_mismatch.is_empty():first_geometry_mismatch=[label,expected_triangles,actual_triangles,first]
    var geometry_ok:bool=expected_triangles==actual_triangles and position_delta<=1e-15 and normal_delta<=2e-7
    check(geometry_ok,label+" generated triangle order/geometry tolerance (triangles="+str(expected_triangles)+"/"+str(actual_triangles)+", changed_components="+str(changed)+", max_position_delta="+str(position_delta)+", max_normal_delta="+str(normal_delta)+")")
    return geometry_ok
func depth_overlap_probe(reference_parts:Array,native_parts:Array,reference:Dictionary,native:Dictionary,label:String)->void:
    if overlap_probe_done or not reference.get("ok",false) or not native.get("ok",false):return
    var selected:int=-1
    var depth_mismatch:bool=false
    for i in reference.depth.size():
        if reference.part[i]<=0 or reference.part[i]!=native.part[i]:continue
        if selected<0:selected=i
        if reference.depth[i]!=native.depth[i]:
            selected=i
            depth_mismatch=true
            break
    if selected<0:return
    var x:int=selected%int(CFG.width)
    var y:int=selected/int(CFG.width)
    var world_x:float=(float(x)-float(CFG.origin[0]))/float(CFG.density)
    var world_y:float=(float(y)-float(CFG.origin[1]))/float(CFG.density)
    var overlay_depth:float=(float(reference.depth[selected])+float(native.depth[selected]))*.5
    if not depth_mismatch:overlay_depth=float(reference.depth[selected])+.01
    var overlay:Dictionary={"type":"sphere","center":Vector3(world_x,world_y,overlay_depth-.5),
        "radius":.5,"part_id":99,"material_id":3}
    var reference_overlay:Dictionary=raster.render(CFG,reference_parts+[overlay])
    var native_overlay:Dictionary=raster.render(CFG,native_parts+[overlay])
    check(reference_overlay.get("ok",false) and native_overlay.get("ok",false),label+" depth overlap probe renders")
    var reference_wins:bool=reference_overlay.get("ok",false) and reference_overlay.part[selected]==99
    var native_wins:bool=native_overlay.get("ok",false) and native_overlay.part[selected]==99
    var overlay_rgba_diff:int=-1
    if reference_overlay.get("ok",false) and native_overlay.get("ok",false):
        overlay_rgba_diff=changed_pixels(image(reference_overlay),image(native_overlay))
    overlap_probe={"label":label,"depth_mismatch":depth_mismatch,"pixel":[x,y],
        "reference_depth":reference.depth[selected],"native_depth":native.depth[selected],"overlay_depth":overlay_depth,
        "reference_overlay_wins":reference_wins,"native_overlay_wins":native_wins,
        "rgba_diff_after_overlay":overlay_rgba_diff}
    overlap_probe_done=true
    check(reference_wins==native_wins and overlay_rgba_diff==0,label+" next overlapping primitive/depth test remains identical")
func check_crop(parts:Array,full:Dictionary,label:String)->void:
    if not full.get("ok",false):return
    var config:Dictionary=CFG.duplicate(true)
    var bounds:Rect2i=crop_view.crop_bounds(parts,config)
    check(bounds.has_area(),label+" crop has area")
    if not bounds.has_area():return
    var cropped_config:Dictionary=config.duplicate(true)
    cropped_config.width=bounds.size.x
    cropped_config.height=bounds.size.y
    cropped_config.origin=[float(config.origin[0])-bounds.position.x,float(config.origin[1])-bounds.position.y]
    var cropped:Dictionary=render_config(cropped_config,parts)
    if not cropped.get("ok",false):return
    var composed:=Image.create(int(CFG.width),int(CFG.height),false,Image.FORMAT_RGBA8)
    composed.blit_rect(image(cropped),Rect2i(Vector2i.ZERO,bounds.size),bounds.position)
    var pixels:int=changed_pixels(image(full),composed)
    check(pixels==0,label+" crop preserves full-canvas RGBA (changed pixels="+str(pixels)+")")
    crop_cases+=1
func write_pair(reference:Dictionary,native:Dictionary,name:String)->void:
    if not reference.get("ok",false) or not native.get("ok",false):return
    var left:Image=image(reference)
    var right:Image=image(native)
    var sheet:=Image.create(left.get_width()*2,left.get_height(),false,Image.FORMAT_RGBA8)
    sheet.blit_rect(left,Rect2i(Vector2i.ZERO,left.get_size()),Vector2i.ZERO)
    sheet.blit_rect(right,Rect2i(Vector2i.ZERO,right.get_size()),Vector2i(left.get_width(),0))
    check(sheet.save_png(out.path_join(name))==OK,"save parity capture "+name)
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1 or not ClassDB.class_exists("PixelFXBodyRaster"):
        push_error("native PixelFXBodyRaster and output directory required")
        quit(2)
        return
    out=args[0]
    DirAccess.make_dir_recursive_absolute(out)
    raster=ClassDB.instantiate("PixelFXBodyRaster")
    crop_view=CharacterView.new()
    overlap_test()
    spatial_loft_validation_test()
    var f=Training.new()
    var rig=FK.new()
    var skin=SpatialBody.new()
    check(not skin.native_spatial_loft_enabled,"native spatial_loft remains opt-in until full parity acceptance")
    var legacy_body=Body.new(2)
    var poses:Array=[f.walker.pose.duplicate(true)]
    for i in 20:f.step(1,true)
    poses.append(f.walker.pose.duplicate(true))
    for i in 50:f.step(0)
    check(f.press_round_kick(),"legacy L capture starts")
    for i in 13:f.step(0)
    poses.append(f.walker.pose.duplicate(true))
    for i in poses.size():
        var pose:Dictionary=poses[i]
        var old=Body.make_rig()
        old.evaluate(pose)
        var legacy:Array=legacy_body.make(old.points,pose.angles,old.rotations.head)
        Depth.apply(legacy,0.)
        SpatialBody.materials(legacy)
        var control:Dictionary=render(legacy)
        if not control.get("ok",false):continue
        var old_bounds:Rect2i=image(control).get_used_rect()
        check(old_bounds.position.x>0 and old_bounds.end.x<int(CFG.width) and old_bounds.position.y>0 and old_bounds.end.y<int(CFG.height),"legacy control unclipped")
        write(control,"legacy-%d.png"%i)
        var zero:Dictionary={}
        var pose_before:Dictionary=pose.duplicate(true)
        var profiles:Array=skin.shape_rows(pose)
        for step in 17:
            var yaw:int=step*4096
            rig.lift_legacy(pose,yaw)
            var before:Dictionary=rig.joint_xyz.duplicate()
            var started:int=Time.get_ticks_usec()
            var reference_parts:Array=skin.make_from_rows(rig,pose,profiles,1.,1.,false)
            reference_make_samples.append(Time.get_ticks_usec()-started)
            started=Time.get_ticks_usec()
            var parts:Array=skin.make_from_rows(rig,pose,profiles,1.,1.,true)
            native_make_samples.append(Time.get_ticks_usec()-started)
            reference_primitive_samples.append(reference_parts.size())
            native_primitive_samples.append(parts.size())
            inspect(reference_parts)
            inspect(parts)
            check(rig.joint_xyz==before and pose==pose_before,"render does not mutate pose")
            started=Time.get_ticks_usec()
            var reference_result:Dictionary=render(reference_parts)
            reference_render_samples.append(Time.get_ticks_usec()-started)
            started=Time.get_ticks_usec()
            var result:Dictionary=render(parts)
            native_render_samples.append(Time.get_ticks_usec()-started)
            var parity_label:String="pose %d yaw %03d"%[i,roundi(step*22.5)]
            if check_exact_render(reference_result,result,parity_label):parity_cases+=1
            if result.get("ok",false) and reference_result.get("ok",false):
                var geometry_result:Dictionary=render_geometry(parts)
                check_spatial_geometry(reference_parts,geometry_result,parity_label)
                var expected_triangles:int=reference_parts.size()-1
                var actual_triangles:int=int(geometry_result.get("spatial_triangles",-1))
                if actual_triangles!=expected_triangles:spatial_triangle_mismatch_cases+=1
                check(actual_triangles==expected_triangles,parity_label+" exact emitted triangle count (reference="+str(expected_triangles)+", native="+str(actual_triangles)+")")
                depth_overlap_probe(reference_parts,parts,reference_result,result,parity_label)
            var reference_crop:Rect2i=crop_view.crop_bounds(reference_parts,CFG)
            var native_crop:Rect2i=crop_view.crop_bounds(parts,CFG)
            check(native_crop.position.x<=reference_crop.position.x and native_crop.position.y<=reference_crop.position.y and
                native_crop.end.x>=reference_crop.end.x and native_crop.end.y>=reference_crop.end.y,
                "native crop contains reference bounds pose %d yaw %03d"%[i,roundi(step*22.5)])
            if step in [0,4,5,8,12]:
                write_pair(reference_result,result,"parity-pose-%d-yaw-%03d.png"%[i,roundi(step*22.5)])
                if result.get("ok",false):check_crop(parts,result,"pose %d yaw %03d"%[i,roundi(step*22.5)])
            if not result.get("ok",false):continue
            cases+=1
            min_pixels=mini(min_pixels,int(result.body_pixels))
            var bounds:Rect2i=image(result).get_used_rect()
            check(result.body_pixels>100 and bounds.position.x>0 and bounds.end.x<int(CFG.width) and bounds.position.y>0 and bounds.end.y<int(CFG.height),"visible unclipped body")
            if step==0:
                zero=result
                min_iou=minf(min_iou,compare_mask(control,result))
            if step==16:check(result.rgba==zero.rgba and result.part==zero.part,"360 closure exact")
            write(result,"pose-%d-yaw-%03d.png"%[i,roundi(step*22.5)])
        var legacy_after:Dictionary=render(legacy)
        check(legacy_after.get("rgba")==control.rgba and legacy_after.get("part")==control.part,"legacy renderer unchanged by spatial draws")
    # Independent azimuth and chest/shoulder twist, not just rigid yaw.
    rig.evaluate_spatial(poses[0],12345,0.,4096,-2048,{"shoulder_near":16384})
    var twist_profiles:Array=skin.shape_rows(poses[0])
    var twisted_reference:Array=skin.make_from_rows(rig,poses[0],twist_profiles,1.,1.,false)
    var twisted:Array=skin.make_from_rows(rig,poses[0],twist_profiles,1.,1.,true)
    inspect(twisted)
    var twist_reference_result:Dictionary=render(twisted_reference)
    var twist_result:Dictionary=render(twisted)
    if check_exact_render(twist_reference_result,twist_result,"arbitrary yaw + chest/shoulder twist"):parity_cases+=1
    if twist_result.get("ok",false) and twist_reference_result.get("ok",false):
        var twist_geometry_result:Dictionary=render_geometry(twisted)
        check_spatial_geometry(twisted_reference,twist_geometry_result,"arbitrary yaw + chest/shoulder twist")
        var twist_expected_triangles:int=twisted_reference.size()-1
        var twist_actual_triangles:int=int(twist_geometry_result.get("spatial_triangles",-1))
        if twist_actual_triangles!=twist_expected_triangles:spatial_triangle_mismatch_cases+=1
        check(twist_actual_triangles==twist_expected_triangles,"twisted pose exact emitted triangle count")
        depth_overlap_probe(twisted_reference,twisted,twist_reference_result,twist_result,"arbitrary yaw + chest/shoulder twist")
    write(twist_result,"twist.png")
    write_pair(twist_reference_result,twist_result,"parity-twist.png")
    if twist_result.get("ok",false):check_crop(twisted,twist_result,"arbitrary yaw + chest/shoulder twist")
    var report:Dictionary={"cases":cases,"parity_cases":parity_cases,"rgba_cases":rgba_cases,"crop_cases":crop_cases,
        "depth_mismatch_cases":depth_mismatch_cases,"max_depth_diff_pixels_per_case":max_depth_diff_pixels,
        "total_depth_diff_pixels":total_depth_diff_pixels,"depth_delta_p50":percentile_float(depth_delta_samples,.50),
        "depth_delta_p95":percentile_float(depth_delta_samples,.95),"max_depth_delta":max_depth_delta,
        "depth_diff_coverage_mismatches":depth_diff_coverage_mismatches,"depth_diff_rgba_mismatches":depth_diff_rgba_mismatches,
        "depth_mismatch_positions_first_12":depth_mismatch_positions,"sample_mismatch_cases":sample_mismatch_cases,
        "max_sample_delta":max_sample_delta,"spatial_triangle_mismatch_cases":spatial_triangle_mismatch_cases,
        "geometry_mismatch_cases":geometry_mismatch_cases,"max_geometry_delta":max_geometry_delta,
        "max_position_delta":max_position_delta,"max_normal_delta":max_normal_delta,
        "first_geometry_mismatch":first_geometry_mismatch,
        "depth_overlap_probe":overlap_probe,
        "reference_make_us":{"p50":percentile(reference_make_samples,.50),"p95":percentile(reference_make_samples,.95),"p99":percentile(reference_make_samples,.99)},
        "native_make_us":{"p50":percentile(native_make_samples,.50),"p95":percentile(native_make_samples,.95),"p99":percentile(native_make_samples,.99)},
        "reference_render_us":{"p50":percentile(reference_render_samples,.50),"p95":percentile(reference_render_samples,.95),"p99":percentile(reference_render_samples,.99)},
        "native_render_us":{"p50":percentile(native_render_samples,.50),"p95":percentile(native_render_samples,.95),"p99":percentile(native_render_samples,.99)},
        "reference_primitives_p95":percentile(reference_primitive_samples,.95),"native_descriptors_p95":percentile(native_primitive_samples,.95),
        "min_body_pixels":min_pixels,"max_primitives":max_primitives,"max_normal_error":max_normal_error,
        "min_legacy_silhouette_iou":min_iou,"failures":failures}
    check(cases==51,"all 3 x 17 native spatial samples rendered")
    check(rgba_cases==52,"all 51 pose/yaw samples plus twisted arbitrary-yaw have byte-identical RGBA")
    check(crop_cases==16,"all 15 representative pose/yaw crops plus twist reconstruct full-canvas RGBA")
    check(overlap_probe_done or total_depth_diff_pixels==0,"depth mismatch overlap probe executes when depth differs")
    check(parity_cases==52,"all 51 pose/yaw samples plus twisted arbitrary-yaw parity")
    var file:=FileAccess.open(out.path_join("metrics.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(report))
    file.close()
    print("SPATIAL_RASTER_002 ",JSON.stringify(report))
    quit(0 if failures.is_empty() else 1)
