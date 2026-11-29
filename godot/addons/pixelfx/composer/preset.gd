extends RefCounted
const SURFACES=["membrane","orbit_fold","flow_fold","front_fold","crystal_blade","spirit_hand","lens_core","pressure_debris"]
const SURFACE_NAMES=["Плазма · факел","Плазма · панцирь","Плазма · орбиты","Кристальный клинок","Призрачная кисть","Разветвлённое течение","Пространственный шов","Встречный удар"]
const TYPES=["lightning","sparks","glow","ring","slash","droplets","smoke","trail","tendril","organic_mass","shockwave","beam","vortex","orb","rift","membrane","orbit_fold","flow_fold","front_fold","crystal_blade","spirit_hand","lens_core","pressure_debris"]
const ANCHORS=["origin","hand","target","shoulder_near","elbow_near","shoulder_far","elbow_far"]
const FOLDER="user://vfx_presets"
const CURVES=["linear","ease in","ease out","smooth"]
const MAX_LAYERS=12
const FIELD_TYPES=["shockwave","beam","vortex","orb","rift"]
const FIELD_NAMES=["Ударная волна","Энергетический луч","Вихрь","Энергетическая сфера","Разлом"]
const AURA_ROLES=["aura_charge","aura_cast","aura_hit","aura_block","aura_miss"]
const ABILITY_ROLES=["ability_bolt","ability_blade","ability_dash","ability_electric","ability_beam","ability_vortex","ability_wave","ability_hit_bolt","ability_hit_blade","ability_hit_dash","ability_hit_electric","ability_hit_beam","ability_hit_vortex","ability_hit_wave"]
static func field_defaults() -> Dictionary:
    return {"thickness":3.0,"length":72.0,"aspect":.65,"rotation":90.0,"distortion":.2,"aim":false}
static func valid_field(f: Variant) -> bool:
    if not f is Dictionary or not f.get("aim") is bool:return false
    for spec in [["thickness",.5,12],["length",4,160],["aspect",.15,1],["rotation",-720,720],["distortion",0,1]]:
        if not num(f.get(spec[0]),spec[1],spec[2]):return false
    return true
static func field_demo(index: int) -> Dictionary:
    var k: String=FIELD_TYPES[index]
    var l: Dictionary=layer(k)
    if k=="beam":l.field.aim=true
    return {"schema":1,"name":FIELD_NAMES[index],"seed":304,"layers":[l]}
const ORGANIC_TYPES=["tendril","organic_mass"]
const MAX_ORGANIC_ARMS=8
const MAX_ORGANIC_SEGMENTS=48
static func organic_defaults() -> Dictionary:
    return {"arms":3.0,"length":42.0,"wave":12.0,"frequency":1.5,"taper":.85,"pulse":.18,"stretch":.25,"aim":false}
static func valid_organic(o: Variant) -> bool:
    if not o is Dictionary or not o.get("aim") is bool:return false
    if not num(o.get("arms"),1,MAX_ORGANIC_ARMS) or float(o.arms)!=floorf(float(o.arms)):return false
    for spec in [["length",4,96],["wave",0,32],["frequency",0,6],["taper",0,1],["pulse",0,.45],["stretch",0,.65]]:
        if not num(o.get(spec[0]),spec[1],spec[2]):return false
    return true
static func organic_demo() -> Dictionary:
    var a: Dictionary=layer("tendril")
    a.duration=2.5
    a.organic.arms=4.0
    a.organic.length=58.0
    a.organic.aim=true
    a.curves={"alpha":[[0.0,0.0],[.12,1.0],[.8,1.0],[1.0,0.0]]}
    var b: Dictionary=layer("organic_mass")
    b.duration=2.5
    b.organic.pulse=.3
    b.curves=a.curves.duplicate(true)
    return {"schema":1,"name":"Живая ткань","seed":617,"layers":[a,b]}
const PARTICLE_TYPES=["sparks","droplets","smoke"]
const EMITTER_SHAPES=["point","disc","ring","line"]
const MAX_BIRTHS=320
static func emitter_defaults() -> Dictionary:
    return {"rate":32.0,"life":.65,"life_jitter":.2,"shape":"point","radius":8.0}
static func is_stream(l: Dictionary) -> bool:
    return l.type in PARTICLE_TYPES and l.has("emitter")
static func max_particle_life(l: Dictionary) -> float:
    return float(l.emitter.life)*(1.0+float(l.emitter.life_jitter))
const TRAIL_STYLES=["ribbon","electric","dots"]
const MAX_TRAIL_SEGMENTS=96
static func trail_defaults() -> Dictionary:
    return {"life":.55,"rate":48.0,"break_distance":40.0,"style":"ribbon","jitter":3.0}
static func valid_trail(t: Variant) -> bool:
    if not t is Dictionary or not t.get("style") in TRAIL_STYLES:return false
    if not num(t.get("rate"),8,64) or float(t.rate)!=floorf(float(t.rate)):return false
    return num(t.get("life"),.05,1.5) and num(t.get("break_distance"),4,120) and num(t.get("jitter"),0,12)
static func layer_duration(l: Dictionary) -> float:
    if is_stream(l):return float(l.duration)+max_particle_life(l)
    if l.type=="trail":return float(l.duration)+float(l.trail.life)
    return float(l.duration)
static func trail_demo() -> Dictionary:
    var a: Dictionary=layer("trail")
    a.duration=1.65
    a.trail.life=.7
    a.size=8.0
    a.end_size=.5
    a.color="#397fdd"
    a.glow=.45
    var b: Dictionary=layer("trail")
    b.duration=1.65
    b.trail.style="electric"
    b.trail.life=.45
    b.size=2.0
    b.end_size=.5
    b.color="#bceeff"
    b.glow=.75
    var c: Dictionary=layer("glow")
    c.anchor="hand"
    c.duration=1.65
    c.size=5.0
    c.end_size=5.0
    c.alpha=.8
    c.end_alpha=.8
    c.color="#8cddff"
    return {"schema":1,"name":"Электрический шлейф","seed":121,"layers":[a,b,c]}
