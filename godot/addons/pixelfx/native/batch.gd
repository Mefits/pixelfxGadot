extends RefCounted
## Ordered Painter command batch. Physics and particle formulas remain in GDScript.
## A batch group captures one Painter transform/fade. Optional deferred mode lets
## several effects share one native call and one color/light buffer conversion.
const MAX_COMMAND_SLOTS: int=20*131072
const MAX_SHARED_GROUPS: int=64
const SIM=preload("res://addons/pixelfx/native/sim_shapes.gd")
const PAL=preload("res://addons/pixelfx/native/palette.gd")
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
var lobe_commands: int=0
var elliptical_glow_commands: int=0
var annular_commands: int=0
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

func _valid_config(cfg: PackedFloat64Array) -> bool:
	if cfg.size()!=11:
		return false
	for value in cfg:
		if not is_finite(value) or absf(value)>16384.0:
			return false
	if floor(cfg[0])!=cfg[0] or floor(cfg[1])!=cfg[1] or floor(cfg[2])!=cfg[2] or floor(cfg[3])!=cfg[3]:
		return false
	if cfg[0]<=0 or cfg[1]<=0 or cfg[0]>4096 or cfg[1]>4096:
		return false
	if absf(absf(cfg[6])-1.0)>0.000000001 or absf(cfg[7])>1.000001 or absf(cfg[8])>1.000001:
		return false
	if absf(cfg[7]*cfg[7]+cfg[8]*cfg[8]-1.0)>0.001:
		return false
	return cfg[9]>=0.0 and cfg[9]<=8.0 and cfg[10]>=0.0 and cfg[10]<=8.0

