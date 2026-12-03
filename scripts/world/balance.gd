class_name Balance
extends RefCounted

## Keeping his balance with his feet. A shove gives the body a speed (push()); the body is
## an upside-down pendulum standing on its feet, and what matters is where it is going to
## end up: the "capture point", xi = p + u / OMEGA (p the body over the floor, u its speed).
## - xi stays over the feet: the ankles do it, he sways and comes back.
## - xi leaves the feet: after a moment (he has to notice) he takes a quick step that puts a
##   foot where xi will be when it lands. If one step is not enough he takes another.
## - no step can get there (the shove is too hard, or he is too slow): he tries anyway,
##   one more step if it was a near thing, and goes down in the middle of the last one
##   (`failed`: the owner lets him fall, and calls reset()).
##
## Drunk, he notices later, steps slower and shorter, and puts the foot down a bit off:
## he needs more steps, overshoots and comes back, and falls to a shove a sober man catches.
##
## Plain arithmetic, nothing allocated per tick. The owner only calls step() while `active`
## (a recent shove); a body left alone costs one test.

const OMEGA := 3.3              # sqrt(g / height of the body's middle), 1/s
## Sober .. smashed.
const REACT := Vector2(0.07, 0.17)      # s before the first step
const STEP_TIME := Vector2(0.2, 0.27)   # s a step takes
const STEP_LEN := Vector2(1.3, 1.05)    # longest step, in leg lengths
const FOOT := Vector2(0.11, 0.07)       # m around the feet the ankles can hold
const RETURN := Vector2(1.3, 0.5)       # how keenly the ankles bring him back to the middle
const LIFT := Vector2(0.07, 0.03)       # m the stepping foot leaves the floor
const AIM_GAIN := 0.3                   # smashed: the step is this much too long or short (sd)
const AIM_SIDE := 0.06                  # smashed: and this far off to the side (m, sd)
const FOOT_ONE := 0.05          # m the ankle of one foot alone can hold
const FEET_APART := 0.13        # m the feet keep between them, side to side
const HOME_OFF := 0.07          # m a foot may be from its place before he shuffles it back
const HOME_TIME := 0.28         # s such a shuffle takes
const MAX_STEPS := 6            # catching steps in a row; after that he is not catching it
const FALL_AT := 0.8            # share of his last step done when he goes down
const CALM_TIME := 0.25         # s steady before he is left alone again
const REEL := 0.4               # m/s a back carried over takes the body with it

var drunk := 0.0
var active := false
var failed := false             # he cannot catch it: let him fall (then reset())
var u := Vector3.ZERO           # the shove's speed, m/s: the owner adds it to his own
## The feet on the floor, world (y = how high the foot is off the floor). Kept by this
## while active; the skeleton's modifier pins the feet there (and gives the first ones).
var foot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var need_feet := true           # the feet are not known yet: the modifier must give them
var swing := -1                 # the foot in the air (0 left, 1 right), -1 both down
var leg := 0.3                  # leg length, m (set by the modifier)
var home: Array[Vector3] = [Vector3(0.19, 0, 0), Vector3(-0.19, 0, 0)]   # feet's places, in the body's frame
var strain := 0.0               # m the hips had to come across for the legs to reach (for show)
var steps := 0                  # steps taken since the shove (for show)

var _doomed := false           # this step will not catch it
var _hopeless := false         # and nor would any other
var _forced := false           # carried off whatever his feet do (see doom())
var _urgent := false
var _react := 0.0
var _calm := 0.0
var _t := 0.0
var _dur := 0.2
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _last := -1
var _gain := 1.0
var _side := 0.0
var _replan := false
var _pivot := Vector3.ZERO
var _d := 0.0


func reset() -> void:
	active = false
	failed = false
	u = Vector3.ZERO
	swing = -1
	need_feet = true
	strain = 0.0
	steps = 0
	_doomed = false
	_forced = false
	_react = 0.0
	_calm = 0.0
	_last = -1


## A shove on the whole body (m/s, world).
func push(dv: Vector3) -> void:
	u.x += dv.x
	u.z += dv.z
	_calm = 0.0
	if not active:
		active = true
		need_feet = true
		steps = 0
		_react = 0.0
		_last = -1
		_doomed = false
		_forced = false
	elif swing >= 0:
		_replan = true


## Something else has him going over (his back carried right over, say), towards `dir`:
## he staggers a step that way and goes down.
func doom(dir: Vector3) -> void:
	push(_flat(dir).normalized() * REEL)
	_forced = true


