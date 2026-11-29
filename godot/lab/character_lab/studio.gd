extends Control
## Reference-fitting preview only. No gameplay pose or hitbox mutation.
const Profile=preload("res://lab/character_lab/profile.gd")
const Body=preload("res://lab/character_lab/body.gd")
const FK=preload("res://lab/spatial_lab/spatial_fk.gd")
const Idle=preload("res://lab/spatial_lab/spatial_idle_013.gd")
const Player=preload("res://lab/authoring/choreography/player.gd")
const Neutral=preload("res://lab/body_weighted_057.gd")
const PreviewPoses=preload("res://lab/character_lab/preview_poses.gd")
const Training=preload("res://lab/training_control.gd")
const UI=preload("res://lab/ui_ru.gd")
const CFG={"width":600,"height":500,"origin":[300,430],"density":4.5,"ink":0xff000000,"outline":2,"light":[-.48,-.64,.6],"seams":false}
const PROFILE_FOLDER="user://character_profiles/"
const LABELS={"torso":"Длина торса","neck":"Длина шеи","leg":"Общий масштаб ног (legacy)","upper":"Общий масштаб плечевого сегмента (legacy)","fore":"Общий масштаб предплечья (legacy)","shoulder":"Ширина плеч","hip":"Разнос бёдер","chest":"Ширина груди","waist":"Ширина талии","limb":"Объём конечностей (общий)","depth":"Глубина тела (общая)","head":"Размер головы (общий)","hand":"Размер кистей","foot":"Размер стоп","thigh_length":"Длина бедра по оси","shin_length":"Длина голени по оси","upper_arm_length":"Длина плеча по оси","forearm_length":"Длина предплечья по оси","pelvis_width":"Ширина таза","shoulder_volume":"Объём плечевого пояса","chest_volume":"Объём грудной клетки","pec_volume":"Глубина грудных мышц","upper_arm_volume":"Объём плеча/бицепса","forearm_volume":"Объём предплечья","thigh_volume":"Объём бедра","shin_volume":"Объём голени","neck_width":"Толщина шеи","head_width":"Ширина головы","head_height":"Высота головы","head_depth":"Глубина головы"}
var d:Dictionary=Profile.defaults()
var body=Body.new()
var raster
var rig=FK.new()
var neutral_rig=FK.new()
var idle=Idle.new()
var player
var art:Dictionary={}
var mode:int=0
var angle:int=0
var preview:Control
var picture:TextureRect
var overlay:TextureRect
var reference_image:Image
var reference_scale:float=1.
var reference_offset:=Vector2.ZERO
var reference_alpha:float=.35
var reference_path:String=""
var reference_alpha_slider:HSlider
var reference_scale_slider:HSlider
var reference_x_slider:HSlider
var reference_y_slider:HSlider
var reference_behind_toggle:CheckButton
var density_slider:HSlider
var options_container:HFlowContainer
var status:Label
var profile_id:LineEdit
var profile_name:LineEdit
var params:Dictionary={}
var colors:Array=[]
var angle_slider:HSlider
var dirty:bool=true
var playing:bool=false
var elapsed:float=0.
var tick:int=0
var ui_updating:bool=false
var filename_dialog:FileDialog
var profile_dialog:FileDialog
var look_buttons:Dictionary={}
var hair_colors:Array=[]
var guide:Control
var guide_segments:Array=[]
var guide_points:Array=[]
var show_joints:bool=false
var density:float=4.5
var reference_behind:bool=false
var leave_dialog:ConfirmationDialog
var profile_baseline:Dictionary={}
var previous_window_size:Vector2i
var previous_min_size:Vector2i
var previous_scale_size:Vector2i

func label(parent:Node,t:String)->Label:
    var l:=Label.new()
    l.text=t
    parent.add_child(l)
    return l

func button(parent:Node,t:String,fn:Callable)->Button:
    var b:=Button.new()
    b.text=t
    b.pressed.connect(fn)
    parent.add_child(b)
    return b

