extends RefCounted
## Experimental directed fire formation. Presentation-only, no combat state.
## R1: fuller implicit field, wider transported heat, heat-driven contours.
## All three use the existing PixelFX Painter, not sprite assets.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const W:int=220
const H:int=112
const SOURCE=Vector2(20,59)
const LENGTH:float=144.0
const ON:int=6
const OFF:int=102
const RISE_SPEED:float=2.35
const NAMES=["dense_field","broad_advection","heat_contours"]
var seed:int=713
var heat:=PackedFloat32Array()
var next_heat:=PackedFloat32Array()
var ramp:Array=[]
var light_color:int
var time_tick:int=0

func _init(s:int=713)->void:
    seed=s
    heat.resize(W*H)
    next_heat.resize(W*H)
    ramp=PAL.fit(["#431326","#82202b","#bf322b","#e95b31","#ff923d","#ffd363","#fff2b0","#fffbe5"],8)
    light_color=PAL.from_hex("#ff752b")

func _smooth(a:float,b:float,v:float)->float:
    var t:float=clampf((v-a)/(b-a),0.,1.)
    return t*t*(3.-2.*t)

func _gate(x:float,t:int)->float:
    var age:float=float(t-ON)-x/RISE_SPEED
    var end_age:float=float(t-OFF)-x/RISE_SPEED
    return _smooth(0.,6.,age)*(1.-_smooth(0.,9.,end_age))

func _wave(x:float,t:float,k:float)->float:
    return sin(x*.095-t*.22+k)+.46*sin(x*.21-t*.35+k*1.6)+.25*sin(x*.39-t*.47+k*2.7)

func _center(x:float,t:float)->float:
    var u:float=clampf(x/LENGTH,0.,1.)
    return SOURCE.y+u*2.2*_wave(x,t,seed*.031)-u*u*7.

func _paint_heat(p,field:PackedFloat32Array)->void:
    # Preserve silhouette via discrete heat bands. Separate modest emissive buffer.
    for y in range(1,H-1):
        for x in range(1,W-1):
            var h:float=field[y*W+x]
            if h<.12:continue
            var k:int=clampi(int((h-.12)/.98*8.),0,7)
            p.put(x,y,int(ramp[k]))
            if k>=4:p.add(x,y,light_color,.08+float(k-4)*.045)

func _field(t:int)->PackedFloat32Array:
    var field:=PackedFloat32Array()
    field.resize(W*H)
    var ts:float=float(t)
    for sx in range(int(SOURCE.x),W-2):
        var x:float=float(sx)-SOURCE.x
        var u:float=x/LENGTH
        if u>1.13:continue
        var gate:float=_gate(x,t)
        if gate<.01:continue
        var cy:float=_center(x,ts)
        var width:float=(5.5+28.*pow(maxf(0.,sin(PI*clampf(u,0.,1.))),.72))*(1.+.095*_wave(x,ts,2.1))
        var life:float=1.-_smooth(.70,1.10,u)
        for sy in range(maxi(1,int(cy-width-13.)),mini(H-1,int(cy+width+13.))):
            var dy:float=float(sy)-cy
            # Domain warping: large rolling folds plus smaller downstream ripples.
            var bend:float=(1.8+3.4*u)*sin(x*.128-dy*.31-ts*.29+seed*.017)
            var edge:float=3.0*sin(x*.31+dy*.39-ts*.48)+1.2*sin(x*.68-dy*.71-ts*.62)
            var d:float=absf(dy+bend)/(maxf(2.,width+edge))
            var pocket:float=.88+.12*sin(x*.13+dy*.24-ts*.37+1.6*sin(dy*.22+x*.064-ts*.17))
            var v:float=(1.-pow(clampf(d,0.,1.5),1.65))*pocket*life*gate*1.24
            field[sy*W+sx]=maxf(0.,v)
    return field

func _sample(f:PackedFloat32Array,x:float,y:float)->float:
    if x<1. or x>W-2 or y<1. or y>H-2:return 0.
    var ix:int=floori(x)
    var iy:int=floori(y)
    var fx:float=x-ix
    var fy:float=y-iy
    var at:int=iy*W+ix
    return lerpf(lerpf(f[at],f[at+1],fx),lerpf(f[at+W],f[at+W+1],fx),fy)

func step()->void:
    # Actual time evolution: transport previous heat by an analytic velocity field,
    # cool, then add heat at a fixed nozzle. No per-frame reset of the field.
    var t:float=float(time_tick)
    next_heat.fill(0.)
    for y in range(1,H-1):
        for x in range(1,W-1):
            var u:float=clampf((float(x)-SOURCE.x)/LENGTH,0.,1.)
            var dx:float=float(x)-SOURCE.x
            var cy:float=SOURCE.y-6.*u*u
            var dy:float=float(y)-cy
            var spread:float=clampf(dy*.021,-.45,.45)*_smooth(0.,.20,u)
            var vx:float=2.45+.32*sin(float(x)*.13+float(y)*.19-t*.12)
            var vy:float=spread-.11
            vx+=.28*sin(dx*.19-t*.23)*cos(dy*.23)
            vy+=.27*cos(dx*.19-t*.23)*sin(dy*.23)
            var h:float=_sample(heat,float(x)-vx,float(y)-vy)
            var mixed:float=(_sample(heat,float(x)-vx,float(y)-vy-.8)+_sample(heat,float(x)-vx,float(y)-vy+.8))*.5
            h=lerpf(h,mixed,.16)
            h*=.996-.008*u-.005*minf(1.,absf(dy)/30.)
            h*=1.-.23*_smooth(132.,182.,dx)
            if time_tick>=ON and time_tick<OFF:
                var nx:float=(dx-3.)/6.0
                var ny:float=(float(y)-SOURCE.y)/8.8
                var q:float=nx*nx+ny*ny
                if q<1.:h=maxf(h,1.52*pow(1.-q,.62)*(.96+.04*sin(t*.4)))
            next_heat[y*W+x]=h
    var old:PackedFloat32Array=heat
    heat=next_heat
    next_heat=old
    time_tick+=1

func _contours(t:int)->PackedFloat32Array:
    var f:=PackedFloat32Array()
    f.resize(W*H)
    var ts:float=float(t)
    for y in range(2,H-2):
        for x in range(2,W-2):
            var dx:float=float(x)-SOURCE.x
            var u:float=clampf(dx/LENGTH,0.,1.)
            var dy:float=float(y)-SOURCE.y
            var local:float=heat[y*W+x]
            var amp:float=lerpf(.5,4.2,u)
            var wx:float=amp*.55*sin(dx*.23+dy*.31-ts*.25)
            var wy:float=amp*(.67*sin(dx*.21-dy*.27-ts*.36)+.33*sin(dx*.47+dy*.49-ts*.49))
            var h:float=_sample(heat,float(x)+wx,float(y)+wy)
            h=lerpf(local,h,.73)
            var texture:float=.91+.09*sin(dx*.15+dy*.32-ts*.31+1.5*sin(dy*.19+dx*.08-ts*.19))
            f[y*W+x]=h*texture
    return f

func draw(p,variant:int,t:int)->void:
    p.clear()
    var f:PackedFloat32Array
    match variant:
        0:f=_field(t)
        1:f=heat
        _:f=_contours(t)
    _paint_heat(p,f)