static func valid_emitter(e: Variant) -> bool:
    if not e is Dictionary or not e.get("shape") in EMITTER_SHAPES:return false
    if not num(e.get("rate"),1,64) or float(e.rate)!=floorf(float(e.rate)):return false
    return num(e.get("life"),.05,3) and num(e.get("life_jitter"),0,.8) and num(e.get("radius"),0,40)
static func birth_count(l: Dictionary) -> int:
    return mini(MAX_BIRTHS,int(ceil(float(l.duration)*float(l.emitter.rate))))
static func stream_demo() -> Dictionary:
    var a: Dictionary=layer("sparks")
    a.anchor="hand"
    a.follow=false
    a.duration=1.6
    a.angle=0.0
    a.spread=24.0
    a.gravity=0.0
    a.color="#65dfff"
    a.size=3.0
    a.end_size=.5
    a.speed=85.0
    a.end_speed=18.0
    a.emitter={"rate":48.0,"life":.72,"life_jitter":.3,"shape":"disc","radius":4.0}
    a.curves={"alpha":[[0.0,.8],[.15,1.0],[1.0,0.0]],"glow":[[0.0,.8],[.5,.5],[1.0,0.0]]}
    var b: Dictionary=layer("smoke")
    b.anchor="hand"
    b.follow=false
    b.duration=1.6
    b.angle=0.0
    b.spread=25.0
    b.color="#526d8f"
    b.speed=38.0
    b.end_speed=12.0
    b.emitter={"rate":15.0,"life":1.1,"life_jitter":.25,"shape":"disc","radius":4.0}
    return {"schema":1,"name":"Поток энергии","seed":127,"layers":[b,a]}
const CHANNELS=["size","alpha","speed","glow"]
const RANGES={"size":[.5,80.0],"alpha":[0.0,1.0],"speed":[0.0,200.0],"glow":[0.0,1.0]}
const MAX_POINTS=16
const MIN_GAP=.001
static func layer(kind: String="sparks") -> Dictionary:
    var l={"type":kind,"enabled":true,"anchor":"origin","follow":true,"start":0.0,"duration":.65,"color":"#65caff","size":18.0,"end_size":32.0,"alpha":1.0,"end_alpha":0.0,"speed":65.0,"end_speed":65.0,"count":24,"spread":180.0,"angle":-90.0,"gravity":90.0,"glow":.35,"x":0.0,"y":0.0,"curve":"ease out","collision":false}
    match kind:
        "lightning": l.size=52.0;l.end_size=44.0;l.duration=.4;l.count=2;l.spread=40.0;l.angle=0.0
        "glow":l.size=12.0;l.end_size=28.0;l.glow=.9
        "ring":l.size=3.0;l.end_size=44.0
        "slash":l.size=18.0;l.end_size=36.0;l.duration=.26;l.angle=-20.0;l.spread=140.0
        "droplets":l.color="#a0e84b";l.size=2.0;l.end_size=1.0;l.gravity=150.0;l.collision=true;l.follow=false
        "smoke":l.color="#87919d";l.size=3.0;l.end_size=9.0;l.speed=18.0;l.end_speed=12.0;l.gravity=-10.0;l.glow=0.0;l.duration=1.4;l.alpha=.6;l.spread=65.0;l.follow=false
        "sparks":l.size=2.0;l.end_size=.5
        "trail":l.anchor="hand";l.duration=1.2;l.size=7.0;l.end_size=.5;l.follow=false;l.trail=trail_defaults()
    if kind in SURFACES:
        l.duration=2.4
        l.size=24.
        l.end_size=24.
        l.end_alpha=1.
        l.angle=0.
        l.count=4
        l.speed=64.
    if kind in ORGANIC_TYPES:
        l.organic=organic_defaults()
        l.anchor="hand"
        l.duration=2.0
        l.size=8.0 if kind=="tendril" else 15.0
        l.end_size=4.0 if kind=="tendril" else 8.0
        l.color="#a84961" if kind=="tendril" else "#83354e"
        l.glow=0.0
        l.angle=0.0
        l.spread=90.0
    if kind in FIELD_TYPES:
        l.field=field_defaults()
        l.duration=1.6
        l.anchor="origin"
        l.size=22.0
        l.end_size=40.0
        l.angle=0.0
        l.count=4
        l.spread=360.0
        l.alpha=1.0
        l.end_alpha=0.0
        l.glow=.55
        match kind:
            "shockwave":l.size=3.0;l.end_size=65.0;l.duration=.65;l.count=3;l.field.aspect=.75
            "beam":l.anchor="hand";l.size=3.0;l.end_size=2.0;l.field.length=80.0;l.field.aim=true
            "vortex":l.count=5;l.field.rotation=180.0;l.field.aspect=.8
            "orb":l.size=15.0;l.end_size=22.0;l.field.aspect=1.0;l.count=3
            "rift":l.size=4.0;l.end_size=18.0;l.field.length=56.0;l.angle=-90.0;l.color="#b88cff"
        if kind!="shockwave":
            l.curves={"alpha":[[0.0,0.0],[.12,1.0],[.78,1.0],[1.0,0.0]]}
    return l