func slider(parent:Node,t:String,lo:float,hi:float,step_value:float,v:float,fn:Callable)->HSlider:
    var row:=HBoxContainer.new()
    parent.add_child(row)
    var l:=label(row,t)
    l.custom_minimum_size.x=150
    var s:=HSlider.new()
    s.min_value=lo
    s.max_value=hi
    s.step=step_value
    s.value=v
    s.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    row.add_child(s)
    var value:=label(row,"%.2f"%v)
    value.custom_minimum_size.x=55
    s.value_changed.connect(func(n:float):value.text="%.2f"%n;fn.call(n))
    return s

func _ready()->void:
    previous_window_size=get_window().size
    previous_min_size=get_window().min_size
    previous_scale_size=get_window().content_scale_size
    get_window().content_scale_size=Vector2i(1100,700)
    if not DisplayServer.get_name()=="headless":
        get_window().min_size=Vector2i(960,610)
        get_window().size=Vector2i(1100,700)
    var bg:=ColorRect.new()
    bg.color=Color("#1c2530")
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(bg)
    var outer:=VBoxContainer.new()
    outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    outer.add_theme_constant_override("separation",8)
    add_child(outer)
    var heading:=label(outer,"Character Lab 0.01  /  Подгонка персонажа по референсу")
    heading.add_theme_font_size_override("font_size",22)
    options_container=HFlowContainer.new()
    options_container.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    options_container.add_theme_constant_override("h_separation",4)
    options_container.add_theme_constant_override("v_separation",4)
    outer.add_child(options_container)
    button(options_container,"Контроль",func():load_preset("control"))
    button(options_container,"Стройный",func():load_preset("lean"))
    button(options_container,"Широкий",func():load_preset("broad"))
    button(options_container,"Слои",func():load_preset("lean-layered"))
    button(options_container,"Просветлённый",func():load_preset("enlightened"))
    button(options_container,"Референс PNG/JPG",func():filename_dialog.popup_centered_ratio(.8))
    button(options_container,"Убрать референс",func():reference_image=null;reference_path="";overlay.texture=null;d.erase("reference");dirty=true)
    button(options_container,"Сохранить профиль",save_profile)
    button(options_container,"Открыть профиль",func():profile_dialog.popup_centered_ratio(.8))
    button(options_container,"Меню (Esc)",request_menu)
    var row:=HBoxContainer.new()
    row.size_flags_vertical=Control.SIZE_EXPAND_FILL
    outer.add_child(row)
    var scroll:=ScrollContainer.new()
    scroll.custom_minimum_size.x=350
    scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
    row.add_child(scroll)
    var panel:=VBoxContainer.new()
    panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    scroll.add_child(panel)
    label(panel,"Идентификатор (a-z, 0-9, -, _)")
    profile_id=LineEdit.new()
    panel.add_child(profile_id)
    label(panel,"Название")
    profile_name=LineEdit.new()
    panel.add_child(profile_name)
    label(panel,"Основные пропорции")
    for key in Profile.SHAPE_KEYS:
        if key==Profile.EXTRA_SHAPE_KEYS[0]:label(panel,"Независимые анатомические параметры")
        var upper_limit:float=1.60 if key in ["chest_volume","thigh_volume"] else 1.50 if key in ["pec_volume","shoulder_volume","upper_arm_volume"] else 1.30
        params[key]=slider(panel,LABELS[key],.70,upper_limit,.01,1.,func(v:float):
            if not ui_updating:
                d.shape[key]=v
                dirty=true)
    label(panel,"Цвет материала (4 тона)")
    for i in 3:
        var color_row:=HBoxContainer.new()
        panel.add_child(color_row)
        label(color_row,["Тело","Верх","Низ"][i])
        var pickers:Array=[]
        for j in 4:
            var picker:=ColorPickerButton.new()
            picker.edit_alpha=false
            picker.custom_minimum_size=Vector2(38,24)
            color_row.add_child(picker)
            pickers.append(picker)
            picker.color_changed.connect(func(c:Color):
                if not ui_updating:
                    d.palette[i][j]=pack(c)
                    dirty=true)
        colors.append(pickers)
    label(panel,"Внешность (пробные 3D слои)")
    for key in ["joints","collar","hair"]:
        var toggle:=CheckButton.new()
        toggle.text={"joints":"Заполнение стыков","collar":"Воротник","hair":"Короткие волосы"}[key]
        panel.add_child(toggle)
        look_buttons[key]=toggle
        toggle.toggled.connect(func(on:bool):
            if not ui_updating:
                d.appearance=Profile.look(d)
                d.appearance[key]=on
                dirty=true)
    var hair_row:=HBoxContainer.new()
    panel.add_child(hair_row)
    label(hair_row,"Волосы")
    for j in 4:
        var picker:=ColorPickerButton.new()
        picker.edit_alpha=false
        picker.custom_minimum_size=Vector2(38,24)
        hair_row.add_child(picker)
        hair_colors.append(picker)
        picker.color_changed.connect(func(c:Color):
            if not ui_updating:
                d.appearance=Profile.look(d)
                d.appearance.hair_palette[j]=pack(c)
                dirty=true)
    label(panel,"Совмещение изображения")
    reference_alpha_slider=slider(panel,"Прозрачность",0.,1.,.01,.35,func(v:float):
        if not ui_updating:
            reference_alpha=v
            layout_reference())
    reference_scale_slider=slider(panel,"Масштаб",.2,3.,.01,1.,func(v:float):
        if not ui_updating:
            reference_scale=v
            layout_reference())
    reference_x_slider=slider(panel,"Сдвиг X",-300.,300.,.5,0.,func(v:float):
        if not ui_updating:
            reference_offset.x=v
            layout_reference())
    reference_y_slider=slider(panel,"Сдвиг Y",-300.,300.,.5,0.,func(v:float):
        if not ui_updating:
            reference_offset.y=v
            layout_reference())
    var behind:=CheckButton.new()
    behind.text="Референс за моделью"
    reference_behind_toggle=behind
    behind.toggled.connect(func(on:bool):
        if not ui_updating:
            reference_behind=on
            layout_reference())
    panel.add_child(behind)
    var guides:=CheckButton.new()
    guides.text="Показать суставы"
    guides.toggled.connect(func(on:bool):show_joints=on;dirty=true)
    panel.add_child(guides)
    density_slider=slider(panel,"Масштаб модели",3.,6.5,.1,4.5,func(v:float):
        if not ui_updating:
            density=v
            dirty=true)
    var right:=VBoxContainer.new()
    right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    row.add_child(right)
    var motion:=HBoxContainer.new()
    right.add_child(motion)
    button(motion,"Нейтраль",func():select_mode(0))
    button(motion,"Стойка D",func():select_mode(1))
    button(motion,"Hook",func():select_mode(2))
    button(motion,"Референс",func():select_mode(3))
    button(motion,"Пуск/пауза",func():playing=not playing)
    button(motion,"Кадр +",func():playing=false;advance())
    button(motion,"0°",func():angle_slider.value=0.)
    button(motion,"90°",func():angle_slider.value=90.)
    button(motion,"180°",func():angle_slider.value=180.)
    angle_slider=slider(right,"Поворот",-180.,180.,1.,0.,func(v:float):angle=roundi(v);dirty=true)
    var preview_bg:=ColorRect.new()
    preview_bg.color=Color("#35434e")
    preview_bg.custom_minimum_size=Vector2(CFG.width,CFG.height)
    preview_bg.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
    preview_bg.clip_contents=true
    right.add_child(preview_bg)
    preview=preview_bg
    picture=TextureRect.new()
    picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
    picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    picture.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
    picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    preview.add_child(picture)
    overlay=TextureRect.new()
    overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
    overlay.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    overlay.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    preview.add_child(overlay)
    guide=Control.new()
    guide.mouse_filter=Control.MOUSE_FILTER_IGNORE
    guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    preview.add_child(guide)
    guide.draw.connect(func():
        for pair in guide_segments:guide.draw_line(pair[0],pair[1],Color("#74e4dc"),1.5,true)
        for point in guide_points:guide.draw_circle(point,3.,Color("#ffe9b1")))
    status=label(right,"Загрузка")
    status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    label(outer,"Меняется только копия визуального рига; исходный боевой скелет, опоры и Choreography не затрагиваются.")
    filename_dialog=FileDialog.new()
    filename_dialog.access=FileDialog.ACCESS_FILESYSTEM
    filename_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
    filename_dialog.filters=PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Изображения"])
    filename_dialog.file_selected.connect(open_reference)
    add_child(filename_dialog)
    var references:String=ProjectSettings.globalize_path("res://../../../visual-results/_references").simplify_path()
    if DirAccess.dir_exists_absolute(references):filename_dialog.current_dir=references
    profile_dialog=FileDialog.new()
    profile_dialog.access=FileDialog.ACCESS_USERDATA
    profile_dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
    profile_dialog.filters=PackedStringArray(["*.json ; Character profile"])
    profile_dialog.file_selected.connect(func(path:String):
        var p:=Profile.load_profile(path)
        if p.is_empty():
            status.text="Некорректный профиль"
        else:
            d=p
            sync_controls()
            if p.has("reference"):
                select_mode(3)
    )
    add_child(profile_dialog)
    leave_dialog=ConfirmationDialog.new()
    leave_dialog.title="Несохранённый профиль"
    leave_dialog.dialog_text="В профиле есть изменения. Отмена — продолжить редактирование или сохранить профиль с новым ID."
    leave_dialog.ok_button_text="Выйти без сохранения"
    leave_dialog.cancel_button_text="Отмена"
    leave_dialog.confirmed.connect(return_to_menu)
    add_child(leave_dialog)
    DirAccess.make_dir_recursive_absolute(PROFILE_FOLDER)
    profile_dialog.current_dir=PROFILE_FOLDER
    raster=ClassDB.instantiate("PixelFXBodyRaster") if ClassDB.class_exists("PixelFXBodyRaster") else null
    idle.mode=3
    idle.setup(Training.new().walker.pose)
    sync_controls()
    select_mode(0)