func _valid_commands(cmd: PackedFloat64Array) -> bool:
	if cmd.size()>MAX_COMMAND_SLOTS:
		return false
	var i: int=0
	while i<cmd.size():
		if not is_finite(cmd[i]) or floor(cmd[i])!=cmd[i] or cmd[i]<0 or cmd[i]>15:
			return false
		var op: int=int(cmd[i])
		var stride: int=16 if op==15 else (24 if op==13 else (20 if op==8 else (18 if op==12 else (12 if op==11 else 8))))
		if i+stride>cmd.size():
			return false
		for j in range(1,stride):
			if not is_finite(cmd[i+j]):
				return false
		for j in range(1,mini(5,stride)):
			if absf(cmd[i+j])>16384.0:
				return false
		if op==15:
			if cmd[i+3]<=0 or cmd[i+3]>1024 or cmd[i+4]<=0 or cmd[i+4]>1024:
				return false
			if cmd[i+5]<0 or cmd[i+5]>4294967295.0 or floor(cmd[i+5])!=cmd[i+5] or cmd[i+6]<0 or cmd[i+6]>8:
				return false
			for j in range(7,11):
				if cmd[i+j]<0 or cmd[i+j]>1 or floor(cmd[i+j])!=cmd[i+j]:
					return false
			for j in range(11,15):
				if absf(cmd[i+j])>16384.0:
					return false
			if cmd[i+11]>=cmd[i+13] or cmd[i+12]>=cmd[i+14] or cmd[i+15]!=0:
				return false
		elif op==13:
			if cmd[i+3]<0.7 or cmd[i+3]>1024 or cmd[i+4]<0 or cmd[i+4]>8 or cmd[i+5]<0 or cmd[i+5]>8 or cmd[i+6]<0 or cmd[i+6]>8:
				return false
			if absf(cmd[i+7])>16384 or cmd[i+8]<0 or cmd[i+8]>2 or floor(cmd[i+8])!=cmd[i+8] or cmd[i+9]!=0:
				return false
			for j in range(10,24):
				if cmd[i+j]<0 or cmd[i+j]>4294967295.0 or floor(cmd[i+j])!=cmd[i+j]:
					return false
		elif op==8:
			var ramp_size: int=int(cmd[i+5])
			if ramp_size<2 or ramp_size>8 or cmd[i+5]!=ramp_size or cmd[i+3]<=0 or cmd[i+3]>1024 or cmd[i+4]<0.3 or cmd[i+4]>1024:
				return false
			if absf(cmd[i+6])>16384.0 or absf(cmd[i+11])>16384.0 or cmd[i+7]<0.02 or cmd[i+7]>TAU or absf(absf(cmd[i+8])-1.0)>0.000000001 or cmd[i+9]<0 or cmd[i+9]>1 or cmd[i+10]<=0 or cmd[i+10]>10:
				return false
			for j in range(12,20):
				if cmd[i+j]<0 or cmd[i+j]>4294967295.0 or floor(cmd[i+j])!=cmd[i+j]:
					return false
		elif op==12:
			if cmd[i+3]<=0 or cmd[i+3]>1024 or cmd[i+4]<=0 or cmd[i+4]>1024 or absf(cmd[i+5])>1024:
				return false
			if cmd[i+6]<0 or cmd[i+6]>8 or (cmd[i+7]!=0 and cmd[i+7]!=1) or cmd[i+8]<-1 or cmd[i+8]>1:
				return false
			if cmd[i+9]<6 or cmd[i+9]>8 or floor(cmd[i+9])!=cmd[i+9]:
				return false
			for j in range(10,18):
				if cmd[i+j]<0 or cmd[i+j]>4294967295.0 or floor(cmd[i+j])!=cmd[i+j]:
					return false
		elif op==11:
			for j in [5,6]:
				if cmd[i+j]<0 or cmd[i+j]>4294967295.0 or floor(cmd[i+j])!=cmd[i+j]:
					return false
			if cmd[i+7]<0 or cmd[i+7]>1.1 or cmd[i+8]<0 or cmd[i+8]>1.1:
				return false
		else:
			if cmd[i+5]<0 or cmd[i+5]>4294967295.0 or floor(cmd[i+5])!=cmd[i+5]:
				return false
			if op<=2 and (cmd[i+6]<0.0 or cmd[i+6]>8.0):
				return false
			if op>=3 and op<=5 and (cmd[i+3]<0 or cmd[i+3]>1024 or cmd[i+6]<0.0 or cmd[i+6]>8.0):
				return false
			if op==6 and (cmd[i+6]<0 or cmd[i+6]>1024 or cmd[i+7]<0.0 or cmd[i+7]>8.0):
				return false
			if op==7 and (cmd[i+3]<0 or cmd[i+3]>1024 or cmd[i+4]<0 or cmd[i+4]>1024 or cmd[i+6]<0.0 or cmd[i+6]>8.0):
				return false
			if op==9 and (cmd[i+3]<0 or cmd[i+3]>1024 or cmd[i+4]<0 or cmd[i+4]>1 or cmd[i+6]<0.0 or cmd[i+6]>8.0):
				return false
			if op==10 and (cmd[i+3]<0 or cmd[i+3]>1024 or cmd[i+4]<0 or cmd[i+4]>1024 or cmd[i+6]<0.0 or cmd[i+6]>8.0):
				return false
			if op==14 and (cmd[i+3]<1 or cmd[i+3]>1024 or cmd[i+4]<0.5 or cmd[i+4]>1024 or cmd[i+6]<0 or cmd[i+6]>8 or cmd[i+7]!=0):
				return false
		i+=stride
	return i==cmd.size()

func begin(p):
	assert(not recording)
	if pending_painter!=null and pending_painter!=p:
		flush()
	if accelerator==null:
		return p
	painter=p
	current_config=_config(p)
	if not _valid_config(current_config):
		push_error("PixelFX batch refused an invalid Painter transform/config")
		if not pending_configs.is_empty():
			flush()
		painter=null
		current_config.clear()
		return p
	commands.clear()
	recording=true
	return self

func _emit(op: int,x: float,y: float,u: float,v: float,c: int,a: float,extra: float=0.0) -> void:
	if painter!=null and painter.track_bounds:
		painter.include_command_bounds(op,x,y,u,v)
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

func elliptical_glow(x: float,y: float,rx: float,ry: float,c: int,k: float) -> void:
	if not recording or k<=0.004 or rx<1 or ry<0.5:
		return
	_emit(14,x,y,rx,ry,c,k)
	elliptical_glow_commands+=1

func circle(x: float,y: float,r: float,c: int,a: float=1.0) -> void:
	_emit(4,x,y,r,0,c,a)

func disc(x: float,y: float,r: float,c: int,a: float) -> void:
	_emit(5,x,y,r,0,c,a)

func disc_profile(x: float,y: float,r: float,c: int,a: float,falloff: float=1.0) -> void:
	_emit(9,x,y,r,falloff,c,a)

