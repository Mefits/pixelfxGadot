extends RefCounted
## Nearest-neighbour integer scaling on the original pixel grid. Determine
## actual color coverage from the completed image (including native writes).
## Light is intentionally composed separately, with its own full coverage.
static func blend_scaled(out:Image,source:Image,scale:int)->void:
    if scale<1 or source.get_size()*scale!=out.get_size():
        var resized:Image=source.duplicate()
        resized.resize(out.get_width(),out.get_height(),Image.INTERPOLATE_NEAREST)
        out.blend_rect(resized,Rect2i(Vector2i.ZERO,out.get_size()),Vector2i.ZERO)
        return
    var bounds:Rect2i=source.get_used_rect()
    if not bounds.has_area():return
    # resize() mutates its receiver. Keep the caller's source immutable even
    # when the used rect spans the whole image.
    var cropped:Image=source if scale==1 and bounds.position==Vector2i.ZERO and bounds.size==source.get_size() else source.get_region(bounds)
    var size:Vector2i=bounds.size*scale
    if scale!=1:cropped.resize(size.x,size.y,Image.INTERPOLATE_NEAREST)
    out.blend_rect(cropped,Rect2i(Vector2i.ZERO,size),bounds.position*scale)