static func pack(c:Color)->int:
    return (255<<24)|(roundi(c.b*255.)<<16)|(roundi(c.g*255.)<<8)|roundi(c.r*255.)

static func unpack(n:int)->Color:
    return Color(float(n&255)/255.,float((n>>8)&255)/255.,float((n>>16)&255)/255.,1.)

func sync_controls()->void:
    ui_updating=true
    for key in params:params[key].value=d.shape[key]
    for i in 3:
        for j in 4:colors[i][j].color=unpack(int(d.palette[i][j]))
    var look:Dictionary=Profile.look(d)
    for key in look_buttons:look_buttons[key].button_pressed=look[key]
    for j in 4:hair_colors[j].color=unpack(int(look.hair_palette[j]))
    var ref:Dictionary=d.get("reference",{})
    reference_scale=float(ref.get("scale",1.))
    reference_offset=Vector2(float(ref.get("offset",[0.,0.])[0]),float(ref.get("offset",[0.,0.])[1]))
    reference_alpha=float(ref.get("alpha",.35))
    reference_behind=bool(ref.get("behind",false))
    density=float(ref.get("density",4.5))
    reference_scale_slider.value=reference_scale
    reference_alpha_slider.value=reference_alpha
    reference_x_slider.value=reference_offset.x
    reference_y_slider.value=reference_offset.y
    reference_behind_toggle.button_pressed=reference_behind
    density_slider.value=density
    profile_id.text=d.id
    profile_name.text=d.name
    ui_updating=false
    if ref.is_empty():
        reference_image=null
        reference_path=""
        overlay.texture=null
    else:
        reference_image=null
        reference_path=""
        overlay.texture=null
        var path:String=resolve_reference_path(str(ref.path))
        open_reference(path)
    dirty=true

    profile_baseline=profile_candidate()

