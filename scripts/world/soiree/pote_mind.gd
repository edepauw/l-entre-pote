class_name PoteMind
extends RefCounted

## What a pote feels like doing, and doing it. Four envies, 0..1, that rise as the evening
## goes on:
## - soif: a glass answers it (each sip). Dancing makes him thirsty.
## - bouger: the dance floor answers it. Drink makes him want to move, and the drunker he
##   is the more it pulls him to the floor.
## - causer: a group answers it, when there is someone to talk to.
## - repos: dancing, walking about, drink and falls wear him out; leaning on a table answers
##   it (and there is often someone to talk to there).
## Every second or so he weighs them, each pote with his own tastes, against just hanging
## about. He sticks with what he does for a while and unless something else clearly wins, so
## he does not flit; an activity that is over (the glass is in his hand, the floor is full,
## nobody came to talk) has him choose again at once. Nothing says "after a drink, dance":
## it comes out of the envies (drink → bouger up, soif down; dancing → soif up...).

const RISE := {"soif": 0.006, "bouger": 0.004, "causer": 0.005, "repos": 0.0015}  # a second
const TIRING := {"danse": 0.012, "marche": 0.004}   # repos a second, dancing / walking
const FALL_TIRES := 0.15
const THIRSTY_DANCING := 2.0    # soif rises this much faster on the floor
const ANSWER := {"bouger": 0.03, "causer": 0.025, "repos": 0.035}     # a second, while answered
const ALSO := 0.6               # an envie answered on the side, at this share
const SIP_QUENCH := 1.1         # soif off per glass drunk
const SIP_MOVE := 0.3           # bouger up per glass drunk
const IDLE := 0.22              # how much hanging about is worth
## He keeps at what he does until that envie is down to SATED, unless another one beats it
## by SWITCH (thirst at the dance floor, say).
const SATED := 0.12
const SWITCH := 0.3
const MIN_TIME := 6.0           # s before he drops something for something else
const CHOOSE := Vector2(0.8, 1.4)
const REFUSED := 6.0            # s before he tries again what just failed (full floor...)
const SAY := {"soif": ["Soif !", "Une mousse !", "À boire !"], "bouger": ["Ça danse ?", "Allez, on bouge !", "J'adore ce son !"],
	"causer": ["Hé, les gars !", "Tu sais quoi ?", "Alors, quoi de neuf ?"], "repos": ["Pfiou…", "Je me pose.", "Mes jambes…"]}

var body: PoteBody
var room: Soiree
var envies := {"soif": 0.0, "bouger": 0.0, "causer": 0.0, "repos": 0.0}
var gout := {"soif": 1.0, "bouger": 1.0, "causer": 1.0, "repos": 1.0}
var act: Activite
var drank := 0.0                # glasses, all told
var _choose := 0.0
var _refused := {}


func _init(b: PoteBody, r: Soiree) -> void:
	body = b
	room = r
	for k in envies:
		envies[k] = randf_range(0.1, 0.6)
		gout[k] = randf_range(0.7, 1.3)
	envies.repos = randf_range(0.0, 0.2)
	_choose = randf_range(0.0, CHOOSE.y)
	b.gulped.connect(_gulped)
	b.fell.connect(_fell)
	b.got_up.connect(func() -> void: envies.repos = minf(1.0, envies.repos + FALL_TIRES))


func _gulped(a: float) -> void:
	drank += a
	envies.soif = maxf(0.0, envies.soif - a * SIP_QUENCH)
	envies.bouger = minf(1.0, envies.bouger + a * SIP_MOVE)


func _fell() -> void:
	if act != null:
		act.stop(body)
		act = null
	body.doing = "zzz" if body.out_cold else "par terre"


func tick(dt: float) -> void:
	var dancing := act is ActDanser and act.answering(body)
	envies.soif += RISE.soif * dt * (THIRSTY_DANCING if dancing else 1.0)
	envies.bouger += RISE.bouger * dt * (0.6 + body.drunk)
	envies.causer += RISE.causer * dt
	var tiring := RISE.repos + (TIRING.danse if dancing else (TIRING.marche if body.vel.length() > 0.3 else 0.0))
	envies.repos += tiring * dt * (1.0 + minf(body.drunk, 1.0))
	if act != null and act.envie != "" and act.answering(body):
		envies[act.envie] -= ANSWER.get(act.envie, 0.0) * dt
	var also := act.also(body) if act != null else ""
	if also != "":
		envies[also] -= ANSWER.get(also, 0.0) * ALSO * dt
	for k in envies:
		envies[k] = clampf(envies[k], 0.0, 1.0)
	body.thirst = envies.soif
	for k in _refused.keys():
		_refused[k] -= dt
		if _refused[k] <= 0.0:
			_refused.erase(k)
	if body.down:
		return
	if act != null:
		act.time += dt
		act.tick(body, dt)
	_choose -= dt
	if act == null or act.done or _choose <= 0.0:
		_choose = randf_range(CHOOSE.x, CHOOSE.y)
		if not body.busy():
			_pick()


## What each thing is worth to him now.
func scores() -> Dictionary:
	var d := minf(body.drunk, 1.0)
	return {
		"soif": envies.soif * gout.soif * 1.2 if body.beer() <= 0.02 else 0.0,
		"bouger": envies.bouger * gout.bouger * (0.5 + d),
		"causer": envies.causer * gout.causer * (1.0 - 0.3 * d),
		"repos": envies.repos * gout.repos * (0.8 + 0.4 * d),
		"": IDLE,
	}


func _pick() -> void:
	var now := ""
	if act != null and not act.done:
		if act.time < MIN_TIME:
			return
		now = act.envie
	elif act != null and act.done:
		if act.time < 1.0 and act.envie != "":
			_refused[act.envie] = REFUSED       # it did not work out (full floor...)
	var sc := scores()
	var best := ""
	var best_v := -1.0
	for k in sc:
		if _refused.has(k) or (k == now and act != null and not act.done):
			continue
		if sc[k] > best_v:
			best_v = sc[k]
			best = k
	if act != null and not act.done:
		# Keep at it while it still answers something, unless something else clearly wins.
		var keep: float = sc.get(now, IDLE)
		if now == "":
			if best_v < IDLE + 0.08:
				return
		elif envies[now] > SATED and best_v < keep + SWITCH:
			return
	if room.follow == body.id:
		print("t=%4ds  #%d %3d%%  %-13s → %-13s  soif %.2f bouger %.2f causer %.2f repos %.2f  verre %.0f%%" % [int(room.now()), body.id,
			roundi(body.drunk * 100.0), act.nom if act else "-", _make(best).nom, envies.soif, envies.bouger, envies.causer, envies.repos, body.beer() * 100.0])
	if act != null:
		act.stop(body)
	act = _make(best)
	act.room = room
	act.start(body)
	body.doing = act.nom
	if SAY.has(best) and randf() < 0.6:
		body.say(SAY[best][randi() % SAY[best].size()], Color(0.85, 0.95, 1.0), 1.8)


func _make(k: String) -> Activite:
	match k:
		"soif":
			return ActBoire.new()
		"bouger":
			return ActDanser.new()
		"causer":
			return ActDiscuter.new()
		"repos":
			return ActPoser.new()
	return ActFlaner.new()


## Gets out of whatever he is in (the scene starts again).
func drop() -> void:
	if act != null:
		act.stop(body)
		act = null
