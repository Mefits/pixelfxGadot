extends RefCounted
## Original PixelFX core/sim.js flare, band, crystal, MIT Patch/Hugo Duprez.
const PAL=preload("res://addons/pixelfx/native/palette.gd")
const WHITE: int=0xffffffff

static func flare(p,x: float,y: float,length: float,k: float,ramp: Array) -> void:
    if length<1 or ramp.size()<3:
        return
    var r: Array=PAL.fit(ramp,ramp.size())
    var n: int=r.size()
    for i in range(8):
        var an: float=i*PI/4
        var l: float=length if i%4==0 else (length*.6 if i%2==0 else length*.3)
        var ca: float=cos(an)
        var sa: float=sin(an)
        var d: float=0
        while d<=l:
            var u: float=d/l
            p.dot(x+ca*d,y+sa*d,WHITE if u<.35 else (r[n-2] if u<.7 else r[n-3]),1.0 if u<.6 else k*1.5*(1-u)+.2)
            d+=.5

static func band(p,cx: float,cy: float,radius: float,sy: float,th: float,k: float,ramp: Array,keep: Callable=Callable(),hot: bool=false) -> void:
    if radius<=0 or k<=0 or th<=0 or ramp.size()<4:
        return
    var r: Array=PAL.fit(ramp,ramp.size())
    var n: int=r.size()
    var m: int=int(ceil(radius*TAU*1.2))
    for j in range(m):
        var ang: float=float(j)/m*TAU
        var ca: float=cos(ang)
        var sa: float=sin(ang)
        if keep.is_valid() and not keep.call(ang):
            continue
        var o: float=th
        while o>=0:
            var u: float=o/th
            var col: int=(WHITE if hot else r[n-1]) if u<.15 else (r[n-2] if u<.4 else (r[n-3] if u<.7 else r[n-4]))
            p.dot(cx+ca*(radius-o),cy+sa*(radius-o)*sy,col,k*(1.2 if u<.4 else 1.15-u))
            o-=.5

static func _inside(px: int,py: int,x: float,base: float,h: float,w: float,lean: float) -> bool:
    var u: float=(base-(py+.5))/h
    return u>=0 and u<=1 and absf(px+.5-(x+lean*u))<=w/2*(1-u)+.35

static func _col(r: Array,i: int) -> int:
    return r[maxi(0,r.size()-1-i)]

static func crystal(p,x: float,base: float,h: float,w: float,lean: float,ramp: Array,opts: Dictionary={}) -> void:
    if h<1.5 or ramp.size()<6:
        return
    var r: Array=PAL.fit(ramp,ramp.size())
    var n: int=r.size()
    var a: float=opts.get("a",1.0)
    var top: float=base-h
    var ridge0: float=x-w*.14
    var glint: float=opts.get("glint",-1)
    for py in range(int(floor(top))-1,int(ceil(base))):
        for px in range(int(floor(x-w/2-absf(lean)-2)),int(ceil(x+w/2+absf(lean)+2))+1):
            if not _inside(px,py,x,base,h,w,lean):
                if _inside(px-1,py,x,base,h,w,lean) or _inside(px+1,py,x,base,h,w,lean) or _inside(px,py+1,x,base,h,w,lean) or (_inside(px,py-1,x,base,h,w,lean) and py<base-1):
                    p.dot(px,py,r[0],a)
                continue
            if opts.get("white",false):
                p.dot(px,py,WHITE,a)
                continue
            var u: float=(base-(py+.5))/h
            var rx: float=ridge0+(x+lean-ridge0)*u
            var c: float=x+lean*u
            var hw: float=w/2*(1-u)+.35
            var fx: float=px+.5
            var col: int
            if u>.9:
                col=WHITE
            elif absf(fx-rx)<.55:
                col=_col(r,1)
            elif fx<rx:
                col=_col(r,1) if fx-(c-hw)<1 else (_col(r,2) if (fx-(c-hw))/maxf(1,rx-(c-hw))>.55 else _col(r,3))
            else:
                col=_col(r,mini(n-2,6)) if c+hw-fx<1.2 else (_col(r,5) if (fx-rx)/maxf(1,c+hw-rx)>.5 else _col(r,4))
            if glint>=0 and fx<=rx+.6:
                var g: float=absf(u-glint)
                if g<.05:
                    col=WHITE
                elif g<.1:
                    col=_col(r,1)
            p.dot(px,py,col,a)

