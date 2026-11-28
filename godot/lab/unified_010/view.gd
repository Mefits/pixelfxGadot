extends RefCounted
const Studio=preload("res://lab/hybrid_studio.gd")
const Body=preload("res://lab/body_ankle_069.gd")
const Depth=preload("res://lab/arm_depth_090.gd")
const Hand=preload("res://lab/aura_study_003/hand.gd")
const Aura=preload("res://lab/aura_study_001/aura.gd")
const Painter=preload("res://addons/pixelfx/native/painter.gd")
const Profiles=preload("res://lab/ability_study_001/profiles.gd")
const Drive=preload("res://lab/motion_stylization/acceleration_signal.gd")
const Shape=preload("res://lab/motion_stylization/directional_shape.gd")
const SCALE:int=3
const WIDTH:int=792
const HEIGHT:int=360
const FLOOR:int=300
var body=Body.new(2)
var render_rigs:Array=[Body.make_rig(),Body.make_rig()]
var drives:Array=[Drive.new(),Drive.new()]
var shapes:Array=[Shape.new(),Shape.new()]
var stylized:bool=false
var smear_count:int=0
var raster
var native_aura
var hands:Array=[Hand.new(),Hand.new()]
var ink=Painter.new(Aura.WIDTH,Aura.HEIGHT)
var enabled:bool=true
var body_us:int=0
var fx_us:int=0
var camera_mid:float=0.

func _init():
    if ClassDB.class_exists("PixelFXBodyRaster"):raster=ClassDB.instantiate("PixelFXBodyRaster")
    if ClassDB.class_exists("PixelFXAuraRaster"):native_aura=ClassDB.instantiate("PixelFXAuraRaster")

func reset()->void:
    for d in drives:
        d.reset()
        d.onset_level=.35
    smear_count=0

func update_motion_fx(w)->void:
    for i in 2:
        var p=w.players[i]
        var action:String=w.actors[i].action
        var limb:String=""
        var allowed:bool=false
        if w.bank.has(action) and w.presentation_phase(i)=="NORMAL":
            var marks:Dictionary=w.bank[action].markers
            for k in marks:
                for marker in marks[k]:
                    var anchor:String=marker.get("anchor","")
                    if marker.get("kind","")!="strike" or not (anchor.begins_with("hand_") or anchor.begins_with("foot_")):continue
                    if p.age>0 and p.age-1<int(k) and w.freeze==0:
                        limb=anchor
                        allowed=true
                        break
                if allowed:break
        var local:Vector2=p.rig.point(limb) if allowed else Vector2.ZERO
        var world:Vector2=w.tip(i,limb) if allowed else Vector2.ZERO
        drives[i].sample(w.tick,action+":"+str(p.serial) if allowed else "",limb,allowed,local,world)

func offset()->Vector2:
    return Vector2(float(WIDTH)/2./SCALE-camera_mid,float(FLOOR)/SCALE)