static func surface_demo(index: int) -> Dictionary:
    # Recipes contain ordinary editable layers, including legacy layers.
    var recipes=[
        [["membrane",33,"#fa6335",7,300],["membrane",26,"#ffc450",4,155]],
        [["membrane",33,"#409b9e",2,40],["membrane",27,"#a3ecd7",3,20],["orbit_fold",23,"#57bacd",3,90]],
        [["orbit_fold",37,"#8c69d4",3,180],["orbit_fold",28,"#e482c1",3,180]],
        [["crystal_blade",61,"#56b7cb",1,180]],
        [["spirit_hand",57,"#c279d1",5,180]],
        [["flow_fold",14,"#3b9cc4",4,180],["flow_fold",6,"#c4eed7",2,90]],
        [["lens_core",33,"#9b68cc",5,180]],
        [["front_fold",13,"#ea8046",3,180],["front_fold",11,"#607bd1",4,180],["pressure_debris",40,"#ffdc9b",32,180]]
    ]
    var layers: Array=[]
    for spec in recipes[index]:
        var l:=layer(spec[0])
        l.size=float(spec[1])
        l.end_size=l.size
        l.color=spec[2]
        l.count=spec[3]
        l.spread=float(spec[4])
        l.anchor="origin" if index<3 or index==6 else "hand"
        if index==6:l.x=34.
        if index==7 and layers.size()==1:l.anchor="target";l.angle=180.
        if index>=3:l.curves={"alpha":[[0.,0.],[.11,1.],[.80,1.],[1.,0.]]}
        layers.append(l)
    return {"schema":1,"name":SURFACE_NAMES[index],"seed":617,"layers":layers}

static func demo(which: int=0) -> Dictionary:
    var first:=17+ABILITY_ROLES.size()
    if which>=first and which<first+SURFACE_NAMES.size():return surface_demo(which-first)
    if which>=12 and which<12+AURA_ROLES.size():return aura_demo(AURA_ROLES[which-12])
    if which>=17 and which<17+ABILITY_ROLES.size():
        var role:String=ABILITY_ROLES[which-17]
        var is_impact:bool=role.begins_with("ability_hit_")
        var visual:String=role.trim_prefix("ability_hit_") if is_impact else role.trim_prefix("ability_")
        return ability_demo(visual,is_impact)
    if which==4:return stream_demo()
    if which==5:return trail_demo()
    if which==6:return organic_demo()
    if which>=7 and which<12:return field_demo(which-7)
    var layers: Array=[]
    var names=["Electric burst","Acid impact","Claw slash","Fire burst"]
    match which:
        1:
            var a=layer("droplets");a.anchor="target";a.angle=-90.0;a.spread=125.0
            var b=layer("smoke");b.anchor="target";b.color="#758f48";b.start=.15
            var c=layer("ring");c.anchor="target";c.color="#8ee24c";c.duration=.35
            layers=[a,b,c]
        2:
            var a=layer("slash");a.anchor="hand";a.color="#d4e8bd"
            var b=layer("sparks");b.anchor="target";b.start=.12;b.color="#e8b46c";b.count=12;b.follow=false
            layers=[a,b]
        3:
            var a=layer("glow");a.color="#ff7f27"
            var b=layer("sparks");b.color="#ffbc54";b.count=36;b.spread=300.0
            var c=layer("smoke");c.start=.13;c.color="#89716b"
            layers=[a,b,c]
        _:
            var a=layer("glow");a.anchor="hand";a.duration=.5
            var b=layer("lightning");b.anchor="hand";b.start=.12
            var c=layer("sparks");c.anchor="target";c.start=.24;c.follow=false
            var d=layer("ring");d.anchor="target";d.start=.24;d.duration=.38
            layers=[a,b,c,d]
    return {"schema":1,"name":names[clampi(which,0,3)],"seed":121,"layers":layers}

