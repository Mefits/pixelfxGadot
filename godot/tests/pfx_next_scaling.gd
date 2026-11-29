extends SceneTree
const P=preload("res://addons/pixelfx/composer/preset.gd")
const Painter=preload("res://addons/pixelfx/native/painter.gd")
const Renderer=preload("res://addons/pixelfx/composer/renderer.gd")

func _initialize()->void:
    var p=Painter.new(264,140)
    var r=Renderer.new()
    r.enable_acceleration(true)
    var preset:=P.surface_demo(0)
    for instances in [1,2,4,8]:
        var times:Array=[]
        for frame in 36:
            var start:=Time.get_ticks_usec()
            for i in instances:
                var at:=Vector2(40.+(i%4)*57.,48.+(i/4)*45.)
                r.render(p,preset,frame/60.,{"origin":at},128.,Callable(),i==0)
            if frame>=4:times.append((Time.get_ticks_usec()-start)/1000.)
        times.sort()
        print("PFX_NEXT_SCALE n=",instances," median/p95/p99 ms=",[times[16],times[30],times[31]])
    quit()
