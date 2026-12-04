class_name ClientMind
extends RefCounted

## What a client feels: needs that rise with time (see Catalog.NEEDS), what it costs in
## satisfaction to leave them unanswered, and how much each attraction tempts him.
## Kept apart from Npc (no node, no scene) so it can be tested on its own.

## Need id -> 0..100, only the needs that exist on this day of the game.
var needs := {}
## Satisfaction already lost to needs during this visit (capped, see MAX_PENALTY).
var lost := 0.0
## Need id -> true once the client said he felt it (one thought per crossing).
var _warned := {}

const MAX_PENALTY := 15.0
const PENALTY := 0.12


static func create(day: int) -> ClientMind:
	var m := ClientMind.new()
	for n in Catalog.NEEDS:
		var d: Dictionary = Catalog.NEEDS[n]
		if day >= int(d.day):
			m.needs[n] = randf_range(d.start.x, d.start.y)
	return m


func has(n: String) -> bool:
	return needs.has(n)


func value(n: String) -> float:
	return float(needs.get(n, 0.0))


func change(n: String, amount: float) -> void:
	if needs.has(n):
		needs[n] = clampf(needs[n] + amount, 0.0, 100.0)
		if needs[n] < float(Catalog.NEEDS[n].warn):
			_warned.erase(n)


## 0 below the "warn" threshold, 1 at 100.
func urgency(n: String) -> float:
	if not needs.has(n):
		return 0.0
	var w: float = Catalog.NEEDS[n].warn
	return clampf((needs[n] - w) / (100.0 - w), 0.0, 1.0)


func critical(n: String) -> bool:
	return needs.has(n) and needs[n] >= float(Catalog.NEEDS[n].crit)


## Time passes. `idle` (wandering, nothing free) makes boredom climb three times faster,
## playing calms it. Returns the satisfaction lost this tick.
func tick(dt: float, activity: String) -> float:
	for n in needs:
		var r: float = Catalog.NEEDS[n].rate
		if n == "ennui":
			r *= {"idle": 3.0, "play": -4.0}.get(activity, 1.0)
		needs[n] = clampf(needs[n] + r * dt, 0.0, 100.0)
	var loss := 0.0
	for n in needs:
		loss += PENALTY * urgency(n) * dt
	loss = minf(loss, MAX_PENALTY - lost)
	lost += loss
	return maxf(loss, 0.0)


## The need that just became pressing (once per crossing), or "".
func new_warning() -> String:
	var best := ""
	for n in needs:
		if needs[n] >= float(Catalog.NEEDS[n].warn) and not _warned.has(n):
			if best == "" or urgency(n) > urgency(best):
				best = n
	if best != "":
		_warned[best] = true
	return best


## The need drawn in the bubble above the head (thirst, hunger, bladder), or "".
func shown() -> String:
	var best := ""
	for n in needs:
		if Catalog.NEEDS[n].has("icon") and urgency(n) > 0.0 and (best == "" or urgency(n) > urgency(best)):
			best = n
	return best


## The bubble's gauge is full: the client gives up and goes home.
func full(n: String) -> bool:
	return needs.has(n) and Catalog.NEEDS[n].has("icon") and needs[n] >= 100.0


## The most pressing need, or "" when all is fine.
func worst() -> String:
	var best := ""
	for n in needs:
		if urgency(n) > 0.0 and (best == "" or urgency(n) > urgency(best)):
			best = n
	return best


## How much an attraction tempts the client: its fun, more so when bored, plus a strong
## pull from whatever answers a pressing need.
func score(item: Dictionary) -> float:
	var fun := float(item.get("fun", 1.0))
	var s := fun * (0.5 + value("ennui") / 100.0)
	var serves: Dictionary = item.get("serves", {})
	for n in serves:
		if needs.has(n):
			var u := urgency(n)
			# Getting close to the warn line already pulls a little (a drink is nice before
			# real thirst); well below it, the toilets hold no appeal at all.
			var w: float = Catalog.NEEDS[n].warn
			var pull := u * 4.0 + clampf((needs[n] - w * 0.6) / (w * 0.4), 0.0, 1.0) * 1.2
			s += float(serves[n]) / 100.0 * pull
	return s


## The client used `item` (finished a round): its needs are answered.
func used(item: Dictionary) -> void:
	var serves: Dictionary = item.get("serves", {})
	for n in serves:
		change(n, -float(serves[n]))
	if not item.get("need_only", false) and float(item.get("fun", 0.0)) > 0.0:
		change("ennui", -45.0 * float(item.get("fun", 1.0)))


func drank(drink: String) -> void:
	var d: Dictionary = Catalog.DRINKS.get(drink, {})
	for n in ["soif", "vessie"]:
		if d.has(n):
			change(n, float(d[n]))


## One line for the boss: mood and the needs worth mentioning.
func summary(sat: float) -> String:
	var mood := "ravi" if sat >= 70.0 else ("content" if sat >= 55.0 else ("bof" if sat >= 40.0 else "mécontent"))
	var parts := [mood]
	for n in needs:
		var v: float = needs[n]
		if v >= float(Catalog.NEEDS[n].warn) * 0.75:
			var dots := clampi(int(v / 34.0) + 1, 1, 3)
			parts.append("%s %s" % [Catalog.NEEDS[n].name, "●".repeat(dots) + "○".repeat(3 - dots)])
	return " · ".join(parts)
