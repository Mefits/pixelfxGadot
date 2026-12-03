extends "res://addons/pixelfx/native/fire_formation_r1.gd"
## R2: coherent traveling folds for A; local shear eddies for transported D.
## All times are fixed simulation ticks; no frame-time RNG or sprite playback.

func _center(x:float,t:float)->float:
    var u:float=clampf(x/LENGTH,0.,1.)
    return SOURCE.y-u*u*7.+u*1.6*sin((x-RISE_SPEED*t)*.075+seed*.031)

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
        var width:float=5.5+28.*pow(maxf(0.,sin(PI*clampf(u,0.,1.))),.72)
        var life:float=1.-_smooth(.70,1.10,u)
        var phase:float=(x-RISE_SPEED*ts)*.13+seed*.017
        # The two sides have independent large folds. The folds travel downstream
        # with the flow; fine internal detail does not drive the exterior edge.
        var upper:float=width*(1.+.13*sin(phase)+.055*sin(phase*1.8+2.))
        var lower:float=width*(1.+.13*sin(phase+2.4)+.055*sin(phase*1.8-1.))
        for sy in range(maxi(1,int(cy-upper-10.)),mini(H-1,int(cy+lower+10.))):
            var dy:float=float(sy)-cy
            var side_width:float=upper if dy<0. else lower
            var d:float=absf(dy)/maxf(2.,side_width)
            # A broad interior fold that weakens toward the outer boundary.
            var inside:float=maxf(0.,1.-d*d)
            var twist:float=sin(phase*1.17-dy*.18+1.3*sin(phase*.6+dy*.11))
            var v:float=(1.-pow(clampf(d,0.,1.5),1.65))*life*gate*1.17
            v+=inside*.13*twist*life*gate
            field[sy*W+sx]=maxf(0.,v)
    return field

func step()->void:
    # Prescribed shear flow with moving local eddies, cooling and injection.
    # This is a reduced visual transport model, not a Navier-Stokes solver.
    var t:float=float(time_tick)
    next_heat.fill(0.)
    for y in range(1,H-1):
        for x in range(1,W-1):
            var dx:float=float(x)-SOURCE.x
            var u:float=clampf(dx/LENGTH,0.,1.)
            var cy:float=SOURCE.y-6.*u*u
            var dy:float=float(y)-cy
            var a:float=(dx-2.25*t)*.112+seed*.021
            var growth:float=_smooth(8.,45.,dx)*(1.-_smooth(140.,180.,dx))
            var edge:float=exp(-pow((absf(dy)-(7.+10.*u))/10.,2.))
            # Shear forms rolls near both edges; centerline is mostly straight.
            var side:float=1. if dy>=0. else -1.
            var phase:float=a+side*1.13
            var vx:float=2.42+.27*sin(a*.65+dy*.09)
            vx+=growth*edge*.68*cos(phase)*side
            var spread:float=clampf(dy*.020,-.48,.48)*_smooth(0.,.20,u)
            var vy:float=spread-.12+growth*edge*.71*sin(phase)*side
            var h:float=_sample(heat,float(x)-vx,float(y)-vy)
            var mixed:float=(_sample(heat,float(x)-vx,float(y)-vy-.7)+_sample(heat,float(x)-vx,float(y)-vy+.7))*.5
            h=lerpf(h,mixed,.085)
            h*=.996-.008*u-.005*minf(1.,absf(dy)/30.)
            h*=1.-.23*_smooth(132.,182.,dx)
            if time_tick>=ON and time_tick<OFF:
                var nx:float=(dx-3.)/6.0
                var ny:float=(float(y)-SOURCE.y)/9.2
                var q:float=nx*nx+ny*ny
                if q<1.:h=maxf(h,1.52*pow(1.-q,.62)*(.93+.07*sin(t*.24)))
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
            var a:float=(dx-2.25*ts)*.112+seed*.021
            var amp:float=lerpf(.5,4.6,u)
            var wx:float=amp*.62*sin(a+dy*.13)
            var wy:float=amp*(.76*sin(a-dy*.15)+.24*sin(a*1.74+dy*.21))
            var h:float=lerpf(local,_sample(heat,float(x)+wx,float(y)+wy),.72)
            # Broad heat folds move with the stream and are restrained at cool edges.
            var detail:float=sin(a*1.1-dy*.18+1.2*sin(a*.7+dy*.10))
            var interior:float=_smooth(.19,.62,h)
            h*=1.+.20*interior*detail
            f[y*W+x]=maxf(0.,h)
    return f
