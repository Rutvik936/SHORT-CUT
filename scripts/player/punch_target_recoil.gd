extends SkeletonModifier3D

var direction := Vector3.RIGHT
var delay := .05
var duration := .55
var elapsed := 0.0

func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	if not rig:
		queue_free()
		return
	elapsed += delta
	var t := clampf((elapsed-delay)/duration,0.,1.)
	var decay := smoothstep(0.,.18,t) * (1.-smoothstep(.18,1.,t))
	for index in rig.get_bone_count():
		var label := rig.get_bone_name(index).to_lower()
		var amount := 0.0
		if "hair" in label:
			amount = 0.13 * smoothstep(0.0, 0.025, elapsed)
		elif label.ends_with("head") or label.ends_with("neck"):
			amount = 0.12
		elif label.ends_with("chest") or label.ends_with("spine2"):
			amount = 0.07
		if amount > 0:
			var pose := rig.get_bone_pose_rotation(index)
			var axis := rig.get_bone_global_pose(index).basis.inverse() * direction
			rig.set_bone_pose_rotation(index, pose * Quaternion(axis.normalized(), amount * decay))
	if t >= 1.:
		queue_free()
