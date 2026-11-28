extends RefCounted
## Ordered Painter command batch. Physics and particle formulas remain in GDScript.
## A batch group captures one Painter transform/fade. Optional deferred mode lets
## several effects share one native call and one color/light buffer conversion.
var accelerator: Object
var commands:=PackedFloat64Array()
var painter
var current_config:=PackedFloat64Array()
var pending_configs: Array=[]
var pending_commands: Array=[]
var pending_painter
var accelerated_calls: int=0
var accelerated_groups: int=0
var rejected_calls: int=0
var recording: bool=false
var defer_finish: bool=false

func enable_acceleration(enabled: bool=true) -> bool:
	assert(not recording and pending_configs.is_empty())
	accelerator=null
	if enabled and ClassDB.class_exists("PixelFXRaster"):
		var candidate: Object=ClassDB.instantiate("PixelFXRaster")
		if candidate!=null and candidate.has_method("render_batch"):
			accelerator=candidate
	return accelerator!=null

func _config(p) -> PackedFloat64Array:
	return PackedFloat64Array([p.width,p.height,p.ox,p.oy,p.tx,p.ty,p.mirror,p.cs,p.sn,p.fade,p.light_k])

func begin(p):
	assert(not recording)
	if pending_painter!=null and pending_painter!=p:
		flush()
	if accelerator==null:
		return p
	painter=p
	current_config=_config(p)
	commands.clear()
	recording=true
	return self

func _emit(op: int,x: float,y: float,u: float,v: float,c: int,a: float,extra: float=0.0) -> void:
	commands.append(op)
	commands.append(x)
	commands.append(y)
	commands.append(u)
	commands.append(v)
	commands.append(c&0xffffffff)
	commands.append(a)
	commands.append(extra)

func px(x: float,y: float,c: int) -> void:
	_emit(0,x,y,0,0,c,1.0)

func dot(x: float,y: float,c: int,a: float=1.0) -> void:
	_emit(0,x,y,0,0,c,a)

func blend(x: float,y: float,c: int,a: float) -> void:
	_emit(1,x,y,0,0,c,a)

func line(x: float,y: float,bx: float,by: float,c: int,a: float=1.0) -> void:
	_emit(2,x,y,bx,by,c,a)

func glow(x: float,y: float,r: float,c: int,k: float=0.5) -> void:
	_emit(3,x,y,r,0,c,k)

func circle(x: float,y: float,r: float,c: int,a: float=1.0) -> void:
	_emit(4,x,y,r,0,c,a)

func disc(x: float,y: float,r: float,c: int,a: float) -> void:
	_emit(5,x,y,r,0,c,a)

func disc_profile(x: float,y: float,r: float,c: int,a: float,falloff: float=1.0) -> void:
	_emit(9,x,y,r,falloff,c,a)

func ring(x: float,y: float,r: float,w: float,c: int,a: float=1.0) -> void:
	_emit(10,x,y,r,w,c,a)

func line_profile(x0: float,y0: float,x1: float,y1: float,c0: int,c1: int,cut: float,fade_at: float=1.1) -> void:
	# 12-slot command: two colours, switch point, optional linear tail.
	commands.append_array(PackedFloat64Array([11,x0,y0,x1,y1,c0&0xffffffff,c1&0xffffffff,cut,fade_at,0,0,0]))

func glow_line(x0: float,y0: float,x1: float,y1: float,r: float,c: int,k: float=0.5) -> void:
	_emit(6,x0,y0,x1,y1,c,r,k)

func glow_ring(x: float,y: float,radius: float,r: float,c: int,k: float=0.5) -> void:
	_emit(7,x,y,radius,r,c,k)

