extends RefCounted
## 60 Hz ability contracts. Geometry resolves through AbilityWorld's single
## pending-contact path; authored phase clips are presentation/motion data.
const Ability=preload("res://addons/creature/ability.gd")
const Motion=preload("res://lab/hybrid091/motion.gd")
const Body=preload("res://lab/body_ankle_069.gd")
const CHANNELS=["hips","chest","head","shoulder_near","elbow_near","shoulder_far","elbow_far","thigh_near","knee_near","thigh_far","knee_far"]
const ACTIONS:Array[String]=["energy_bolt","energy_blade","impact_dash","electric_breakthrough","beam_lance","vortex_orb","ground_breaker"]
const NAMES:Dictionary={"energy_bolt":"Charged Ember Bolt","energy_blade":"Crescent Rift","impact_dash":"Impact Rush","electric_breakthrough":"Electric Breakthrough","beam_lance":"Solar Beam Lance","vortex_orb":"Vortex Comet","ground_breaker":"Faultline Breaker"}
static var _content_signature:int=0
const DATA={
    "energy_bolt":{"motion":{"profile":"energy_bolt","release":17,"length":50,"anchor":"hand_near"},"movement":{"speed":0.},"interaction":{"kind":"projectile","first":17,"last":17,"radius":3.5,"speed":3.2,"range":105.},"impact":{"damage":12,"hitstun":14,"blockstun":7,"freeze":3,"push":1.4,"severity":0},"visual":"bolt","lifecycle":{"life":40}},
    "energy_blade":{"motion":{"profile":"energy_blade","release":22,"length":45,"anchor":"hand_far"},"movement":{"speed":0.},"interaction":{"kind":"blade","first":22,"last":27,"radius":2.5,"length":22.},"impact":{"damage":16,"hitstun":18,"blockstun":8,"freeze":4,"push":1.8,"severity":1},"visual":"blade","lifecycle":{"life":45}},
    "impact_dash":{"motion":{"profile":"impact_dash","release":17,"length":49,"anchor":"hand_near"},"movement":{"speed":1.85,"first":11,"last":25,"distance":15.},"interaction":{"kind":"hand","first":24,"last":32,"radius":3.},"impact":{"damage":14,"hitstun":20,"blockstun":8,"freeze":4,"push":1.8,"severity":1},"visual":"dash","lifecycle":{"life":49}},
    "electric_breakthrough":{"motion":{"profile":"electric_breakthrough","release":56,"length":86,"anchor":"hand_near"},"movement":{"speed":1.85,"first":29,"last":56,"distance":22.},"interaction":{"kind":"hand","first":62,"last":64,"radius":4.2},"impact":{"damage":30,"hitstun":28,"blockstun":12,"freeze":6,"push":4.2,"launch":-2.4,"severity":2},"visual":"electric","lifecycle":{"life":86}},
    "beam_lance":{"motion":{"profile":"beam_lance","release":23,"length":57,"anchor":"hand_near"},"movement":{"speed":0.},"interaction":{"kind":"beam","first":23,"last":37,"radius":4.2,"length":110.},"impact":{"damage":20,"hitstun":22,"blockstun":10,"freeze":5,"push":2.2,"severity":1},"visual":"beam","lifecycle":{"life":57}},
    "vortex_orb":{"motion":{"profile":"vortex_orb","release":20,"length":56,"anchor":"hand_far"},"movement":{"speed":0.},"interaction":{"kind":"projectile","first":20,"last":20,"radius":4.2,"speed":3.6,"range":118.,"trajectory":"arc","arc_height":-6.},"impact":{"damage":18,"hitstun":22,"blockstun":9,"freeze":4,"push":2.0,"severity":1},"visual":"vortex","lifecycle":{"life":56}},
    "ground_breaker":{"motion":{"profile":"ground_breaker","release":14,"length":54,"anchor":"hand_far"},"movement":{"speed":0.},"interaction":{"kind":"wave","first":14,"last":14,"radius":6.5,"speed":4.8,"range":120.},"impact":{"damage":22,"hitstun":26,"blockstun":11,"freeze":6,"push":3.8,"launch":-2.2,"severity":2},"visual":"wave","lifecycle":{"life":54}}
}

static func has_action(id:String)->bool:return DATA.has(id)
static func get_profile(id:String)->Dictionary:return DATA.get(id,{})

static func _pose(base:Dictionary,changes:Dictionary,root_x:float=0.,root_y:float=0.)->Dictionary:
    var out:Dictionary=base.duplicate(true)
    for id in changes:out.angles[id]=float(changes[id])
    out.root=[root_x,root_y]
    return out

static func _aim_pose(base:Dictionary,changes:Dictionary,anchor:String,reach:Vector2,shoulder_turn:float,root_x:float=0.,root_y:float=0.)->Dictionary:
    var authored:Dictionary=changes.duplicate(true)
    authored["shoulder_turn"]=shoulder_turn
    var out:Dictionary=_pose(base,authored,root_x,root_y)
    var rig=Body.make_rig()
    rig.evaluate(out)
    return rig.solve_ik(out,anchor,rig.point("hips")+reach,32)