## Event-ready orange Aura presets. The Aura presenter supplies real cast and
## contact anchors; these remain ordinary editable Composer schema-1 presets.
static func aura_demo(role: String) -> Dictionary:
    var layers:Array=[]
    var name:String=""
    var seed:int=2701
    match role:
        "aura_charge":
            name="Aura Charge"
            seed=2701
            var core:Dictionary=layer("glow")
            core.anchor="hand";core.duration=.22;core.size=3.5;core.end_size=8.5;core.color="#ff8a2a";core.glow=.95;core.alpha=.18;core.end_alpha=.95
            core.curves={"alpha":[[0.0,.15],[.18,.85],[.58,1.0],[1.0,0.0]],"size":[[0.0,3.0],[.48,8.5],[1.0,5.0]]}
            var shell:Dictionary=layer("orb")
            shell.anchor="hand";shell.duration=.22;shell.size=5.5;shell.end_size=8.0;shell.color="#ffb75a";shell.glow=.62;shell.count=2;shell.field.aspect=.84;shell.field.distortion=.25
            var arcs:Dictionary=layer("tendril")
            arcs.anchor="hand";arcs.duration=.20;arcs.organic.arms=4.0;arcs.organic.length=15.0;arcs.organic.wave=3.0;arcs.organic.frequency=2.4;arcs.organic.taper=.90;arcs.color="#ff9a3d";arcs.size=3.5;arcs.end_size=.8;arcs.glow=.35;arcs.spread=70.0
            var motes:Dictionary=layer("sparks")
            motes.anchor="hand";motes.duration=.18;motes.color="#fff0c9";motes.size=1.6;motes.end_size=.5;motes.speed=24.0;motes.end_speed=8.0;motes.spread=360.0;motes.gravity=-12.0;motes.count=10;motes.glow=.65
            motes.emitter={"rate":32.0,"life":.14,"life_jitter":.25,"shape":"ring","radius":5.0}
            layers=[core,shell,arcs,motes]
        "aura_cast":
            name="Aura Cast Ribbon"
            seed=2702
            var ribbon:Dictionary=layer("trail")
            ribbon.start=.08;ribbon.duration=.56;ribbon.trail.life=.22;ribbon.trail.rate=60.0;ribbon.trail.break_distance=32.0;ribbon.trail.style="ribbon";ribbon.trail.jitter=1.0;ribbon.size=6.5;ribbon.end_size=.7;ribbon.color="#ff7424";ribbon.glow=.85;ribbon.alpha=.95;ribbon.end_alpha=0.0
            var core:Dictionary=layer("trail")
            core.start=.09;core.duration=.56;core.trail.life=.14;core.trail.rate=60.0;core.trail.break_distance=32.0;core.trail.style="electric";core.trail.jitter=1.2;core.size=2.2;core.end_size=.5;core.color="#fff0c8";core.glow=.95;core.alpha=.95;core.end_alpha=0.0
            var glow:Dictionary=layer("glow")
            glow.anchor="hand";glow.start=.08;glow.duration=.50;glow.size=4.0;glow.end_size=7.0;glow.color="#ff9a38";glow.glow=.68;glow.alpha=.8;glow.end_alpha=.2
            layers=[ribbon,core,glow]
        "aura_hit":
            name="Aura Confirmed Impact"
            seed=2703
            var flash:Dictionary=layer("glow")
            flash.duration=.06;flash.size=9.0;flash.end_size=2.5;flash.color="#fff2d7";flash.glow=1.0;flash.alpha=1.0;flash.end_alpha=0.0
            var wave:Dictionary=layer("shockwave")
            wave.duration=.20;wave.size=3.0;wave.end_size=24.0;wave.color="#ff852b";wave.glow=.9;wave.count=2;wave.field.aspect=.54;wave.field.thickness=2.4;wave.field.distortion=.18
            wave.curves={"alpha":[[0.0,.95],[.12,1.0],[1.0,0.0]],"glow":[[0.0,.9],[.2,.65],[1.0,0.0]]}
            var shards:Dictionary=layer("sparks")
            shards.duration=.22;shards.count=22;shards.spread=360.0;shards.speed=78.0;shards.end_speed=18.0;shards.gravity=115.0;shards.size=2.0;shards.end_size=.5;shards.color="#ffc36c";shards.glow=.58;shards.follow=false
            var arcs:Dictionary=layer("tendril")
            arcs.duration=.14;arcs.organic.arms=5.0;arcs.organic.length=17.0;arcs.organic.wave=3.0;arcs.organic.frequency=2.8;arcs.organic.taper=.92;arcs.color="#ff9a3e";arcs.size=3.0;arcs.end_size=.6;arcs.glow=.55;arcs.follow=false
            layers=[flash,wave,shards,arcs]
        "aura_block":
            name="Aura Guarded Contact"
            seed=2704
            var ring:Dictionary=layer("ring")
            ring.duration=.18;ring.size=5.0;ring.end_size=18.0;ring.color="#ffe8bd";ring.glow=.75;ring.alpha=.9;ring.end_alpha=0.0;ring.follow=false
            var arc:Dictionary=layer("slash")
            arc.duration=.12;arc.size=13.0;arc.end_size=19.0;arc.angle=-12.0;arc.spread=105.0;arc.color="#fff0d0";arc.glow=.58;arc.alpha=.95;arc.end_alpha=0.0;arc.follow=false
            var sparks:Dictionary=layer("sparks")
            sparks.duration=.14;sparks.count=10;sparks.spread=150.0;sparks.angle=180.0;sparks.speed=38.0;sparks.end_speed=12.0;sparks.gravity=70.0;sparks.size=1.4;sparks.end_size=.5;sparks.color="#ffbd66";sparks.glow=.48;sparks.follow=false
            layers=[ring,arc,sparks]
        "aura_miss":
            name="Aura Dissipating Miss"
            seed=2705
            var sparks:Dictionary=layer("sparks")
            sparks.duration=.12;sparks.count=7;sparks.spread=110.0;sparks.angle=180.0;sparks.speed=24.0;sparks.end_speed=7.0;sparks.gravity=48.0;sparks.size=1.3;sparks.end_size=.5;sparks.color="#ff9b46";sparks.glow=.32;sparks.follow=false
            var glow:Dictionary=layer("glow")
            glow.duration=.09;glow.size=4.0;glow.end_size=1.0;glow.color="#ff9b46";glow.glow=.42;glow.follow=false
            layers=[sparks,glow]
        _:
            return {}
    return {"schema":1,"name":name,"seed":seed,"layers":layers}