func crescent(cx: float,cy: float,radius: float,width: float,angle_start: float,span: float,direction: float,age: float,scale_y: float,rotation: float,ramp: Array) -> void:
	assert(recording)
	if ramp.size()<2:
		return
	if ramp.size()>8:
		var target=painter
		finish()
		flush()
		target.crescent(cx,cy,radius,width,angle_start,span,direction,age,scale_y,rotation,ramp)
		begin(target)
		return
	commands.append(8)
	commands.append(cx)
	commands.append(cy)
	commands.append(radius)
	commands.append(width)
	commands.append(ramp.size())
	commands.append(angle_start)
	commands.append(span)
	commands.append(direction)
	commands.append(age)
	commands.append(scale_y)
	commands.append(rotation)
	for i in range(8):
		commands.append(int(ramp[i]) if i<ramp.size() else 0)

func finish() -> void:
	if not recording:
		return
	if not commands.is_empty():
		if defer_finish:
			if pending_painter==null:
				pending_painter=painter
			pending_configs.append(current_config.duplicate())
			pending_commands.append(commands.duplicate())
		else:
			_render_group(painter,current_config,commands)
	painter=null
	current_config.clear()
	recording=false
	commands.clear()

func _render_group(p,cfg: PackedFloat64Array,cmd: PackedFloat64Array) -> void:
	var out: Array=accelerator.render_batch(p.color,p.light,cfg,cmd)
	if out.size()==2:
		p.color=out[0]
		p.light=out[1]
		accelerated_calls+=1
		accelerated_groups+=1
	else:
		rejected_calls+=1
		_replay_group(p,cfg,cmd)

func _replay_group(p,cfg: PackedFloat64Array,cmd: PackedFloat64Array) -> void:
	var saved: PackedFloat64Array=_config(p)
	p.restore_batch_config(cfg)
	var i: int=0
	while i<cmd.size():
		if int(cmd[i])==11:
			p.line_profile(cmd[i+1],cmd[i+2],cmd[i+3],cmd[i+4],int(cmd[i+5]),int(cmd[i+6]),cmd[i+7],cmd[i+8])
			i+=12
			continue
		if int(cmd[i])==8:
			var ramp: Array[int]=[]
			for j in range(int(cmd[i+5])):
				ramp.append(int(cmd[i+12+j]))
			p.crescent(cmd[i+1],cmd[i+2],cmd[i+3],cmd[i+4],cmd[i+6],cmd[i+7],cmd[i+8],cmd[i+9],cmd[i+10],cmd[i+11],ramp)
			i+=20
			continue
		var x: float=cmd[i+1]
		var y: float=cmd[i+2]
		var u: float=cmd[i+3]
		var v: float=cmd[i+4]
		var c: int=int(cmd[i+5])
		var a: float=cmd[i+6]
		match int(cmd[i]):
			0: p.dot(x,y,c,a)
			1: p.blend(x,y,c,a)
			2: p.line(x,y,u,v,c,a)
			3: p.glow(x,y,u,c,a)
			4: p.circle(x,y,u,c,a)
			5: p.disc(x,y,u,c,a)
			6: p.glow_line(x,y,u,v,a,c,cmd[i+7])
			7: p.glow_ring(x,y,u,v,c,a)
			9: p.disc_profile(x,y,u,c,a,v)
			10: p.ring(x,y,u,v,c,a)
		i+=8
	p.restore_batch_config(saved)

func flush() -> void:
	assert(not recording)
	if pending_configs.is_empty():
		return
	var p=pending_painter
	if accelerator!=null and accelerator.has_method("render_batch_many"):
		var out: Array=accelerator.render_batch_many(p.color,p.light,pending_configs,pending_commands)
		if out.size()==2:
			p.color=out[0]
			p.light=out[1]
			accelerated_calls+=1
			accelerated_groups+=pending_configs.size()
		else:
			rejected_calls+=1
			for i in range(pending_configs.size()):
				_replay_group(p,pending_configs[i],pending_commands[i])
	else:
		for i in range(pending_configs.size()):
			_render_group(p,pending_configs[i],pending_commands[i])
	pending_configs.clear()
	pending_commands.clear()
	pending_painter=null