func load_preset(id:String)->void:
    var p:=Profile.load_profile("res://lab/character_lab/profiles/"+id+".json")
    if p.is_empty():status.text="Профиль не загружен: "+id;return
    d=p
    sync_controls()
    if p.has("reference"):select_mode(3)

func profile_candidate()->Dictionary:
    var candidate:=d.duplicate(true)
    candidate.id=profile_id.text.strip_edges()
    candidate.name=profile_name.text.strip_edges()
    if reference_image!=null and not reference_path.is_empty():
        candidate.reference={"path":stored_reference_path(reference_path),"scale":reference_scale,
            "offset":[reference_offset.x,reference_offset.y],"alpha":reference_alpha,"behind":reference_behind,"density":density}
    elif d.has("reference"):
        candidate.reference=d.reference.duplicate(true)
    else:candidate.erase("reference")
    return candidate

func save_profile()->void:
    var candidate:=profile_candidate()
    var problem:=Profile.problem(candidate)
    if not problem.is_empty():status.text=problem;return
    var path:String=PROFILE_FOLDER+str(candidate.id)+".json"
    # Keep preset and previous versions, require a fresh id on save.
    if FileAccess.file_exists(path):status.text="Такой ID уже сохранён; выберите новый.";return
    if Profile.persist(path,candidate)!=OK:status.text="Не удалось записать профиль; проверьте ID и папку";return
    var loaded:=Profile.load_profile(path)
    if loaded.is_empty():status.text="Ошибка контрольной загрузки";return
    d=loaded
    profile_baseline=profile_candidate()
    status.text="Сохранено: "+ProjectSettings.globalize_path(path)