static func motion_profile(id:String)->Dictionary:
    if id=="electric_breakthrough":
        var electric:Dictionary=Ability.electric_demo()
        var poses:Array=[electric.start_pose]
        for phase in electric.phases:
            poses.append(phase.pose)
            for key in phase.get("keys",[]):poses.append(key.pose)
        for pose in poses:
            for channel in ["hips","chest","head","shoulder_turn"]:
                if not pose.angles.has(channel):pose.angles[channel]=0.
        var electric_contact:Dictionary={"hips":-8.,"chest":-14.}
        electric.phases[2].pose=_aim_pose(electric.start_pose,electric_contact,"hand_near",Vector2(24.,-17.),0.,4.,0.)
        return electric
    var a:Dictionary=Ability.defaults()
    var rest:Dictionary=a.start_pose.duplicate(true)
    for channel in ["hips","chest","head"]:
        if not rest.angles.has(channel):rest.angles[channel]=0.
    var charge:Dictionary={}
    var dash:Dictionary={}
    var contact:Dictionary={}
    var contact_pose:Dictionary={}
    for phase in a.phases:
        phase.erase("effect")
        phase.erase("effect_ref")
        phase.erase("accents")
        phase.erase("keys")
    match id:
        "energy_bolt":
            a.name="Charged Ember Bolt"
            a.anchor="hand_near";a.damage=12;a.reach=15.;a.dash_speed=80.
            a.phases[0].duration=.28;a.phases[1].duration=.14;a.phases[2].duration=.08;a.phases[3].duration=.32
            charge={"hips":7.,"chest":14.,"head":-4.,"shoulder_near":58.,"elbow_near":-142.,"shoulder_far":-38.,"elbow_far":-86.}
            dash={"hips":-5.,"chest":-13.,"head":-2.,"shoulder_near":-72.,"elbow_near":-18.,"shoulder_far":-25.,"elbow_far":-82.}
            contact={"hips":-3.,"chest":-8.,"shoulder_near":-58.,"elbow_near":-32.}
            var bolt_mid:Dictionary=dash.duplicate(true)
            bolt_mid.merge({"shoulder_near":-42.,"elbow_near":-48.},true)
            a.phases[1].keys=[{"u":.42,"pose":_pose(rest,bolt_mid,1.,0.)}]
        "energy_blade":
            a.name="Crescent Rift"
            a.anchor="hand_far";a.damage=16;a.reach=24.;a.dash_speed=80.
            a.phases[0].duration=.20;a.phases[1].duration=.16;a.phases[2].duration=.08;a.phases[3].duration=.30
            charge={"hips":17.,"chest":21.,"head":-7.,"shoulder_turn":0.,"shoulder_far":82.,"elbow_far":-144.,"shoulder_near":-32.,"elbow_near":-76.}
            dash={"hips":-18.,"chest":-24.,"head":-4.,"shoulder_turn":65.,"shoulder_far":-98.,"elbow_far":-14.,"shoulder_near":44.,"elbow_near":-66.}
            contact={"hips":14.,"chest":14.,"head":-12.6,"shoulder_turn":90.,"shoulder_near":7.6978,"elbow_near":-157.235,"shoulder_far":-134.596,"elbow_far":7.6272,"thigh_near":-41.592,"knee_near":50.742,"thigh_far":5.57,"knee_far":22.14}
            contact_pose=_pose(rest,contact,5.0056,2.8817)
            var blade_mid_a:Dictionary=dash.duplicate(true)
            blade_mid_a.merge({"chest":-8.,"shoulder_turn":35.,"shoulder_far":-40.,"elbow_far":-62.},true)
            var blade_mid_b:Dictionary=dash.duplicate(true)
            blade_mid_b.merge({"hips":-22.,"chest":-28.,"shoulder_turn":80.,"shoulder_far":-110.,"elbow_far":-8.},true)
            a.phases[1].keys=[{"u":.38,"pose":_pose(rest,blade_mid_a,1.,1.)},{"u":.72,"pose":_pose(rest,blade_mid_b,3.,0.)}]
        "impact_dash":
            a.name="Impact Rush"
            a.anchor="hand_near";a.damage=14;a.reach=22.;a.dash_speed=180.
            a.phases[0].duration=.18;a.phases[1].duration=.24;a.phases[2].duration=.10;a.phases[3].duration=.28
            charge={"hips":10.,"chest":18.,"head":-4.,"shoulder_turn":0.,"shoulder_near":38.,"elbow_near":-138.,"shoulder_far":-48.,"elbow_far":-82.}
            dash={"hips":-12.,"chest":-23.,"head":3.,"shoulder_turn":0.,"shoulder_near":38.,"elbow_near":-40.,"shoulder_far":-50.,"elbow_far":-80.}
            contact={"hips":-8.,"chest":-14.}
            contact_pose=_aim_pose(rest,contact,"hand_near",Vector2(18.,-12.),0.,4.,0.)
            var rush_a:Dictionary=dash.duplicate(true)
            rush_a.merge({"thigh_near":32.,"knee_near":-24.,"thigh_far":-42.,"knee_far":48.},true)
            var rush_b:Dictionary=dash.duplicate(true)
            rush_b.merge({"thigh_near":-42.,"knee_near":46.,"thigh_far":40.,"knee_far":-22.},true)
            a.phases[1].keys=[{"u":.22,"pose":_pose(rest,rush_a,2.,0.)},{"u":.52,"pose":_pose(rest,rush_b,5.,-1.)},{"u":.80,"pose":_pose(rest,rush_a,7.,0.)}]
        "beam_lance":
            a.name="Solar Beam Lance"
            a.anchor="hand_near";a.damage=20;a.reach=30.;a.dash_speed=80.
            a.phases[0].duration=.30;a.phases[1].duration=.08;a.phases[2].duration=.24;a.phases[3].duration=.32
            charge={"hips":8.,"chest":17.,"head":-5.,"shoulder_near":56.,"elbow_near":-145.,"shoulder_far":-40.,"elbow_far":-80.}
            dash={"hips":-5.,"chest":-12.,"shoulder_near":-76.,"elbow_near":-8.,"shoulder_far":-35.,"elbow_far":-70.}
            contact={"hips":-7.,"chest":-12.,"shoulder_near":-82.,"elbow_near":-4.,"shoulder_far":-24.,"elbow_far":-85.}
        "vortex_orb":
            a.name="Vortex Comet"
            a.anchor="hand_far";a.damage=18;a.reach=30.;a.dash_speed=80.
            a.phases[0].duration=.34;a.phases[1].duration=.18;a.phases[2].duration=.10;a.phases[3].duration=.30
            charge={"hips":12.,"chest":20.,"head":-9.,"shoulder_far":72.,"elbow_far":-128.,"shoulder_near":-35.,"elbow_near":-80.}
            dash={"hips":-9.,"chest":-18.,"head":-2.,"shoulder_far":-74.,"elbow_far":-18.,"shoulder_near":-48.,"elbow_near":-78.}
            contact={"hips":-5.,"chest":-10.,"shoulder_far":-60.,"elbow_far":-28.}
        "ground_breaker":
            a.name="Faultline Breaker"
            a.anchor="hand_far";a.damage=22;a.reach=30.;a.dash_speed=80.
            a.phases[0].duration=.24;a.phases[1].duration=.14;a.phases[2].duration=.18;a.phases[3].duration=.32
            charge={"hips":24.,"chest":12.,"head":4.,"shoulder_far":42.,"elbow_far":-128.,"thigh_far":-38.,"knee_far":58.,"shoulder_near":-42.}
            dash={"hips":-22.,"chest":-20.,"head":-1.,"shoulder_far":-100.,"elbow_far":-10.,"thigh_far":26.,"knee_far":-28.,"shoulder_near":-54.}
            contact={"hips":-16.,"chest":-15.,"shoulder_far":-92.,"elbow_far":-16.,"thigh_far":20.,"knee_far":-20.}
        _:
            return {}
    a.start_pose=rest.duplicate(true)
    a.phases[0].pose=_pose(rest,charge,-2.,1.)
    a.phases[1].pose=_pose(rest,dash,3.,0.)
    a.phases[2].pose=contact_pose if not contact_pose.is_empty() else _pose(rest,contact,2.,0.)
    a.phases[3].pose=rest.duplicate(true)
    return a