## Authored ability choreography presets. Each is a distinct silhouette and
## motion language; the presenter supplies recorded 60 Hz anchors from the
## authoritative Ability entities rather than a guessed target-follow path.
static func ability_demo(visual:String,impact:bool=false)->Dictionary:
    var layers:Array=[]
    var name:String=""
    var seed:int=2810
    if impact:
        match visual:
            "bolt":
                name="Bolt Contact · Ember Bloom";seed=2811
                var flash:=layer("glow");flash.duration=.07;flash.size=10.;flash.end_size=2.;flash.color="#fff1d0";flash.glow=1.
                var orb:=layer("orb");orb.duration=.18;orb.size=5.;orb.end_size=19.;orb.color="#ff9b3c";orb.count=3;orb.field.aspect=.88;orb.field.distortion=.3;orb.glow=.85
                var sparks:=layer("sparks");sparks.duration=.24;sparks.count=20;sparks.speed=84.;sparks.end_speed=16.;sparks.spread=360.;sparks.color="#ffd08a";sparks.gravity=90.;sparks.follow=false
                layers=[flash,orb,sparks]
            "blade":
                name="Rift Contact · Crescent Split";seed=2812
                var rift:=layer("rift");rift.duration=.22;rift.size=15.;rift.end_size=3.;rift.field.length=48.;rift.field.aspect=.25;rift.field.distortion=.48;rift.color="#ff9b48";rift.glow=.82;rift.count=2
                var slash:=layer("slash");slash.duration=.16;slash.size=19.;slash.end_size=39.;slash.color="#ffe1a7";slash.glow=.65;slash.spread=145.;slash.follow=false
                var sparks:=layer("sparks");sparks.duration=.22;sparks.count=16;sparks.speed=74.;sparks.end_speed=15.;sparks.spread=150.;sparks.color="#ffc16c";sparks.follow=false
                layers=[rift,slash,sparks]
            "dash":
                name="Rush Contact · Pressure Ring";seed=2813
                var wave:=layer("shockwave");wave.duration=.24;wave.size=4.;wave.end_size=31.;wave.count=3;wave.field.aspect=.55;wave.field.thickness=2.;wave.field.distortion=.2;wave.color="#ff8c32";wave.glow=.85
                var arcs:=layer("tendril");arcs.duration=.16;arcs.organic.arms=5.;arcs.organic.length=24.;arcs.organic.wave=5.;arcs.organic.frequency=3.;arcs.color="#ffc06b";arcs.size=3.;arcs.end_size=.6;arcs.follow=false
                var sparks:=layer("sparks");sparks.duration=.24;sparks.count=24;sparks.speed=100.;sparks.end_speed=20.;sparks.gravity=120.;sparks.color="#ffe1a3";sparks.follow=false
                layers=[wave,arcs,sparks]
            "electric":
                name="Electric Breakthrough · Contact";seed=2814
                var flash:=layer("glow");flash.duration=.06;flash.size=14.;flash.end_size=3.;flash.color="#fff5d9";flash.glow=1.
                var wave:=layer("shockwave");wave.duration=.25;wave.size=4.;wave.end_size=34.;wave.count=2;wave.field.aspect=.62;wave.field.thickness=2.;wave.color="#ff9a35";wave.glow=.92
                var sparks:=layer("sparks");sparks.duration=.30;sparks.count=28;sparks.speed=110.;sparks.end_speed=22.;sparks.gravity=115.;sparks.color="#ffd28a";sparks.follow=false
                var arcs:=layer("lightning");arcs.duration=.18;arcs.size=26.;arcs.end_size=8.;arcs.count=4;arcs.spread=360.;arcs.color="#fff0c4";arcs.glow=.9;arcs.follow=false
                layers=[flash,wave,sparks,arcs]
            "beam":
                name="Beam Contact · Solar Fracture";seed=2815
                var beam:=layer("beam");beam.duration=.18;beam.size=6.;beam.end_size=2.;beam.field.length=45.;beam.field.thickness=3.;beam.field.aim=false;beam.color="#fff0c5";beam.glow=.9
                var wave:=layer("shockwave");wave.duration=.2;wave.size=3.;wave.end_size=23.;wave.count=2;wave.field.aspect=.42;wave.color="#ff9b45";wave.glow=.8
                var sparks:=layer("sparks");sparks.duration=.2;sparks.count=18;sparks.speed=85.;sparks.end_speed=15.;sparks.color="#ffe1a4";sparks.follow=false
                layers=[beam,wave,sparks]
            "vortex":
                name="Vortex Contact · Implosion";seed=2816
                var vortex:=layer("vortex");vortex.duration=.25;vortex.size=25.;vortex.end_size=4.;vortex.count=5;vortex.field.rotation=-720.;vortex.field.aspect=.7;vortex.field.distortion=.65;vortex.color="#ff8536";vortex.glow=.85
                var orb:=layer("orb");orb.duration=.14;orb.size=13.;orb.end_size=2.;orb.color="#ffe0a0";orb.count=3;orb.glow=.9
                var sparks:=layer("sparks");sparks.duration=.22;sparks.count=20;sparks.speed=70.;sparks.end_speed=12.;sparks.gravity=65.;sparks.color="#ffc36d";sparks.follow=false
                layers=[vortex,orb,sparks]
            "wave":
                name="Faultline Contact · Ground Burst";seed=2817
                var wave:=layer("shockwave");wave.duration=.32;wave.size=4.;wave.end_size=42.;wave.count=4;wave.field.aspect=.22;wave.field.thickness=2.4;wave.field.distortion=.24;wave.color="#ff8b32";wave.glow=.9
                var rift:=layer("rift");rift.duration=.22;rift.size=9.;rift.end_size=2.;rift.field.length=62.;rift.field.aspect=.2;rift.field.distortion=.55;rift.angle=0.;rift.color="#ffbc64";rift.glow=.55
                var sparks:=layer("sparks");sparks.duration=.30;sparks.count=22;sparks.speed=90.;sparks.end_speed=20.;sparks.gravity=140.;sparks.color="#ffd08a";sparks.follow=false
                layers=[wave,rift,sparks]
            _:
                return {}
        return {"schema":1,"name":name,"seed":seed,"layers":ability_curves(layers,true)}
    match visual:
        "bolt":
            name="Charged Ember Bolt";seed=2801
            var charge:=layer("orb");charge.duration=.28;charge.size=3.;charge.end_size=8.;charge.color="#ffb75d";charge.count=3;charge.field.aspect=.9;charge.field.distortion=.24;charge.field.rotation=240.;charge.glow=.75
            var motes:=layer("sparks");motes.duration=.24;motes.size=1.5;motes.end_size=.5;motes.speed=22.;motes.end_speed=8.;motes.spread=360.;motes.color="#fff0c9";motes.gravity=-10.;motes.emitter={"rate":30.0,"life":.16,"life_jitter":.2,"shape":"ring","radius":4.0}
            var orb:=layer("orb");orb.start=.28;orb.duration=.82;orb.size=6.;orb.end_size=2.5;orb.color="#ff8f32";orb.count=4;orb.field.aspect=.82;orb.field.distortion=.32;orb.field.rotation=560.;orb.glow=.85
            var vortex:=layer("vortex");vortex.start=.28;vortex.duration=.58;vortex.size=13.;vortex.end_size=3.;vortex.count=3;vortex.field.rotation=640.;vortex.field.aspect=.58;vortex.field.distortion=.42;vortex.color="#ff762c";vortex.glow=.55
            var trail:=layer("trail");trail.start=.28;trail.duration=.78;trail.trail.life=.32;trail.trail.rate=60.;trail.trail.break_distance=28.;trail.trail.style="ribbon";trail.size=5.;trail.end_size=.5;trail.color="#ff9d45";trail.glow=.7
            var core:=layer("trail");core.start=.30;core.duration=.72;core.trail.life=.18;core.trail.rate=60.;core.trail.break_distance=28.;core.trail.style="electric";core.size=1.8;core.end_size=.5;core.color="#fff0c8";core.glow=.85
            layers=[charge,motes,orb,vortex,trail,core]
        "blade":
            name="Crescent Rift Blade";seed=2802
            var charge:=layer("rift");charge.duration=.20;charge.size=8.;charge.end_size=14.;charge.field.length=32.;charge.field.aspect=.28;charge.field.distortion=.38;charge.field.thickness=1.4;charge.color="#ffb46a";charge.glow=.55
            var slash:=layer("slash");slash.start=.20;slash.duration=.20;slash.size=16.;slash.end_size=42.;slash.angle=-24.;slash.spread=155.;slash.color="#ff9b43";slash.glow=.8
            var rift:=layer("rift");rift.start=.20;rift.duration=.23;rift.size=10.;rift.end_size=17.;rift.field.length=48.;rift.field.aspect=.24;rift.field.distortion=.5;rift.field.thickness=2.;rift.color="#ffc16d";rift.glow=.72;rift.count=2
            var trail:=layer("trail");trail.start=.20;trail.duration=.22;trail.trail.life=.22;trail.trail.rate=60.;trail.trail.style="ribbon";trail.trail.break_distance=26.;trail.size=5.;trail.end_size=.5;trail.color="#ffe0a5";trail.glow=.8
            layers=[charge,slash,rift,trail]
        "dash":
            name="Impact Rush";seed=2803
            var charge:=layer("orb");charge.duration=.18;charge.size=3.;charge.end_size=7.;charge.color="#ffb05a";charge.count=2;charge.glow=.75
            var tendril:=layer("tendril");tendril.start=.04;tendril.duration=.20;tendril.organic.arms=4.;tendril.organic.length=20.;tendril.organic.wave=5.;tendril.organic.frequency=3.;tendril.color="#ff8b38";tendril.size=3.;tendril.end_size=.7;tendril.glow=.45
            var trail:=layer("trail");trail.start=.18;trail.duration=.36;trail.trail.life=.30;trail.trail.rate=60.;trail.trail.style="ribbon";trail.trail.break_distance=34.;trail.size=7.;trail.end_size=.5;trail.color="#ff8a2e";trail.glow=.85
            var core:=layer("trail");core.start=.18;core.duration=.34;core.trail.life=.20;core.trail.rate=60.;core.trail.style="electric";core.trail.break_distance=34.;core.size=2.;core.end_size=.5;core.color="#fff0c8";core.glow=.9
            layers=[charge,tendril,trail,core]
        "electric":
            var ability_script=load("res://addons/creature/ability.gd")
            var profile:Dictionary=ability_script.electric_demo()
            name="Electric Breakthrough 0.26";seed=profile.phases[1].effect.seed
            var offsets:Array=[0.0,ability_phase_start(profile,1),ability_phase_start(profile,2)]
            for phase_index in range(3):
                var phase:Dictionary=profile.phases[phase_index]
                if phase.has("effect"):
                    for source in phase.effect.layers:
                        var item:Dictionary=source.duplicate(true)
                        item.start=clampf(float(item.start)+float(offsets[phase_index]),0.,5.)
                        layers.append(item)
                for accent in phase.get("accents",[]):
                    for source in accent.effect.layers:
                        var item:Dictionary=source.duplicate(true)
                        item.anchor=String(accent.anchor)
                        item.start=clampf(float(item.start)+float(offsets[phase_index]),0.,5.)
                        layers.append(item)
        "beam":
            name="Solar Beam Lance";seed=2805
            var charge:=layer("orb");charge.duration=.30;charge.size=3.;charge.end_size=8.;charge.color="#ffb65d";charge.count=3;charge.glow=.75
            var beam:=layer("beam");beam.start=.38;beam.duration=.25;beam.size=5.;beam.end_size=3.;beam.field.length=112.;beam.field.thickness=2.8;beam.field.aim=false;beam.field.distortion=.16;beam.color="#fff0c8";beam.glow=.92
            var arcs:=layer("tendril");arcs.start=.38;arcs.duration=.25;arcs.organic.arms=3.;arcs.organic.length=60.;arcs.organic.wave=5.;arcs.organic.frequency=3.2;arcs.organic.taper=.9;arcs.organic.aim=false;arcs.color="#ff9a40";arcs.size=2.6;arcs.end_size=.6;arcs.glow=.6
            var motes:=layer("sparks");motes.start=.38;motes.duration=.25;motes.size=1.4;motes.end_size=.5;motes.speed=36.;motes.end_speed=8.;motes.color="#ffe8b8";motes.spread=360.;motes.emitter={"rate":28.0,"life":.16,"life_jitter":.2,"shape":"line","radius":8.0}
            layers=[charge,beam,arcs,motes]
        "vortex":
            name="Vortex Comet";seed=2806
            var charge:=layer("orb");charge.duration=.34;charge.size=3.;charge.end_size=9.;charge.color="#ffb65e";charge.count=3;charge.field.rotation=300.;charge.glow=.78
            var vortex:=layer("vortex");vortex.start=.34;vortex.duration=.68;vortex.size=14.;vortex.end_size=4.;vortex.count=5;vortex.field.rotation=720.;vortex.field.aspect=.7;vortex.field.distortion=.62;vortex.color="#ff7e31";vortex.glow=.8
            var orb:=layer("orb");orb.start=.34;orb.duration=.64;orb.size=7.;orb.end_size=3.;orb.color="#ffc26b";orb.count=4;orb.field.rotation=-540.;orb.field.aspect=.85;orb.glow=.75
            var trail:=layer("trail");trail.start=.34;trail.duration=.68;trail.trail.life=.34;trail.trail.rate=60.;trail.trail.style="electric";trail.trail.break_distance=32.;trail.size=5.;trail.end_size=.5;trail.color="#ff9a48";trail.glow=.8
            layers=[charge,vortex,orb,trail]
        "wave":
            name="Faultline Breaker";seed=2807
            var charge:=layer("orb");charge.duration=.24;charge.size=3.;charge.end_size=7.;charge.color="#ffb45a";charge.count=2;charge.glow=.65
            var wave:=layer("shockwave");wave.start=.24;wave.duration=.62;wave.size=3.;wave.end_size=36.;wave.count=4;wave.field.aspect=.22;wave.field.thickness=2.;wave.field.distortion=.22;wave.color="#ff8c35";wave.glow=.9
            var rift:=layer("rift");rift.start=.24;rift.duration=.42;rift.size=8.;rift.end_size=2.;rift.field.length=58.;rift.field.aspect=.2;rift.field.distortion=.52;rift.color="#ffc16b";rift.glow=.6
            var dust:=layer("smoke");dust.start=.24;dust.duration=.30;dust.size=3.;dust.end_size=10.;dust.speed=18.;dust.end_speed=6.;dust.gravity=-18.;dust.color="#9b6544";dust.alpha=.5;dust.end_alpha=0.;dust.follow=false
            layers=[charge,wave,rift,dust]
        _:
            return {}
    return {"schema":1,"name":name,"seed":seed,"layers":ability_curves(layers,false)}