func render(w)->Image:
    if raster==null or native_aura==null:return null
    update_motion_fx(w)
    var start:int=Time.get_ticks_usec()
    var out:=Image.create(WIDTH,HEIGHT,false,Image.FORMAT_RGBA8)
    out.fill(Color("#24313d"))
    out.fill_rect(Rect2i(0,FLOOR,WIDTH,2),Color("#83949c"))
    out.fill_rect(Rect2i(0,FLOOR+2,WIDTH,HEIGHT-FLOOR-2),Color("#19252f"))
    camera_mid=(w.root_x(0)+w.root_x(1))*.5
    var sources:Array=[]
    var positions:Array=[]
    for i in 2:
        var p=w.players[i]
        var parts:Array
        if w.presentation_phase(i) in ["FALL","DOWN","RECOVERY"]:
            var pose:Dictionary=w.presentation_pose(i)
            var rr=render_rigs[i]
            rr.evaluate(pose)
            parts=body.make(rr.points,pose.angles,rr.rotations.head)
        else:
            parts=body.make(p.rig.points,p.final_pose.angles,p.rig.rotations.head)
        if enabled and stylized and w.presentation_phase(i)=="NORMAL":
            parts=shapes[i].build(parts,drives[i],true,1.85)
            if shapes[i].changed:smear_count+=1
        Depth.apply(parts,p.style)
        for k in [0,2,3,8,9]:parts[k].material_id=1 if i==0 else 3
        for k in [5,6,7,11,12,13,15,17]:parts[k].material_id=2
        var q:Dictionary=raster.render(Studio.CFG,parts)
        if not q.get("ok",false):return null
        var im:=Image.create_from_data(q.width,q.height,false,Image.FORMAT_RGBA8,q.rgba)
        var ox:int=240
        if i==1:
            im.flip_x()
            ox=239
        var pos:=Vector2i(roundi((w.root_x(i)+offset().x)*SCALE)-ox,FLOOR-219+roundi(float(w.actors[i].y)*SCALE))
        out.blend_rect(im,Rect2i(0,0,im.get_width(),im.get_height()),pos)
        sources.append(im)
        positions.append(pos)
    body_us=Time.get_ticks_usec()-start
    start=Time.get_ticks_usec()
    if enabled:
        for i in 2:
            var q:Dictionary=w.casts[i].get("geometry",{})
            if q.is_empty():continue
            var hand=hands[i]
            hand.build_geometry(q,offset())
            if hand.growth<.025:continue
            var im:Image=sources[i]
            var pos:Vector2i=positions[i]
            var hip:Vector2=w.point(i,"hips")+offset()
            var cfg:=PackedFloat64Array([Aura.WIDTH,Aura.HEIGHT,SCALE,im.get_width(),im.get_height(),pos.x,pos.y,float(FLOOR)/SCALE,hip.x,w.facing(i),w.tick,0.,2.3,.085])
            var result:Array=native_aura.render(out.get_data(),im.get_data(),hand.seed.color,hand.detail.color,cfg)
            if result.size()!=3:return null
            out=Image.create_from_data(WIDTH,HEIGHT,false,Image.FORMAT_RGBA8,result[0])
        # Existing ability geometry, purely presentation. No second contact.
        ink.clear()
        for e in w.entities:
            if e.spent:continue
            var p:Dictionary=Profiles.DATA[e.attack]
            var g:Dictionary=p.interaction
            var a:Vector2=w.tip(e.owner,p.motion.anchor)+offset()
            if e.detached:
                a=Vector2(e.p)+offset()
                var tail:Vector2=a-Vector2(w.facing(e.owner)*10.,0.)
                ink.beam(tail.x,tail.y,a.x,a.y,4.,0xffff9b38)
                ink.circle(a.x,a.y,g.radius,0xffffbd65)
                ink.circle(a.x,a.y,g.radius*.55,0xfff8ffff)
            elif g.kind=="blade" and e.age>=g.first and e.age<=g.last:
                var hand:Vector2=w.tip(e.owner,p.motion.anchor)
                var b:Vector2=w.blade_end(hand,w.point(e.owner,str(p.motion.anchor).replace("hand_","elbow_")),w.facing(e.owner),g.length)+offset()
                ink.beam(a.x,a.y,b.x,b.y,g.radius*2.,0xfff1a16b)
                ink.beam(a.x,a.y,b.x,b.y,maxf(1.,g.radius),0xfff6ffff)
            elif g.kind=="hand" and e.age>=g.first and e.age<=g.last:
                ink.circle(a.x,a.y,g.radius,0xff67d5ff)
        # A short event-based impact accent. Not a persistent hitbox.
        for k in range(maxi(0,w.contacts.size()-8),w.contacts.size()):
            var ev:Dictionary=w.contacts[k]
            var age:int=w.tick-int(ev.tick)
            if ev.result not in ["hit","block","parry"] or age>6:continue
            var a:Vector2=Vector2(ev.point)+offset()
            var col:int=0xffe0f1ff if ev.result=="block" else 0xff78c7ff
            for j in 7:
                var b:Vector2=a+Vector2.from_angle(float(j)*TAU/7.)*(3.+age*1.6)
                ink.line(a.x,a.y,b.x,b.y,col,maxf(.1,1.-age/7.))
        var rgb:=Image.create_from_data(Aura.WIDTH,Aura.HEIGHT,false,Image.FORMAT_RGBA8,ink.rgba_bytes())
        rgb.resize(WIDTH,HEIGHT,Image.INTERPOLATE_NEAREST)
        out.blend_rect(rgb,Rect2i(0,0,WIDTH,HEIGHT),Vector2i.ZERO)
    fx_us=Time.get_ticks_usec()-start
    return out
