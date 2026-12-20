extends Node3D
## Supply the same Hunter used by the road director with the runner's
## moving shoulders, the forest's actual trunks and this chapter's camera.
const Road=preload("res://scripts/chase/chase.gd")
const Beat=Road.Beat
const DIRECT=Road.DIRECT
class RunnerMotion extends "res://scripts/chapters/chase_motion.gd":
	var torso
	func shoulder(side):
		var bone=torso._arms[int(side>0)]
		return torso.rig.to_global(torso.rig.get_bone_global_pose(bone).origin)

var hunter=preload("res://scripts/chase/hunter.gd").new()
var motion=RunnerMotion.new()
var actor
var storm
var intro
var encounter
var cam
var reaction
var game
var kind="GRAB"
var q_stage=Beat.FREE
var q_age=0.
var actor_side=1.
var side=1.
var bike={}
var local=Vector3.ZERO
var speed=0.
var clock=0.
var depth=0.
var target=0.
var throw_phase=0.
var trunks=[[],[]]

func setup(g,road):
	game=g
	actor=g.actor
	cam=g.shot
	reaction=g.reaction
	motion.actor=actor
	motion.torso=g.body
	motion.grove=g
	hunter.rig=motion
	hunter.actor=actor
	hunter.path=self
	hunter.c=self
	add_child(hunter)
	# Transfer the existing audio pool and shade particles before the road
	# unloads. No rain, storm lights or bike controller run in the forest.
	storm=road.storm
	storm.reset()
	storm.reparent(self,false)
	storm.transform=Transform3D.IDENTITY
	storm.intro=null
	storm.game=null
	var bounce=road.intro.bounce.duplicate()
	add_child(bounce)
	bounce.hide()
	intro={"bounce":bounce,"scare":g.pursuit.aura}
	encounter={"departure":g.pursuit.blink}
	for n in g.grove.trail.get_node("Corridor").get_children():
		if n.name.begins_with("Trunk"):
			var p=n.position
			trunks[int(p.x>0)].append(Vector2(-p.z,p.x))
	for row in trunks:row.sort()

func _notification(what):
	if what==NOTIFICATION_PREDELETE and is_instance_valid(motion):motion.free()

func point(station,lane,y):
	return Vector3(lane,y,-station)

func _runner():
	local=game.player.position
	depth=-local.z
	speed=game.pursuit.RUN_SPEED
	# Hunter forecasts in normal-time velocity even during the C window.
	bike={"global_position":game.player.global_position,"global_basis":global_basis,"velocity":-global_basis.z*speed}

func begin(flank):
	_runner()
	actor_side=flank
	side=flank
	q_stage=Beat.WINDUP
	q_age=0.
	clock=game.age
	hunter.old=game.watcher.at
	hunter.last_pose_time=clock
	hunter.start_attack()

func chant():
	q_age=0.
	q_stage=Beat.CHANT

func repel():
	if q_stage!=Beat.CHANT:return
	hunter.resolve()
	q_stage=Beat.REPEL
	q_age=0.
	storm.burst("shade",hunter.old+Vector3.UP)
	storm.cue("blink",local,-9.,1.38)

func sample(dt):
	_runner()
	q_age+=dt
	clock+=dt*(reaction.SLOW if q_stage==Beat.CHANT else 1.)
	hunter.tick(0.)
	game.watcher.at=hunter.old
	if q_stage==Beat.CHANT:
		reaction.track(cam,hunter.hand,hunter.last_side)
	if q_stage==Beat.REPEL and q_age>=.72:
		finish()

func finish():
	if q_stage==Beat.FREE:return
	hunter._fill(false)
	hunter.warp_time=-1.
	q_stage=Beat.FREE
	actor.hair.panel.material_override=null
	intro.scare.hide()
	encounter.departure.reset()
	actor.hide()
