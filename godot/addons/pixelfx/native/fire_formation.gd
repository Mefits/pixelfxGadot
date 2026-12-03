extends RefCounted
## Experimental directed fire formation. Presentation-only, no combat state.
## A: advected implicit field. B: tapered branch graph + field union.
## C: persistent heat transported in a bounded Eulerian grid.
## All three use the existing PixelFX Painter, not sprite assets.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const W:int=180
const H:int=88
const SOURCE=Vector2(12,44)
const LENGTH:float=144.0
const ON:int=6
const OFF:int=102
const RISE_SPEED:float=2.35
const NAMES=["implicit_field","branch_graph","advected_heat"]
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
    return SOURCE.y+u*5.*_wave(x,t,seed*.031)-u*u*12.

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
        var width:float=(3.4+19.*pow(maxf(0.,sin(PI*clampf(u,0.,1.))),.72))*(1.+.13*_wave(x,ts,2.1))
        var life:float=1.-_smooth(.70,1.10,u)
        for sy in range(maxi(1,int(cy-width-13.)),mini(H-1,int(cy+width+13.))):
            var dy:float=float(sy)-cy
            # Domain warping: large rolling folds plus smaller downstream ripples.
            var bend:float=(2.0+5.0*u)*sin(x*.128-dy*.31-ts*.29+seed*.017)
            var edge:float=3.0*sin(x*.31+dy*.39-ts*.48)+1.2*sin(x*.68-dy*.71-ts*.62)
            var d:float=absf(dy+bend)/(maxf(2.,width+edge))
            var pocket:float=.77+.23*sin(x*.13+dy*.24-ts*.37+1.6*sin(dy*.22+x*.064-ts*.17))
            var v:float=(1.-pow(clampf(d,0.,1.5),1.35))*pocket*life*gate*1.34
            field[sy*W+sx]=maxf(0.,v)
    return field

func _stamp(field:PackedFloat32Array,pt:Vector2,r:float,h:float)->void:
    if h<.025 or r<.2:return
    var rr:float=r*r
    for y in range(maxi(1,floori(pt.y-r)),mini(H-1,ceili(pt.y+r)+1)):
        for x in range(maxi(1,floori(pt.x-r)),mini(W-1,ceili(pt.x+r)+1)):
            var d:float=Vector2(x,y).distance_squared_to(pt)/rr
            if d>=1.:continue
            var idx:int=y*W+x
            var v:float=h*(1.-d)
            # Smooth-ish union without piling identical stamp intensities up.
            field[idx]=maxf(field[idx],v)

func _branch(t:int)->PackedFloat32Array:
    var field:=PackedFloat32Array()
    field.resize(W*H)
    var ts:float=float(t)
    # Continuous wide trunk, with moving asymmetric profile and taper.
    for n in range(145):
        var x:float=float(n)
        var u:float=x/LENGTH
        var r:float=3.2+15.*pow(maxf(0.,sin(PI*u)),.82)
        r*=1.+.13*_wave(x,ts,1.7)
        var h:float=(1.34-.50*u)*_gate(x,t)
        _stamp(field,Vector2(SOURCE.x+x,_center(x,ts)),r,h)
    # Five connected tongues, each rooted on the current trunk.
    # Root, span and deflection are unequal; tip rotates and splits outward.
    for j in range(5):
        var root:float=18.+float(j)*18.
        var span:float=50.+13.*sin(float(j)*1.73+seed*.019)
        var sign_y:float=-1. if j%2==0 else 1.
        var angle:float=sign_y*(15.+7.*sin(float(j)*2.1+ts*.08))
        var cy:float=_center(root,ts)
        for n in range(42):
            var q:float=float(n)/41.
            var x:float=root+span*q
            var bend:float=angle*pow(q,.92)+sign_y*9.*sin(q*PI)*sin(q*4.5-ts*.19+j)
            var y:float=cy+bend+(_center(x,ts)-_center(root,ts))*.5
            var r:float=lerpf(9.5,1.0,pow(q,.75))*(1.+.12*sin(q*9.-ts*.23+j))
            var h:float=(1.03-.31*q)*_gate(x,t)
            _stamp(field,Vector2(SOURCE.x+x,y),r,h)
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
            var cy:float=_center(float(x)-SOURCE.x,t)
            var dy:float=float(y)-cy
            var vx:float=2.6+.5*sin(float(x)*.13+float(y)*.17-t*.14)
            var vy:float=clampf(dy*.034,-.65,.65)-.20+(.32+.8*u)*sin(float(x)*.15-t*.19+dy*.19)
            var h:float=_sample(heat,float(x)-vx,float(y)-vy)
            # Cooling accelerates toward the head and the cooler outer region.
            h*=.992-.012*u-.005*minf(1.,absf(dy)/22.)
            if time_tick>=ON and time_tick<OFF:
                var dx:float=(float(x)-SOURCE.x-3.)/5.5
                var yy:float=(float(y)-SOURCE.y)/4.3
                var q:float=dx*dx+yy*yy
                if q<1.:h=maxf(h,1.42*(1.-q)*(.94+.06*sin(t*.4)))
            next_heat[y*W+x]=h
    var old:PackedFloat32Array=heat
    heat=next_heat
    next_heat=old
    time_tick+=1

func draw(p,variant:int,t:int)->void:
    p.clear()
    var f:PackedFloat32Array
    match variant:
        0:f=_field(t)
        1:f=_branch(t)
        _:f=heat
    _paint_heat(p,f)
    # No extra sparks in R0: compare the actual formation mechanism in isolation.