func ring(x: float,y: float,r: float,w: float,c: int,a: float=1.0) -> void:
	_emit(10,x,y,r,w,c,a)

## 16-slot parameterized annulus. scan_* are local offsets from (x,y).
func annular(x: float,y: float,r: float,w: float,c: int,amount: float,radial_mode: int,target: int,falloff_mode: int,angle_mask: int,scan_x0: float,scan_y0: float,scan_x1: float,scan_y1: float) -> void:
	if not recording or not is_finite(x) or not is_finite(y) or not is_finite(r) or not is_finite(w) or not is_finite(amount) or not is_finite(scan_x0) or not is_finite(scan_y0) or not is_finite(scan_x1) or not is_finite(scan_y1):
		return
	if absf(x)>16384.0 or absf(y)>16384.0 or r<=0.0 or r>1024.0 or w<=0.0 or w>1024.0 or amount<=0.0 or amount>8.0:
		return
	if radial_mode<0 or radial_mode>1 or target<0 or target>1 or falloff_mode<0 or falloff_mode>1 or angle_mask<0 or angle_mask>1:
		return
	if absf(scan_x0)>16384.0 or absf(scan_y0)>16384.0 or absf(scan_x1)>16384.0 or absf(scan_y1)>16384.0 or scan_x0>=scan_x1 or scan_y0>=scan_y1:
		return
	if painter.track_bounds and target==0:
		painter.include_bounds(painter._bounds(x+scan_x0,y+scan_y0,x+scan_x1,y+scan_y1))
	commands.append_array(PackedFloat64Array([15,x,y,r,w,c&0xffffffff,amount,radial_mode,target,falloff_mode,angle_mask,scan_x0,scan_y0,scan_x1,scan_y1,0]))
	annular_commands+=1

func line_profile(x0: float,y0: float,x1: float,y1: float,c0: int,c1: int,cut: float,fade_at: float=1.1) -> void:
	if painter.track_bounds:
		painter.include_command_bounds(2,x0,y0,x1,y1)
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
	if painter.track_bounds:
		painter.include_bounds(painter._bounds(cx-radius-2,cy-radius-2,cx+radius+2,cy+radius+2))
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
		commands.append((int(ramp[i])&0xffffffff) if i<ramp.size() else 0)

## Same argument contract as SIM.crystal (minus the Painter parameter).
func crystal(x: float,base_y: float,h: float,w: float,lean: float,ramp: Array,opts: Dictionary={}) -> void:
	assert(recording)
	if h<1.5 or ramp.size()<6:
		return
	if ramp.size()>8:
		var target=painter
		finish()
		flush()
		SIM.crystal(target,x,base_y,h,w,lean,ramp,opts)
		begin(target)
		return
	var colors: Array=PAL.fit(ramp,ramp.size())
	if painter.track_bounds:
		var extent: float=w/2+absf(lean)+4
		painter.include_bounds(painter._bounds(x-extent,base_y-h-2,x+extent,base_y+2))
	commands.append_array(PackedFloat64Array([12,x,base_y,h,w,lean,float(opts.get("a",1.0)),1 if opts.get("white",false) else 0,float(opts.get("glint",-1.0)),colors.size()]))
	for j in range(8):
		commands.append((int(colors[j])&0xffffffff) if j<colors.size() else 0)

## Organic fire/smoke volume lobe. The kernel samples 9 fire + 5 smoke colors;
## non-default shading modes replay through the scalar reference.
func lobe(x: float,y: float,r: float,fr: Array,sm: Array,fire: float,glow: float,a: float,z: float=0,dark: int=0,style: int=0) -> void:
	assert(recording)
	if r<0.7 or a<=0.01:
		return
	if fr.size()!=9 or sm.size()!=5 or style!=0:
		var target=painter
		finish()
		flush()
		SIM.lobe(target,x,y,r,fr,sm,fire,glow,a,z,dark,style)
		begin(target)
		return
	var fire_colors: Array=PAL.fit(fr,9)
	var smoke_colors: Array=PAL.fit(sm,5)
	if painter.track_bounds:
		painter.include_bounds(painter._bounds(x-r,y-r,x+r,y+r))
	commands.append_array(PackedFloat64Array([13,x,y,r,fire,glow,a,z,dark,style]))
	for c in fire_colors:
		commands.append(int(c)&0xffffffff)
	for c in smoke_colors:
		commands.append(int(c)&0xffffffff)
	lobe_commands+=1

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
			if not pending_configs.is_empty():
				# The caller changed defer_finish between groups. Keep queue order.
				var target=painter
				var cfg=current_config.duplicate()
				var cmd=commands.duplicate()
				recording=false
				flush()
				_render_group(target,cfg,cmd)
			else:
				_render_group(painter,current_config,commands)
	painter=null
	current_config.clear()
	recording=false
	commands.clear()