func request_menu()->void:
    if profile_candidate()!=profile_baseline:
        leave_dialog.popup_centered(Vector2i(480,160))
    else:return_to_menu()

func return_to_menu()->void:
    get_window().content_scale_size=previous_scale_size
    if DisplayServer.get_name()!="headless":
        get_window().min_size=previous_min_size
        get_window().size=previous_window_size
    get_tree().change_scene_to_file("res://lab/main.tscn")

func _unhandled_key_input(event:InputEvent)->void:
    if UI.editor_shortcut(self,event) and UI.physical_key(event)==KEY_ESCAPE:
        get_viewport().set_input_as_handled()
        request_menu()

func open_reference(path:String)->void:
    if path.begins_with("res://") or path.begins_with("../../../"):
        path=resolve_reference_path(path)
    var f:=FileAccess.open(path,FileAccess.READ)
    if f==null or f.get_length()>32*1024*1024:status.text="Изображение недоступно или больше 32 МБ";return
    f.close()
    var im:=Image.new()
    if im.load(path)!=OK or im.is_empty():status.text="Не удалось загрузить референс";return
    if maxi(im.get_width(),im.get_height())>4096:
        var factor:float=4096./maxi(im.get_width(),im.get_height())
        im.resize(maxi(1,roundi(im.get_width()*factor)),maxi(1,roundi(im.get_height()*factor)),Image.INTERPOLATE_LANCZOS)
    reference_image=im
    reference_path=path
    overlay.texture=ImageTexture.create_from_image(im)
    layout_reference()
    status.text="Референс: "+path.get_file()

func stored_reference_path(path:String)->String:
    var root:String=ProjectSettings.globalize_path("res://../../../").simplify_path().replace("\\","/").trim_suffix("/")
    var candidate:String=path.simplify_path().replace("\\","/")
    if candidate.to_lower().begins_with((root+"/").to_lower()):
        return "../../../"+candidate.substr(root.length()+1)
    return candidate