## One tick. pos, basis: where the body is and how it is turned (basis.z forwards).
func step(pos: Vector3, basis: Basis, dt: float) -> void:
	_d = clampf(drunk, 0.0, 1.0)
	var p := Vector3(pos.x, 0.0, pos.z)
	if need_feet:
		# Not told yet where the feet really are: where they should be.
		foot[0] = p + _flat(basis * home[0])
		foot[1] = p + _flat(basis * home[1])
	var xi := p + u / OMEGA
	var a := foot[0]
	var b := foot[1]
	a.y = 0.0
	b.y = 0.0
	var mid := (a + b) * 0.5
	var margin := lerpf(FOOT.x, FOOT.y, _d)
	if swing >= 0 and _urgent:
		# One foot down. (His weight is not all on it yet: he still pushes from between
		# where the two feet were, so he does not fall off sideways while he steps.)
		a = b if swing == 0 else a
		b = _pivot
		margin = FOOT_ONE
	# The ankles push from the point under the feet that brings xi back to the middle,
	# as far as the feet reach.
	var want := xi + (xi - mid) * lerpf(RETURN.x, RETURN.y, _d)
	var on := Geometry3D.get_closest_point_to_segment(want, a, b)
	var cop := on + (want - on).limit_length(margin)
	u += (p - cop) * (OMEGA * OMEGA * dt)
	xi = p + u / OMEGA

	if swing >= 0:
		_t += dt
		if _replan and _urgent and _t < _dur * 0.5:
			_aim(xi, basis, _dur - _t)
		_replan = false
		var e := minf(1.0, _t / _dur)
		var s := e * e * (3.0 - 2.0 * e)
		var f := _from.lerp(_to, s)
		f.y = lerpf(LIFT.x, LIFT.y, _d) * 4.0 * e * (1.0 - e) * (1.0 if _urgent else 0.6)
		foot[swing] = f
		# Just short of catching it, he gets one more step in before going down.
		if _doomed and e >= FALL_AT and (_hopeless or steps > 0):
			failed = true
		elif e >= 1.0:
			foot[swing] = _to
			_last = swing
			swing = -1
			steps += 1
		return

	if _forced:
		_start(xi, basis)
		return
	var off := xi.distance_to(Geometry3D.get_closest_point_to_segment(xi, a, b)) - margin
	if off > 0.0:
		_calm = 0.0
		_react += dt
		# The first step waits for him to notice; the next ones follow at once.
		if _react >= lerpf(REACT.x, REACT.y, _d) or steps > 0:
			_start(xi, basis)
		return
	_react = 0.0
	if u.length() > 0.25:
		_calm = 0.0
		return
	# Steady again. Feet left far from their places are brought back, one at a time.
	_calm += dt
	if _calm < 0.1:
		return
	var worst := -1
	var far := HOME_OFF
	for i in 2:
		var h := p + _flat(basis * home[i])
		var dist := h.distance_to(foot[i])
		if dist > far:
			far = dist
			worst = i
	if worst >= 0:
		swing = worst
		_urgent = false
		_doomed = false
		_forced = false
		_t = 0.0
		_dur = HOME_TIME
		_from = foot[worst]
		_to = p + _flat(basis * home[worst])
		_calm = 0.1
	elif _calm > CALM_TIME:
		active = false
		u = Vector3.ZERO
		steps = 0


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Starts a step to catch himself: which foot, and where it must land.
func _start(xi: Vector3, basis: Basis) -> void:
	_dur = lerpf(STEP_TIME.x, STEP_TIME.y, _d)
	var grow := exp(OMEGA * _dur)
	var right := _flat(basis.x).normalized()      # his left, in fact: the side foot 0 is on
	var fall := (xi - (foot[0] + foot[1]) * 0.5)
	fall.y = 0.0
	fall = fall.normalized()
	# The foot that has room on its own side to get under xi; if both have, the one left
	# behind, and not the same one twice.
	var best := 0
	var best_score := -INF
	for i in 2:
		var st := foot[1 - i]
		st.y = 0.0
		var k := 1.0 if i == 0 else -1.0
		var from := _under(xi, st, (st + foot[i]) * 0.5)
		var land := from + (xi - from) * grow
		var score := (land - st).dot(right) * k
		score += (st - foot[i]).dot(fall) * 0.6
		if i != _last:
			score += 0.1
		if score > best_score:
			best_score = score
			best = i
	swing = best
	_urgent = true
	_t = 0.0
	_from = foot[best]
	_from.y = 0.0
	_pivot = (foot[0] + foot[1]) * 0.5
	_pivot.y = 0.0
	_gain = 1.0 + randfn(0.0, AIM_GAIN) * _d
	_side = randfn(0.0, AIM_SIDE) * _d
	_aim(xi, basis, _dur)
	_react = 0.0


## Where the stepping foot must land, with `left` seconds to go: where xi will be by then
## (it runs away from the standing foot), as far as the leg can reach.
func _aim(xi: Vector3, basis: Basis, left: float) -> void:
	var st := foot[1 - swing]
	st.y = 0.0
	var k := 1.0 if swing == 0 else -1.0
	var right := _flat(basis.x).normalized()
	var from := _under(xi, st, _pivot)
	var land := from + (xi - from) * exp(OMEGA * left)
	# Not right under it but a little to its own side: the feet stay apart, and xi is
	# still within what that foot holds.
	land += right * (k * lerpf(FOOT.x, FOOT.y, _d) * 0.9)
	var go := land - _from
	var across := Vector3(-go.z, 0.0, go.x).normalized()
	var to := _from + (go * _gain + across * _side).limit_length(leg * lerpf(STEP_LEN.x, STEP_LEN.y, _d))
	# Never across the other foot.
	var side := (to - st).dot(right) * k
	if side < FEET_APART:
		to += right * (k * (FEET_APART - side))
	_to = to
	# What is left to catch after this step. Past what the next step could make up
	# (it grows meanwhile), there is no catching it.
	var miss := land.distance_to(to) - FOOT_ONE
	var reach := leg * lerpf(STEP_LEN.x, STEP_LEN.y, _d)
	var limit := reach / (exp(OMEGA * _dur) - 1.0)
	_hopeless = _forced or miss > limit * 2.0 or steps >= MAX_STEPS
	_doomed = _hopeless or miss > limit


## The point he pushes from with one foot down (at `st`, the other just left `pivot`),
## the nearest he can get to under xi.
static func _under(xi: Vector3, st: Vector3, pivot: Vector3) -> Vector3:
	var on := Geometry3D.get_closest_point_to_segment(xi, st, Vector3(pivot.x, 0.0, pivot.z))
	return on + (xi - on).limit_length(FOOT_ONE)
