extends RefCounted
## Optional spatial layers; same solved joint graph and native z-buffer as skin.
const Spatial=preload("res://lab/spatial_lab/spatial_body.gd")
const Wardrobe=preload("res://lab/body_sasuke_071.gd")
var tailor=Wardrobe.new()

static func ellipsoid(out:Array,center:Vector3,b:Basis,radii:Vector3,part:int,material:int)->void:
    out.append({"type":"ellipsoid","center":Spatial.xyz(center),"radii":Spatial.xyz(radii),
        "basis":[b.x.x,b.y.x,b.z.x,b.x.y,b.y.y,b.z.y,b.x.z,b.y.z,b.z.z],
        "part_id":part,"material_id":material})

func append_layers(out:Array,r,rows:Array,look:Dictionary)->void:
    if look.joints:
        # Small fillers at connected bends only, never bridge separate limbs.
        # Use the distal/proximal envelope from the real 069 loft rows.
        for k in 2:
            var side:String=["far","near"][k]
            for pair in [[3+6*k,4+6*k,"elbow_"+side,21+4*k],
                         [6+6*k,7+6*k,"knee_"+side,22+4*k]]:
                var a:Array=tailor.row_at(rows[pair[0]].sections,1.)
                var b:Array=tailor.row_at(rows[pair[1]].sections,0.)
                var w:float=minf(minf(a[1],a[2]),minf(b[1],b[2]))
                var depth:float=minf(a[3],b[3])
                var id:String=pair[2]
                ellipsoid(out,r.point3(id),r.joint_basis[id],Vector3(w*.92,w*.96,depth*.92),int(pair[3]),int(rows[pair[1]].material_id))
    if look.collar:
        # Body 0.71's bounded, straightened shell profile; transform using
        # actual 3D neck axis, not the old planar endpoints or a billboard.
        var shells:Array=rows.duplicate(true)
        var src:Array=rows[1].sections
        tailor.shell(shells,1,maxf(float(src[0][0]),-.06),.36,1,.24,.54,.05)
        var p:Dictionary=shells.back()
        p.part_id=20
        Spatial.loft(out,p,r.point3("chest"),r.point3("head"),r.joint_basis.chest,3)
    if look.hair:
        var head:Dictionary=rows[18]
        var center:Vector3=r.point3("head").lerp(r.point3("chest"),.20)
        var frame:Basis=r.joint_basis.head
        var radius:=Vector3(head.radii[0],head.radii[1],head.radii[2])
        # Head-local cap and asymmetric side/fringe locks, not a 2D overlay.
        # Deliberately minimal short-hair example, not a full hairstyle tool.
        ellipsoid(out,center+frame*Vector3(0,-radius.y*.39,-radius.z*.09),frame,
            radius*Vector3(1.05,.76,1.06),29,3)
        ellipsoid(out,center+frame*Vector3(-radius.x*.53,-radius.y*.30,radius.z*.45),
            frame*Basis(Vector3.BACK,-.32),radius*Vector3(.43,.62,.59),30,3)
        ellipsoid(out,center+frame*Vector3(radius.x*.30,-radius.y*.48,radius.z*.56),
            frame*Basis(Vector3.BACK,.38),radius*Vector3(.56,.40,.54),31,3)
