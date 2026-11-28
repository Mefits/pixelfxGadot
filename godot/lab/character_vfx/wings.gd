extends RefCounted
## Curved, triangulated energy surfaces with stable part IDs in shared native Z.
const S=preload("sockets.gd")
const B=preload("res://lab/spatial_lab/spatial_body.gd")
const PALETTES=[[0xffe4ffac,0xffc8e65b,0xff9caa36,0xff626a26],[0xffefffdd,0xffd7ff9b,0xffb6d653,0xff7c9338]]
static func tri(out:Array,a:Vector3,b:Vector3,c:Vector3,id:int,mat:int)->void:
    var n:Vector3=(b-a).cross(c-a)
    if absf(n.z)<.000001:return
    if n.z<0.:
        var tmp:Vector3=b
        b=c
        c=tmp
        n=-n
    n=n.normalized()
    B.triangle(out,{"part_id":id,"material_id":mat},a,b,c,n,n,n)
static func mesh(binding:Dictionary,sockets:Dictionary,time:float)->Array:
    var out:Array=[]
    for i in 2:
        var id:String=binding.sockets[i]
        var q:Dictionary=S.transform(sockets.get(id,{}),binding.transform)
        if q.is_empty():continue
        var side:float=1. if id=="back_near" else -1.
        var root:Vector3=q.position
        var base:Basis=q.basis
        var flap:float=.20*sin(time*TAU*.72+float(i)*.35)
        var spread:float=.19*cos(time*TAU*.58+float(i)*.45)
        var frame:Basis=base*Basis(Vector3.RIGHT,side*flap)*Basis(Vector3.UP,side*spread)
        var scale:float=q.scale
        # Each wing has a swept, curved leading spar and a scalloped trailing
        # edge. Full XYZ, not billboard vertices. Two-sided opaque energy
        # prototype, depth-resolved exactly like body triangles.
        var spine:Array=[Vector3.ZERO,Vector3(-4,-8,side*7),Vector3(-10,-16,side*15),Vector3(-18,-23,side*24),Vector3(-29,-27,side*32)]
        var tail:Array=[Vector3(-3,2,side*1),Vector3(-13,4,side*7),Vector3(-23,-1,side*14),Vector3(-31,-10,side*22),Vector3(-29,-27,side*32)]
        for j in range(4):
            var u:float=float(j+1)/4.
            var a:Vector3=root+frame*(Vector3(spine[j])*scale)
            var b:Vector3=root+frame*(Vector3(spine[j+1])*scale)
            var c:Vector3=root+frame*((Vector3(tail[j+1])+Vector3(0,2.5*sin(time*TAU*1.1-u*2.)*u,0))*scale)
            if j==3:c=b
            var d:Vector3=root+frame*((Vector3(tail[j])+Vector3(0,2.5*sin(time*TAU*1.1-float(j)*.5)*float(j)/4.,0))*scale)
            var ridge_a:Vector3=a.lerp(d,.15)
            var ridge_b:Vector3=b.lerp(c,.15)
            var part:int=100+i
            tri(out,a,b,ridge_b,part,5)
            tri(out,a,ridge_b,ridge_a,part,5)
            tri(out,ridge_a,ridge_b,c,part,4)
            tri(out,ridge_a,c,d,part,4)
            # Fin-like trailing tips, not separate particles.
            if j<3:
                var tip:Vector3=d.lerp(c,.52)+frame*Vector3(-3.5,4.5,side*2.)*scale
                tri(out,d,c,tip,part,4)
    return out