## Shared organic volume lobe used by explosion/plume effects.
## Preserve source pixel-centre sampling, true-alpha blend and additive light.
static func lobe(p,x: float,y: float,r: float,fr: Array,sm: Array,fire: float,glow: float,a: float,z: float=0,dark: int=0,style: int=0) -> void:
    if r<0.7 or a<=0.01:
        return
    var n: int=fr.size()
    var m: int=sm.size()
    var back: int=1 if z< -0.35 else 0
    var rim: float=1-minf(0.35,1.6/r)
    var seam: float=1-minf(0.3,1.3/r)
    var soft: float=0.55+0.4*(1-minf(1,a))
    var D: Callable=func(i: int): return sm[mini(m-1,i+back+dark)]
    var pixel: Callable=func(lx: float,ly: float,sx: int,sy: int) -> void:
        var dx: float=(lx-x)/r
        var dy: float=(ly-y)/r
        var d2: float=dx*dx+dy*dy
        if d2>1:
            return
        var d: float=sqrt(d2)
        var nz: float=sqrt(1-d2)
        var sky: float=-0.5*dx-0.66*dy+0.56*nz
        var v: float=fire*(1.32-0.78*d)+0.14*sky*fire
        var c: int=0
        var k: float=0
        var solid: bool=false
        if v>0.44:
            var i: int=mini(n-3,maxi(0,int(floor((1.3-v)*(n-1)*0.78))))
            if d>seam:
                i=mini(6,maxi(4,i+2))
            elif d>seam-0.22:
                i=mini(n-3,i+1)
            c=fr[i]
            k=0.05*fire
            solid=true
        elif style!=0:
            var lam: float=-0.42*dx-0.78*dy+0.46*nz
            if lam>0.66 and d>0.4:
                c=D.call(0)
            elif lam>0.16:
                c=D.call(1)
            elif lam> -0.3:
                c=D.call(2)
            else:
                c=D.call(4 if lam< -0.64 else 3)
                var g: float=glow*(0.6+0.4*dy)
                if g>0.55:
                    c=fr[5 if g>0.8 else 6]
                    k=0.08*g
                elif g>0.34:
                    c=PAL.mix(c,fr[6],0.6)
                elif g>0.16:
                    c=PAL.mix(c,fr[7],0.45)
        else:
            var g: float=glow*(0.82*dy+0.3*nz)
            if g>0.45:
                c=fr[4 if g>0.66 else 5]
                k=0.1*glow
            elif g>0.3:
                c=fr[6]
            elif g>0.2:
                c=fr[7]
            else:
                var s: float=sky*0.5+0.5
                c=D.call(0 if s>0.8 else (1 if s>0.62 else (2 if s>0.42 else (3 if s>0.22 else 4))))
        p.blend_px(sx,sy,c,a if solid or d<=rim else a*soft)
        if k>0:
            p.add(sx,sy,c,k)
    if p.sn!=0 or p.cs!=1:
        p.each(x-r,y-r,x+r,y+r,pixel)
        return
    var ax: float=p.tx+(x-r)*p.mirror
    var bx: float=p.tx+(x+r)*p.mirror
    var sx0: int=maxi(p.ox,int(floor(minf(ax,bx))))
    var sx1: int=mini(p.ox+p.width-1,int(ceil(maxf(ax,bx))))
    var sy0: int=maxi(p.oy,int(floor(p.ty+y-r)))
    var sy1: int=mini(p.oy+p.height-1,int(ceil(p.ty+y+r)))
    for sy in range(sy0,sy1+1):
        var ly: float=sy+0.5-p.ty
        var q: float=(ly-y)/r
        if q*q>=1:
            continue
        var hw: float=r*sqrt(1-q*q)
        var cx: float=p.tx+x*p.mirror
        for sx in range(maxi(sx0,int(floor(cx-hw-0.5))),mini(sx1,int(ceil(cx+hw)))+1):
            pixel.call((sx+0.5-p.tx)*p.mirror,ly,sx,sy)