func _render_group(p,cfg: PackedFloat64Array,cmd: PackedFloat64Array) -> void:
	# The native extension validates the complete group before detaching or
	# touching either buffer. Avoid a second GDScript scan on the success path;
	# validate here only if an older/rejecting extension asks us to fall back.
	var out: Array=accelerator.render_batch(p.color,p.light,cfg,cmd)
	if out.size()==2:
		p.color=out[0]
		p.light=out[1]
		accelerated_calls+=1
		accelerated_groups+=1
	else:
		rejected_calls+=1
		if _valid_config(cfg) and _valid_commands(cmd):
			_replay_group(p,cfg,cmd)
		else:
			push_error("PixelFX batch refused an invalid command group; unsafe fallback replay skipped")

func _replay_group(p,cfg: PackedFloat64Array,cmd: PackedFloat64Array) -> void:
	var saved: PackedFloat64Array=_config(p)
	p.restore_batch_config(cfg)
	var i: int=0
	while i<cmd.size():
		if int(cmd[i])==15:
			p.annular(cmd[i+1],cmd[i+2],cmd[i+3],cmd[i+4],int(cmd[i+5]),cmd[i+6],int(cmd[i+7]),int(cmd[i+8]),int(cmd[i+9]),int(cmd[i+10]),cmd[i+11],cmd[i+12],cmd[i+13],cmd[i+14])
			i+=16
			continue
		if int(cmd[i])==13:
			var fire_ramp: Array[int]=[]
			var smoke_ramp: Array[int]=[]
			for j in range(9):
				fire_ramp.append(int(cmd[i+10+j]))
			for j in range(5):
				smoke_ramp.append(int(cmd[i+19+j]))
			SIM.lobe(p,cmd[i+1],cmd[i+2],cmd[i+3],fire_ramp,smoke_ramp,cmd[i+4],cmd[i+5],cmd[i+6],cmd[i+7],int(cmd[i+8]),int(cmd[i+9]))
			i+=24
			continue
		if int(cmd[i])==12:
			var crystal_ramp: Array[int]=[]
			for j in range(int(cmd[i+9])):
				crystal_ramp.append(int(cmd[i+10+j]))
			SIM.crystal(p,cmd[i+1],cmd[i+2],cmd[i+3],cmd[i+4],cmd[i+5],crystal_ramp,{"a":cmd[i+6],"white":cmd[i+7]==1,"glint":cmd[i+8]})
			i+=18
			continue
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
			14: p.elliptical_glow(x,y,u,v,c,a)
		i+=8
	p.restore_batch_config(saved)

func flush() -> void:
	assert(not recording)
	if pending_configs.is_empty():
		return
	var p=pending_painter
	if accelerator!=null and accelerator.has_method("render_batch_many"):
		var start: int=0
		while start<pending_configs.size():
			var chunk_start: int=start
			var chunk_configs: Array=[]
			var chunk_commands: Array=[]
			var slots: int=0
			while start<pending_configs.size() and chunk_configs.size()<MAX_SHARED_GROUPS:
				var next_slots: int=pending_commands[start].size()
				if not chunk_configs.is_empty() and slots+next_slots>MAX_COMMAND_SLOTS:
					break
				chunk_configs.append(pending_configs[start])
				chunk_commands.append(pending_commands[start])
				slots+=next_slots
				start+=1
			var out: Array=accelerator.render_batch_many(p.color,p.light,chunk_configs,chunk_commands)
			if out.size()==2:
				p.color=out[0]
				p.light=out[1]
				accelerated_calls+=1
				accelerated_groups+=chunk_configs.size()
			else:
				rejected_calls+=1
				for i in range(chunk_start,start):
					_render_group(p,pending_configs[i],pending_commands[i])
	else:
		for i in range(pending_configs.size()):
			_render_group(p,pending_configs[i],pending_commands[i])
	pending_configs.clear()
	pending_commands.clear()
	pending_painter=null