static func compile_clip(id:String)->Dictionary:
    var profile:Dictionary=motion_profile(id)
    if profile.is_empty() or not Ability.valid(profile):return {}
    var authored:Dictionary=Ability.compile(profile)
    if authored.is_empty():return {}
    authored.events=[]
    var last:int=roundi(float(authored.duration)*60.0)
    var channels:Array=CHANNELS.duplicate()
    if id in ["energy_blade","impact_dash","electric_breakthrough"]:channels.append("shoulder_turn")
    var clip:Dictionary=Motion.compile(authored,0,last,channels,60)
    clip.markers={}
    clip.loop=false
    return clip

static func phase_ticks(id:String)->Dictionary:
    var profile:Dictionary=motion_profile(id)
    if profile.is_empty():return {}
    return {"charge_end":roundi(Ability.phase_start(profile,1)*60.0),"dash_end":roundi(Ability.phase_start(profile,2)*60.0),"contact_end":roundi(Ability.phase_start(profile,3)*60.0),"recovery_end":roundi(Ability.phase_start(profile,4)*60.0)}

static func signature() -> int:
    if _content_signature!=0:return _content_signature
    # Hash authored profile data only. Compiled clips contain floating-point
    # solver output and must not become a cross-platform simulation signature.
    _content_signature=hash(var_to_bytes(DATA))
    if _content_signature==0:_content_signature=1
    return _content_signature