static func ability_phase_start(profile:Dictionary,index:int)->float:
    var total:float=0.
    for i in range(mini(index,profile.phases.size())):total+=float(profile.phases[i].duration)
    return total

static func ability_curves(source:Array,impact:bool)->Array:
    var out:Array=source.duplicate(true)
    var onset:float=.08 if impact else .12
    var hold:float=.62 if impact else .78
    for item in out:
        if item.has("curves"):continue
        var start_size:float=float(item.size)
        var end_size:float=float(item.end_size)
        var peak_size:float=minf(80.0,maxf(start_size,end_size)*1.12)
        var alpha:float=float(item.alpha)
        var end_alpha:float=float(item.end_alpha)
        var glow:float=float(item.glow)
        match String(item.type):
            "orb":
                item.curves={"alpha":[[0.,0.],[onset,alpha],[hold,alpha*.86],[1.,0.]],"size":[[0.,start_size],[.45,peak_size],[1.,end_size]],"glow":[[0.,glow*.2],[.25,glow],[1.,0.]]}
            "vortex":
                item.curves={"alpha":[[0.,0.],[onset,alpha],[hold,alpha*.9],[1.,0.]],"size":[[0.,start_size],[.55,peak_size],[1.,end_size]],"glow":[[0.,glow*.25],[.3,glow],[1.,0.]]}
            "beam":
                item.curves={"alpha":[[0.,0.],[onset,alpha],[.82,alpha],[1.,0.]],"size":[[0.,start_size],[.12,peak_size],[.82,start_size],[1.,end_size]],"glow":[[0.,glow*.25],[.18,glow],[1.,0.]]}
            "shockwave":
                item.curves={"alpha":[[0.,0.],[onset,alpha],[1.,0.]],"size":[[0.,start_size],[.72,peak_size],[1.,end_size]],"glow":[[0.,glow],[.2,glow*.72],[1.,0.]]}
            "rift":
                item.curves={"alpha":[[0.,0.],[onset,alpha],[1.,0.]],"size":[[0.,start_size],[.6,peak_size],[1.,end_size]],"glow":[[0.,glow*.25],[.22,glow],[1.,0.]]}
            "slash":
                item.curves={"alpha":[[0.,0.],[onset,alpha],[.66,alpha*.82],[1.,0.]],"size":[[0.,start_size],[.32,peak_size],[1.,end_size]],"glow":[[0.,glow*.3],[.16,glow],[1.,0.]]}
            "trail":
                item.curves={"alpha":[[0.,0.],[.06,alpha],[.72,alpha*.78],[1.,0.]],"size":[[0.,start_size],[.35,peak_size],[1.,end_size]],"glow":[[0.,glow*.2],[.22,glow],[1.,0.]]}
            "tendril":
                item.curves={"alpha":[[0.,0.],[onset,alpha],[1.,0.]],"size":[[0.,start_size],[.35,peak_size],[1.,end_size]],"glow":[[0.,glow*.2],[.18,glow],[1.,0.]]}
            "smoke":
                item.curves={"alpha":[[0.,alpha],[.3,alpha],[1.,end_alpha]],"size":[[0.,start_size],[1.,end_size]]}
            "sparks","lightning":
                item.curves={"alpha":[[0.,0.],[onset,alpha],[hold,alpha*.82],[1.,0.]],"size":[[0.,start_size],[.4,peak_size],[1.,end_size]],"glow":[[0.,glow*.25],[onset,glow],[1.,0.]]}
    return out