func resolve_reference_path(path:String)->String:
    if path.begins_with("../../../"):
        return ProjectSettings.globalize_path("res://"+path).simplify_path()
    if path.begins_with("res://"):
        return ProjectSettings.globalize_path(path)
    return path

func layout_reference()->void:
    if reference_image==null or overlay==null:return
    var original:=Vector2(reference_image.get_size())
    var ratio:float=minf(CFG.width/original.x,CFG.height/original.y)*reference_scale
    overlay.size=original*ratio
    overlay.position=(Vector2(CFG.width,CFG.height)-overlay.size)*.5+reference_offset
    overlay.modulate=Color(1,1,1,reference_alpha)
    preview.move_child(overlay,0 if reference_behind else 1)

func select_mode(m:int)->void:
    playing=false
    mode=m
    tick=0
    elapsed=0.
    if mode==2:
        var base:Dictionary=idle.pose
        idle.idle(16)
        var prior:=Player.Entry.sample(idle.rig,base)
        idle.idle(17)
        var now:=Player.Entry.sample(idle.rig,base)
        player=Player.new()
        if not player.start(Player.Asset.read("res://lab/authoring/choreography/hook.json"),now,prior,1) or not player.step():
            mode=1
            status.text="Hook не запущен"
    dirty=true

func advance()->void:
    if mode in [0,3]:angle=posmod(angle+182,360)-180;angle_slider.value=angle
    elif mode==1:tick=posmod(tick+1,Idle.PERIOD)
    elif player!=null:
        if player.age+1>=player.frames.size():
            select_mode(2)
            playing=true
        elif not player.step():playing=false;status.text="Ошибка пространственной позы"
    dirty=true

func _process(delta:float)->void:
    if playing:
        elapsed+=minf(delta,.1)
        while elapsed>=1./60.:
            elapsed-=1./60.
            advance()
    if dirty:
        dirty=false
        redraw()

func source_pose()->Dictionary:
    if mode in [0,3]:
        art=PreviewPoses.reference_fit() if mode==3 else Neutral.stance()
        neutral_rig.evaluate_spatial(art,0)
        rig=neutral_rig
    elif mode==1:
        if not idle.idle(tick).accepted:return {}
        rig=idle.rig
        art=idle.pose
    else:
        rig=player.rig
        art=player.art
    # Presentation-only camera orbit, copy solved rig; never write into source.
    return {"rig":Body.orbit(rig,angle),"art":art}

func redraw()->void:
    if raster==null:status.text="Требуется нативный PixelFXBodyRaster";return
    var source:=source_pose()
    if source.is_empty():status.text="Ошибка пространственной опоры";return
    var cfg:=CFG.duplicate(true)
    cfg.materials=Profile.materials(d)
    cfg.density=density
    var result:Dictionary=raster.render(cfg,body.make(source.rig,source.art,d))
    if not result.get("ok",false):status.text="Raster: "+str(result);return
    var im:=Image.create_from_data(result.width,result.height,false,Image.FORMAT_RGBA8,result.rgba)
    if picture.texture==null:picture.texture=ImageTexture.create_from_image(im)
    else:picture.texture.update(im)
    guide_segments.clear()
    guide_points.clear()
    if show_joints:
        var q=body.preview_rig(source.rig,d,source.art)
        var origin:=Vector2(cfg.origin[0],cfg.origin[1])
        for id in q.ids_in_order():
            var pos:Vector2=origin+q.point(id)*density
            guide_points.append(pos)
            var par:String=q.parent_id(id)
            if not par.is_empty():guide_segments.append([origin+q.point(par)*density,pos])
    guide.queue_redraw()
    var bounds:=im.get_used_rect()
    var clipped:bool=bounds.position.x<=0 or bounds.position.y<=0 or bounds.end.x>=CFG.width or bounds.end.y>=CFG.height
    status.text="%s · %d° · %d пикселей · %d мкс (растр)"%[d.name,angle,result.body_pixels,result.cpu_us]
    if clipped:status.text+=" — край кадра, уменьшите масштаб"
