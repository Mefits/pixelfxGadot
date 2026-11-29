extends Node2D
var time: float=0
var moving: bool=false
var bright: bool=false
var sweep: bool=false
var actor_texture:ImageTexture
var actor_anchors:Dictionary={}
var use_actor:=false
var opposing_actor:=false
var lens:ColorRect

func prepare_surface_preview(preset:Dictionary)->void:
    use_actor=false
    opposing_actor=false
    if lens:lens.hide()
    for layer in preset.layers:
        if not layer.enabled:continue
        if layer.type=="front_fold" and layer.anchor=="target":opposing_actor=true
        if layer.type in preload("res://addons/pixelfx/composer/preset.gd").SURFACES:use_actor=true
    if use_actor and actor_texture==null:_build_actor()
    for layer in preset.layers:
        if layer.type!="lens_core" or not layer.enabled:continue
        var u:=clampf((time-float(layer.start))/float(layer.duration),0.,1.)
        var opening:=smoothstep(.02,.34,u)*(1.-smoothstep(.70,.98,u))
        if opening<=0.:continue
        if not lens:
            lens=ColorRect.new()
            lens.mouse_filter=Control.MOUSE_FILTER_IGNORE
            lens.size=Vector2(240,160)
            var material0:=ShaderMaterial.new()
            material0.shader=preload("res://addons/pixelfx/composer/local_refraction.gdshader")
            lens.material=material0
            add_child(lens)
        lens.material.set_shader_parameter("center",anchor(layer.anchor,time if layer.follow else float(layer.start))+Vector2(layer.x,layer.y))
        lens.material.set_shader_parameter("radius",preload("res://addons/pixelfx/composer/preset.gd").value(layer,"size",u)*opening)
        lens.material.set_shader_parameter("phase",u*TAU)
        lens.show()

func _build_actor()->void:
    var view=preload("res://lab/character_vfx/view.gd").new()
    if not view.setup():return
    var idle=preload("res://lab/spatial_lab/spatial_idle_013.gd").new()
    var rig=preload("res://lab/spatial_lab/spatial_fk.gd").new()
    idle.mode=3
    idle.setup(preload("res://lab/training_control.gd").new().walker.pose)
    idle.idle(0)
    rig.evaluate_spatial(idle.pose,0)
    var prepared:Dictionary=view.bridge.prepare(rig,idle.pose,view.player_profile)
    if prepared.is_empty():return
    var img:=Image.create(view.W*view.SCALE,view.H*view.SCALE,false,Image.FORMAT_RGBA8)
    if not view.body_blit(img,prepared.parts,Vector3(prepared.sockets.hips.position).x,view.player_profile):return
    img.resize(view.W,view.H,Image.INTERPOLATE_NEAREST)
    actor_texture=ImageTexture.create_from_image(img)
    for key in ["chest","hand_near","shoulder_near","shoulder_far","elbow_near","elbow_far"]:
        var pos:Vector3=prepared.sockets[key].position
        actor_anchors[key]=Vector2(pos.x,pos.y)+view.ORIGIN

func actor_offset(t:float)->Vector2:
    return Vector2(-56.+(sin(t*TAU/2.4)*20. if moving else 0.),28.)

func anchor(name: String,t: float) -> Vector2:
    if use_actor and actor_texture:
        if name=="target" and opposing_actor:
            var hand:Vector2=actor_anchors.hand_near+actor_offset(t)
            return Vector2(240.-hand.x,hand.y)
        var key: String="chest" if name=="origin" else ("hand_near" if name=="hand" else name)
        if actor_anchors.has(key):return Vector2(actor_anchors[key])+actor_offset(t)
    var offset: float=sin(t*4)*20 if moving else 0.0
    match name:
        "origin":return Vector2(83+offset,76)
        "hand":
            if moving and sweep:return Vector2(112+sin(t*3.5)*42,76-cos(t*3.5)*23)
            return Vector2(83+offset,76)
        "shoulder_near":return Vector2(70+offset,72)
        "elbow_near":return Vector2(77+offset,67)
        "shoulder_far":return Vector2(68+offset,66)
        "elbow_far":return Vector2(76+offset,74)
        "target":return Vector2(166,76)
    return Vector2(120,80)
func _draw() -> void:
    draw_rect(Rect2(0,0,240,160),Color("#c2c4ba") if bright else Color("#152030"))
    for x in range(0,240,12):draw_line(Vector2(x,0),Vector2(x,160),Color("#344354") if not bright else Color("#aeb2aa"),.5)
    for y in range(0,160,12):draw_line(Vector2(0,y),Vector2(240,y),Color("#344354") if not bright else Color("#aeb2aa"),.5)
    draw_rect(Rect2(0,128,240,32),Color("#344655") if not bright else Color("#929b91"))
    draw_line(Vector2(0,128),Vector2(240,128),Color("#84918f"),1)
    if use_actor and actor_texture:
        for i in range(9):
            var x:=float(i)*32.-12.
            draw_colored_polygon(PackedVector2Array([Vector2(x,128),Vector2(x+7,62+i%3*13),Vector2(x+12,60+i%3*13),Vector2(x+14,128)]),Color("#28394b"))
            draw_line(Vector2(x+7,63+i%3*13),Vector2(x+2,127),Color("#455767"),1.)
        draw_texture(actor_texture,actor_offset(time))
        if opposing_actor:
            draw_set_transform(Vector2(240.,0.),0.,Vector2(-1.,1.))
            draw_texture(actor_texture,actor_offset(time),Color(.84,.81,1.))
            draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
        return
    var h: Vector2=anchor("hand",time)
    var shoulder:Vector2=anchor("shoulder_near",time)
    var elbow:Vector2=anchor("elbow_near",time)
    var far_shoulder:Vector2=anchor("shoulder_far",time)
    var far_elbow:Vector2=anchor("elbow_far",time)
    draw_line(h+Vector2(-13,24),h+Vector2(-13,-13),Color("#588080"),8)
    draw_circle(h+Vector2(-13,-21),6,Color("#588080"))
    draw_line(shoulder,elbow,Color("#83ada5"),3)
    draw_line(elbow,h,Color("#83ada5"),3)
    draw_line(far_shoulder,far_elbow,Color("#588080"),2)
    draw_line(far_elbow,far_shoulder+Vector2(9,8),Color("#588080"),2)
    draw_circle(shoulder,2,Color("#b6d8c7"))
    draw_circle(elbow,2,Color("#b6d8c7"))
    draw_circle(h,2,Color("#b6d8c7"))
    draw_rect(Rect2(h+Vector2(-17,23),Vector2(8,27)),Color("#588080"))
    var target: Vector2=anchor("target",time)
    draw_circle(target,9,Color("#946c66"),false,1)
    draw_line(target-Vector2(0,10),target+Vector2(0,52),Color("#946c66"))