static func num(v: Variant,lo: float,hi: float) -> bool:
    return (v is int or v is float) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi
static func valid(p: Variant) -> bool:
    if not p is Dictionary or p.get("schema")!=1 or not p.get("name") is String or not num(p.get("seed"),0,2147483647) or not p.get("layers") is Array:return false
    if p.layers.is_empty() or p.layers.size()>MAX_LAYERS:return false
    for l in p.layers:
        if not l is Dictionary or not l.get("type") in TYPES or not l.get("anchor") in ANCHORS or not l.get("curve") in CURVES:return false
        for k in ["enabled","follow","collision"]:
            if not l.get(k) is bool:return false
        if not l.get("color") is String or not Color.html_is_valid(l.color) or l.color.length()!=7:return false
        for spec in [["start",0,5],["duration",.05,5],["size",.5,80],["end_size",.5,80],["alpha",0,1],["end_alpha",0,1],["speed",0,200],["end_speed",0,200],["count",1,64],["spread",0,360],["angle",-180,180],["gravity",-200,300],["glow",0,1],["x",-100,100],["y",-100,100]]:
            if not num(l.get(spec[0]),spec[1],spec[2]):return false
        if float(l.start)+float(l.duration)>10:return false
        if l.has("emitter") and (not l.type in PARTICLE_TYPES or not valid_emitter(l.emitter)):return false
        if l.type=="trail":
            if not valid_trail(l.get("trail")):return false
        elif l.has("trail"):return false
        if l.type in ORGANIC_TYPES:
            if not valid_organic(l.get("organic")):return false
        elif l.has("organic"):return false
        if l.type in FIELD_TYPES:
            if not valid_field(l.get("field")):return false
        elif l.has("field"):return false
        if l.has("curves"):
            if not l.curves is Dictionary:return false
            for channel in l.curves:
                if not CHANNELS.has(channel) or not valid_points(channel,l.curves[channel]):return false
    return true
