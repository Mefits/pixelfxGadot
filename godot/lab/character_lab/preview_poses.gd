extends RefCounted
## A presentation-only pose for matching the frontal Enlightened reference.
## It is never sent to combat or Choreography simulation.
const Neutral=preload("res://lab/body_weighted_057.gd")

static func reference_fit()->Dictionary:
    var pose:Dictionary=Neutral.stance()
    pose.angles.shoulder_near=-35.
    pose.angles.shoulder_far=35.
    pose.angles.elbow_near=25.
    pose.angles.elbow_far=-25.
    return pose