static func duration(p: Dictionary) -> float:
    var d: float=.05
    for l in p.layers:
        d=maxf(d,float(l.start)+layer_duration(l))
    return d
static func curve(u: float,kind: String) -> float:
    u=clampf(u,0,1)
    match kind:
        "ease in":return u*u
        "ease out":return 1-(1-u)*(1-u)
        "smooth":return u*u*(3-2*u)
    return u
# Optional independent absolute-value curves, normalized lifetime t in [0,1].
# Legacy presets remain schema 1 and keep their exact old sampling.
static func valid_points(channel: String,points: Variant) -> bool:
    if not RANGES.has(channel) or not points is Array:return false
    if points.size()<2 or points.size()>MAX_POINTS:return false
    var bounds: Array=RANGES[channel]
    var last: float=-1
    for pt in points:
        if not pt is Array or pt.size()!=2:return false
        if not num(pt[0],0,1) or not num(pt[1],bounds[0],bounds[1]):return false
        if float(pt[0])-last<MIN_GAP-0.00000001:return false
        last=float(pt[0])
    return float(points[0][0])==0.0 and float(points[-1][0])==1.0

static func has_curve(l: Dictionary,channel: String) -> bool:
    return l.has("curves") and l.curves.has(channel)

static func legacy_value(l: Dictionary,channel: String,u: float) -> float:
    if channel=="glow":return float(l.glow)
    var k: float=clampf(u,0,1) if channel=="speed" else curve(u,l.curve)
    return lerpf(float(l[channel]),float(l["end_"+channel]),k)

static func initial_points(l: Dictionary,channel: String) -> Array:
    var out: Array=[]
    # Approximate old easing at 1/8 intervals when enabling custom editing.
    var n: int=1 if channel in ["speed","glow"] or l.curve=="linear" else 8
    for i in range(n+1):
        var t: float=float(i)/n
        out.append([t,legacy_value(l,channel,t)])
    return out

static func sample_points(points: Array,u: float) -> float:
    u=clampf(u,0,1)
    for i in range(1,points.size()):
        var a: Array=points[i-1]
        var b: Array=points[i]
        if u<=float(b[0]):
            return lerpf(float(a[1]),float(b[1]),(u-float(a[0]))/(float(b[0])-float(a[0])))
    return float(points[-1][1])

static func value(l: Dictionary,channel: String,u: float) -> float:
    if has_curve(l,channel):return sample_points(l.curves[channel],u)
    return legacy_value(l,channel,u)

# Exact trapezoidal integration of the piecewise-linear velocity curve.
# Stateless and independent of frame rate, including backwards seeking.
static func speed_distance(l: Dictionary,u: float) -> float:
    u=clampf(u,0,1)
    var age: float=u*float(l.duration)
    if not has_curve(l,"speed"):
        return float(l.speed)*age+(float(l.end_speed)-float(l.speed))*age*u*.5
    var points: Array=l.curves.speed
    var integral: float=0
    for i in range(1,points.size()):
        var a: Array=points[i-1]
        var b: Array=points[i]
        var left: float=float(a[0])
        var right: float=minf(u,float(b[0]))
        if right<=left:break
        var v: float=lerpf(float(a[1]),float(b[1]),(right-left)/(float(b[0])-left))
        integral+=(right-left)*(float(a[1])+v)*.5
        if u<=float(b[0]):break
    return integral*float(l.duration)

static func filename(name: String) -> String:
    var clean: String=""
    for ch in name:
        var code: int=ch.unicode_at(0)
        if ch.is_valid_identifier() or ch.is_valid_int() or ch in ["-"," "] or (code>=0x0400 and code<=0x052f):clean+=ch
    clean=clean.strip_edges().replace(" ","_").left(60)
    return clean if not clean.is_empty() else "effect"
static func save_preset(p: Dictionary,path: String="") -> bool:
    if not valid(p):return false
    if path.is_empty():
        DirAccess.make_dir_recursive_absolute(FOLDER)
        path=FOLDER.path_join(filename(p.name)+".json")
    var f=FileAccess.open(path,FileAccess.WRITE)
    if f==null:return false
    f.store_string(JSON.stringify(p,"  "))
    return true
static func load_preset(path: String) -> Dictionary:
    if not FileAccess.file_exists(path):return {}
    var p: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
    return p if valid(p) else {}
