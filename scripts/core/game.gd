extends Node

## Run state of the current save: money, time of day, reputation, orders, staff.
## The world fills `layout` (structure + placed objects) before saving.

signal money_changed(amount: int, delta: int)
signal reputation_changed(points: float, level: int)
signal opened_changed(open: bool)
signal day_started(day: int)
signal toast(text: String, color: Color)
signal message(msg: Dictionary)
## A parcel dropped at the door right now (express delivery of the first day).
signal parcel_arrived(id: String)

## The tests (--test=…) keep their own save: they wipe it, and must never touch the player's.
static var SAVE_PATH := "user://entrepotes_tests.json" if " ".join(OS.get_cmdline_user_args()).contains("--test=") else "user://entrepotes.json"
const DAY_START := 16.0 * 60.0
const LAST_CALL := 26.0 * 60.0   # 2 h du matin
const MINUTES_PER_SECOND := 1.25  # 10 h of night = 8 min of play

var money := 600
var day := 1
var minutes := DAY_START
var is_open := false
var reputation := 0.0
var level := 0
var time_scale := 1.0
var paused := false

var orders: Array = []        # item ids delivered next morning
var deliveries: Array = []    # parcels waiting at the door (item ids)
var stock: Array = []         # unpacked but not placed (item ids)
## The three taps of the counter: which keg is plugged under each ({drink: id, left: demis};
## drink "" and left -1 = no keg). Any keg goes on any tap.
var taps: Array = []
var glasses_clean := 0
var glasses_total := 0
## Phone data: SMS ({from, text, day, t, read}), bank statement ({label, amount, day, t}),
## client reviews ({name, stars, text, day}).
var messages: Array = []
var ledger: Array = []
var reviews: Array = []
var staff: Array = []         # hired staff ids
var staff_pending: Array = [] # hired today, arrive tomorrow
var zones_cleared: Array = []
var works: Array = []           # zone ids the Travaux clear tonight
## Covering of each 50 cm of room wall ("d:line:pos" -> wallpaper id); missing = tired render.
var wall_finish := {}
## Last night's grades by review category (1..5 stars).
var grades := {}
## Second-hand listings of the day on Matériel, and the trend of the week.
var market: Array = []
## Height of the false ceiling (index in Catalog.CEILINGS), and the one ordered for tonight.
var ceiling := 0
var ceiling_work := -1
var trend := {}
## Tonton Roger already explained the clients' needs (toilets, snacks).
var needs_intro := false
var _lid := 0
var layout := {}
var tutorial_step := 0
## Cans in the cooler behind the counter, per drink id (bought in packs at the supermarket).
var cans := {}
const COOLER_CAP := 24
## The boss has his phone from the start (older code could gate it behind the supermarket).
var phone_unlocked := true
const PHONE_PRICE := 150
## Has the bar been opened at least once (ends the first day's express deliveries).
var ever_opened := false
## Apps bought at the AppStore (ids of Apps.STORE).
var apps: Array = []
## Express deliveries on their way: {id, at} (game minutes).
var express: Array = []
## Affluence of tonight and the next two nights (multiplier of the clients' arrivals).
var forecast: Array = []
## Total the Livret Pote has paid.
var livret_total := 0
## Alerts already sent (Alerte Rupture), until the thing is back up.
var _alerts := {}

## Night ledger, reset every day.
var tonight := {}
## The nights gone by, newest last (see _night_summary): what the Compta app draws.
var history: Array = []
const HISTORY_KEEP := 30
## Fixed costs, taken every night (see charges()).
const RENT := 30                # the base rent; each zone cleared adds RENT_ZONE
const RENT_ZONE := 15
const POWER_PER_MACHINE := 2    # electricity, a machine plugged in for the night
const WATER := 4                # water: the base, plus a little per glass washed
const INSURANCE := 10           # the premium, and what each incident of the night adds
const INSURANCE_PER_INCIDENT := 4
var last_night := {}


static func _no_keg() -> Dictionary:
	return {"drink": "", "left": -1.0}


func reset() -> void:
	# The old zinc is already there (Roger's): just enough for a few packs at the supermarket.
	money = 60
	cans = {}
	phone_unlocked = true
	apps = []
	express = []
	livret_total = 0
	_alerts = {}
	forecast = [1.0, _roll_affluence(), _roll_affluence()]
	day = 1
	minutes = DAY_START
	is_open = false
	reputation = 0.0
	level = 0
	orders = []
	deliveries = []
	stock = []
	taps = [_no_keg(), _no_keg(), _no_keg()]
	glasses_clean = 6
	glasses_total = 6
	messages = []
	ledger = []
	reviews = []
	for w in Catalog.WELCOME:
		messages.push_front({"from": w[0], "text": w[1], "day": 1, "t": "15:58", "read": false})
	staff = []
	staff_pending = []
	zones_cleared = []
	works = []
	wall_finish = {}
	grades = {}
	market = []
	trend = {}
	needs_intro = false
	ceiling = 0
	ceiling_work = -1
	new_market()
	layout = {}
	tutorial_step = 0
	ever_opened = false
	time_scale = 1.0
	paused = false
	_new_ledger()
	last_night = {}
	history = []


func _new_ledger() -> void:
	tonight = {"income": 0, "clients": 0, "happy": 0, "angry": 0, "fights": 0, "kicked": 0, "repairs": 0, "cleaned": 0, "rep": 0.0, "spent": 0,
		"complaints": {}, "perfect": 0, "served": 0, "metrics": {},
		# Per drink id: glasses sold, their takings, demis drawn from the kegs, demis lost,
		# and how often it was asked for and not on tap.
		"ventes": {}, "ca": {}, "tires": {}, "pertes": {}, "demande": {},
		# The room's drunkenness, one sample an hour: {h, moy, ivres, clients}.
		"ivresse": [],
		# What went wrong, as it happened: {t, kind, who}.
		"incidents": [],
		"refus": 0, "servi_ivre": 0,
		# Cans bought at the supermarket tonight (euros): the drinks' cost, like the kegs'.
		"courses": 0}


## Packs paid at the supermarket: money out, and the drinks' cost in the Compta.
func groceries(amount: int, label: String) -> bool:
	if not spend(amount, label):
		return false
	tonight.courses = int(tonight.get("courses", 0)) + amount
	return true


## Cans in the cooler, all drinks.
func cans_total() -> int:
	var n := 0
	for d in cans:
		n += int(cans[d])
	return n


## A glass of drink d sold at `price` (paid into the counter's till).
func sale(d: String, price: int) -> void:
	tonight.ventes[d] = int(tonight.ventes.get(d, 0)) + 1
	tonight.ca[d] = int(tonight.ca.get(d, 0)) + price


## Demis of drink d drawn from a keg (sold or not).
func drawn(d: String, demis: float) -> void:
	tonight.tires[d] = float(tonight.tires.get(d, 0.0)) + demis


## Demis of drink d that nobody paid for: over the brim at the tap, spilt by a client.
func lost(d: String, demis: float) -> void:
	if d == "" or demis <= 0.0:
		return
	tonight.pertes[d] = float(tonight.pertes.get(d, 0.0)) + demis


## Something went wrong tonight (a fall, a knock-out, a client thrown out...).
func incident(kind: String, who := "") -> void:
	tonight.incidents.append({"t": clock_text(), "kind": kind, "who": who})
	if tonight.incidents.size() > 80:
		tonight.incidents.pop_front()


## What a demi of drink d costs (its keg's price over 30 demis).
static func demi_cost(d: String) -> float:
	var it: Dictionary = Catalog.ITEMS.get("fut_" + d, {})
	return float(it.get("price", 0)) / 30.0


## Tonight's figures for the drinks: takings, cost of what was drawn, losses (in euros).
func drink_totals(night: Dictionary = {}) -> Dictionary:
	var n: Dictionary = night if not night.is_empty() else tonight
	var ca := 0
	var cost := 0.0
	var loss := 0.0
	for d in n.get("ca", {}):
		ca += int(n.ca[d])
	for d in n.get("tires", {}):
		cost += float(n.tires[d]) * demi_cost(d)
	for d in n.get("pertes", {}):
		loss += float(n.pertes[d]) * demi_cost(d)
	cost += float(n.get("courses", 0))
	return {"ca": ca, "cost": int(round(cost)), "loss": int(round(loss)), "marge": ca - int(round(cost))}


## The fixed costs of a night: rent (bigger with each zone cleared), electricity for the
## machines plugged in, water, insurance (dearer with each incident).
func charges(machines: int) -> Dictionary:
	var washed := int(tonight.get("served", 0))
	var incidents: int = int(tonight.get("fights", 0)) + int(tonight.get("kicked", 0)) + (tonight.get("incidents", []) as Array).size()
	return {
		"Loyer": RENT + RENT_ZONE * zones_cleared.size(),
		"Électricité": POWER_PER_MACHINE * machines,
		"Eau": WATER + washed / 10,
		"Assurance": INSURANCE + INSURANCE_PER_INCIDENT * incidents,
	}


func complain(reason: String) -> void:
	tonight.complaints[reason] = int(tonight.complaints.get(reason, 0)) + 1


func add_money(amount: int, reason := "") -> void:
	money += amount
	if amount > 0:
		tonight.income += amount
	_book(reason if reason != "" else "Recette", amount)
	money_changed.emit(money, amount)


func spend(amount: int, label := "Dépense") -> bool:
	if money < amount:
		toast.emit("Pas assez d'argent (%s)" % fmt(amount), UiTheme.BAD)
		return false
	money -= amount
	tonight.spent += amount
	_book(label, -amount)
	money_changed.emit(money, -amount)
	return true


func _book(label: String, amount: int) -> void:
	if amount == 0:
		return
	# Till collections of the same evening pile up on one line, like a real statement.
	if ledger.size() > 0 and ledger[0].label == label and ledger[0].day == day and amount > 0 and ledger[0].amount > 0:
		ledger[0].amount += amount
		ledger[0].t = clock_text()
		return
	ledger.push_front({"label": label, "amount": amount, "day": day, "t": clock_text()})
	if ledger.size() > 60:
		ledger.resize(60)


## A text message on the boss's phone.
func notify(from: String, text: String) -> void:
	var m := {"from": from, "text": text, "day": day, "t": clock_text(), "read": false}
	messages.push_front(m)
	if messages.size() > 80:
		messages.resize(80)
	message.emit(m)


func unread() -> int:
	return messages.filter(func(m: Dictionary) -> bool: return not m.read).size()


func add_reputation(points: float) -> void:
	reputation = maxf(0.0, reputation + points)
	tonight.rep += points
	var lv := Catalog.level_for(reputation)
	if lv != level:
		var up := lv > level
		level = lv
		if up:
			toast.emit("Nouveau rang : %s !" % Catalog.LEVELS[lv][1], UiTheme.GOLD)
			notify("Mairie du quartier", "Félicitations ! Votre établissement est désormais classé « %s ». Le maire passera boire un coup." % Catalog.LEVELS[lv][1])
	reputation_changed.emit(reputation, level)


## Clients get hungry and need the toilets from day 4: Tonton Roger warns the boss the
## morning before, so what he orders that day is delivered in time.
func _needs_intro() -> void:
	if needs_intro or day < int(Catalog.NEEDS.vessie.day) - 1:
		return
	needs_intro = true
	notify("Tonton Roger", "Ton bar marche, fiston : dès demain soir, les habitués vont rester plus longtemps. Qui dit bière dit petit coin, et qui dit soirée dit petit creux. Sans toilettes ni de quoi grignoter, ils vont filer ! Commande-les aujourd'hui dans l'appli Matériel, c'est livré demain matin.")


func level_progress() -> float:
	if level >= Catalog.LEVELS.size() - 1:
		return 1.0
	var a: float = Catalog.LEVELS[level][0]
	var b: float = Catalog.LEVELS[level + 1][0]
	return clampf((reputation - a) / (b - a), 0.0, 1.0)


func set_open(v: bool) -> void:
	if is_open == v:
		return
	is_open = v
	if v:
		ever_opened = true
	opened_changed.emit(v)


func clock_text() -> String:
	var m := int(minutes) % (24 * 60)
	return "%02d:%02d" % [m / 60, m % 60]


## 0 at 16 h, 1 at 2 h.
func night_progress() -> float:
	return clampf((minutes - DAY_START) / (LAST_CALL - DAY_START), 0.0, 1.0)


func salaries() -> int:
	var s := 0
	for id in staff:
		s += Catalog.STAFF[id].salary
	return s


## Closes the books for the night and starts the next day.
func end_night() -> Dictionary:
	var pay := salaries()
	money -= pay
	if pay > 0:
		_book("Salaires de la nuit", -pay)
	var ch := charges(int(tonight.get("metrics", {}).get("machines", 0)))
	var fixed := 0
	for k in ch:
		money -= int(ch[k])
		fixed += int(ch[k])
		_book(k, -int(ch[k]))
	tonight.charges = ch
	_livret()
	_night_reviews()
	tonight.salaries = pay
	tonight.day = day
	history.append(_night_summary(pay, fixed))
	if history.size() > HISTORY_KEEP:
		history.pop_front()
	last_night = tonight.duplicate()
	day += 1
	minutes = DAY_START
	is_open = false
	deliveries.append_array(orders)
	orders = []
	# Couriers still on the road at closing time drop their parcels by morning.
	for e in express:
		deliveries.append(e.id)
	express = []
	forecast.pop_front()
	forecast.append(_roll_affluence())
	staff.append_array(staff_pending)
	staff_pending = []
	for zid in works:
		if not zones_cleared.has(zid):
			zones_cleared.append(zid)
		for z in Catalog.ZONES:
			if z.id == zid:
				notify("Travaux", "Chantier terminé ! « %s » est déblayé et la cloison a sauté. Ton bar vient de s'agrandir, patron." % z.name)
	works = []
	if ceiling_work > ceiling:
		ceiling = ceiling_work
		notify("Travaux", "Faux plafond rehaussé à %s m ! Ça respire dans ton bar, patron." % str(Catalog.CEILINGS[ceiling].h).replace(".", ","))
	ceiling_work = -1
	_new_ledger()
	money_changed.emit(money, -pay - fixed)
	day_started.emit(day)
	new_market()
	notify("Banque", "Bonjour, solde de votre compte pro au réveil : %s. Bonne journée !" % fmt(money))
	_needs_intro()
	var mum: Array = Catalog.MUM_TEXTS
	if randf() < 0.6:
		notify("Maman", mum[randi() % mum.size()])
	return last_night


## The evening is graded on décor, cleanliness, fun and service, against what people
## expect from a bar of your rank: a new bar gets the benefit of the doubt, a famous
## one is judged harshly. A few clients write a review, mostly about the weakest point.
func _night_reviews() -> void:
	var m: Dictionary = tonight.get("metrics", {})
	var lv := float(level)
	var cp: Dictionary = tonight.get("complaints", {})
	var g := {}
	var deco_exp := -1.2 + lv * 0.65
	g.deco = 3.0 + (float(m.get("beauty", -1.0)) - deco_exp) * 1.1
	var mess_ok := maxf(3.0, 10.0 - lv)
	g.proprete = 3.0 + (mess_ok - float(m.get("mess", 0))) / 3.0 - float(cp.get("sale", 0)) * 0.3
	var fun_exp := 1.0 + lv * 0.8
	g.amusement = 3.0 + (float(m.get("fun", 1)) - fun_exp) / 1.2
	var waits := float(cp.get("service", 0)) + float(cp.get("attente", 0)) + float(cp.get("sec", 0)) * 1.5
	var wait_ok := maxf(1.0, 4.0 - lv * 0.4)
	g.service = 3.0 + (wait_ok - waits) / 1.5 + minf(float(tonight.get("perfect", 0)) * 0.15, 1.0)
	var unmet := float(cp.get("toilettes", 0)) * 1.5 + float(cp.get("faim", 0)) + float(cp.get("wc_sale", 0)) * 0.7
	g.confort = 3.0 + (maxf(1.0, 3.0 - lv * 0.3) - unmet) / 1.5
	for k in g:
		g[k] = clampf(g[k], 1.0, 5.0)
	grades = g
	var clients := int(tonight.clients)
	if clients == 0:
		return
	var worst := "deco"
	for k in g:
		if g[k] < g[worst]:
			worst = k
	var names: Array = Catalog.CLIENT_NAMES
	for i in mini(3, 1 + clients / 5):
		var cat: String = worst if (i == 0 or randf() < 0.45) else g.keys()[randi() % g.size()]
		var stars := clampi(int(round(g[cat] + randf_range(-0.4, 0.4))), 1, 5)
		var tier := "bad" if stars <= 2 else ("mid" if stars == 3 else "good")
		var texts: Array = Catalog.REVIEW_TEXTS[cat][tier]
		reviews.push_front({"name": names[randi() % names.size()], "stars": stars, "text": texts[randi() % texts.size()], "day": day, "cat": cat})
	if reviews.size() > 30:
		reviews.resize(30)


## Average stars of the reviews (3.0 when nobody wrote anything yet).
func rating() -> float:
	if reviews.is_empty():
		return 3.0
	var t := 0.0
	for r in reviews:
		t += float(r.stars)
	return t / reviews.size()


static func fmt(amount: int) -> String:
	var s := str(absi(amount))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if amount < 0 else "") + s + out + " €"


## One line of history for the night that ends.
func _night_summary(pay: int, fixed: int) -> Dictionary:
	var dt := drink_totals()
	var drunk := 0.0
	for s in tonight.ivresse:
		drunk = maxf(drunk, float(s.moy))
	var g := 0.0
	for k in grades:
		g += float(grades[k])
	return {
		"day": day, "income": int(tonight.income), "spent": int(tonight.spent), "salaries": pay, "charges": fixed,
		"result": int(tonight.income) - int(tonight.spent) - pay - fixed,
		"ca": dt.ca, "cost": dt.cost, "loss": dt.loss, "clients": int(tonight.clients), "served": int(tonight.served),
		"drunk": drunk, "incidents": tonight.incidents.size() + int(tonight.fights), "rep": float(tonight.rep),
		"note": g / maxf(1.0, grades.size()),
	}


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> void:
	var data := {
		"version": 1, "money": money, "day": day, "reputation": reputation, "orders": orders, "deliveries": deliveries,
		"stock": stock, "staff": staff, "staff_pending": staff_pending, "zones": zones_cleared, "works": works, "walls": wall_finish, "grades": grades, "market": market, "trend": trend, "ceiling": ceiling, "ceiling_work": ceiling_work, "layout": layout,
		"tutorial": tutorial_step, "ever_opened": ever_opened, "needs_intro": needs_intro, "small_room": true, "last_night": last_night, "taps": taps, "glasses": glasses_total, "history": history, "cans": cans, "phone": phone_unlocked, "apps": apps, "express": express, "forecast": forecast, "livret": livret_total,
		"messages": messages.slice(0, 40), "ledger": ledger.slice(0, 40), "reviews": reviews.slice(0, 20),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func load_game() -> bool:
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return false
	reset()
	money = int(data.get("money", money))
	day = int(data.get("day", 1))
	reputation = float(data.get("reputation", 0.0))
	level = Catalog.level_for(reputation)
	orders = data.get("orders", []).map(func(id: String) -> String: return Catalog.fix_id(id))
	deliveries = data.get("deliveries", []).map(func(id: String) -> String: return Catalog.fix_id(id))
	stock = data.get("stock", []).map(func(id: String) -> String: return Catalog.fix_id(id))
	staff = data.get("staff", [])
	staff_pending = data.get("staff_pending", [])
	zones_cleared = data.get("zones", [])
	# Saves from before the small starting room had the whole south of the hangar: they
	# keep it (their bar may stand anywhere in there).
	if not data.has("small_room"):
		for zid in ["z_arriere", "z_ouest", "z_atelier"]:
			if not zones_cleared.has(zid):
				zones_cleared.append(zid)
	works = data.get("works", [])
	wall_finish = data.get("walls", {})
	grades = data.get("grades", {})
	market = data.get("market", [])
	ceiling = int(data.get("ceiling", 0))
	ceiling_work = int(data.get("ceiling_work", -1))
	trend = data.get("trend", {})
	layout = data.get("layout", {})
	tutorial_step = int(data.get("tutorial", 99))
	ever_opened = bool(data.get("ever_opened", true))
	last_night = data.get("last_night", {})
	history = data.get("history", [])
	cans = data.get("cans", {})
	# The phone is there from the start, whatever the save says.
	phone_unlocked = true
	apps = data.get("apps", [])
	express = data.get("express", [])
	livret_total = int(data.get("livret", 0))
	var fc: Array = data.get("forecast", [])
	if fc.size() >= 3:
		forecast = fc.map(func(x) -> float: return float(x))
	if data.has("taps"):
		taps = data.taps
	elif data.has("kegs"):
		# Older saves: one drink per tap (blonde on the yellow, ambrée on the red, limonade on
		# the blue), now parodies of real beers.
		taps = [_no_keg(), _no_keg(), _no_keg()]
		for old in data.kegs:
			var i: int = {"ambree": 0, "limonade": 1, "blonde": 2}.get(old, -1)
			if i >= 0 and float(data.kegs[old]) >= 0.0:
				taps[i] = {"drink": Catalog.DRINK_RENAMED.get(old, old), "left": float(data.kegs[old])}
	# Glasses lying around are not saved: everything is clean again in the morning.
	glasses_total = int(data.get("glasses", glasses_total))
	glasses_clean = glasses_total
	messages = data.get("messages", [])
	ledger = data.get("ledger", [])
	reviews = data.get("reviews", [])
	# Older saves already past rank 1 hear about the new needs on loading.
	needs_intro = bool(data.get("needs_intro", false))
	_needs_intro()
	return true


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


## An order goes out: delivered tomorrow at 16 h, except on the very first day, before
## the bar ever opened, when the shops bring it at once (the room is empty).
func place_order(id: String) -> bool:
	if day == 1 and not ever_opened:
		deliveries.append(id)
		parcel_arrived.emit(id)
		return true
	if express_ok() and spend(Apps.EXPRESS_FEE, "Coursier Express"):
		express.append({"id": id, "at": minutes + Apps.EXPRESS_DELAY})
		return false
	orders.append(id)
	return false


# ---------------------------------------------------------------- AppStore

func has_app(id: String) -> bool:
	return apps.has(id)


func buy_app(id: String) -> bool:
	var a := Apps.get_app(id)
	if a.is_empty() or a.get("soon", false) or has_app(id):
		return false
	if not spend(int(a.price), "AppStore · %s" % a.name):
		return false
	apps.append(id)
	return true


## A night's affluence: most nights normal, some dead, some packed.
func _roll_affluence() -> float:
	return snappedf(clampf(randfn(1.0, 0.16), 0.7, 1.4), 0.01)


## Tonight's affluence (multiplies how often clients come in).
func affluence() -> float:
	return float(forecast[0]) if forecast.size() > 0 else 1.0


## Can an order go by courier right now (Coursier Express, before 23 h)?
func express_ok() -> bool:
	return has_app("express") and minutes < Apps.EXPRESS_UNTIL


## Minutes before the next express parcel is at the door (-1: none on the road).
func express_eta(id := "") -> float:
	var best := -1.0
	for e in express:
		if id == "" or e.id == id:
			var left := maxf(0.0, float(e.at) - minutes)
			best = left if best < 0.0 else minf(best, left)
	return best


func _livret() -> void:
	if not has_app("livret") or money <= 0:
		return
	var gain := mini(Apps.LIVRET_MAX, int(floor(money * Apps.LIVRET_RATE)))
	if gain <= 0:
		return
	money += gain
	livret_total += gain
	_book("Intérêts Livret Pote", gain)
	notify("Livret Pote", "Ton argent a bossé cette nuit : +%s d'intérêts. Total depuis l'ouverture du livret : %s." % [fmt(gain), fmt(livret_total)])


func _process(_delta: float) -> void:
	if paused:
		return
	for e in express.duplicate():
		if minutes >= float(e.at):
			express.erase(e)
			deliveries.append(e.id)
			parcel_arrived.emit(e.id)
			notify("Coursier Express", "Vroum. %s, posé devant ta porte. Signe pas, j'ai déjà signé pour toi." % Catalog.item(e.id).get("name", e.id))
	if has_app("alerte") and is_open:
		_check_alerts()


## Alerte Rupture: one text per shortage, again only once it was fixed.
func _check_alerts() -> void:
	for i in taps.size():
		var d: String = str(taps[i].get("drink", ""))
		var left := float(taps[i].get("left", -1.0))
		_alert("fut%d" % i, d != "" and left >= 0.0 and left < 6.0,
			"Fût de %s : plus que %d demis au robinet %d. Commande dans Boissons, ou prépare-toi à décevoir." % [Catalog.DRINKS[d].marque if Catalog.DRINKS.has(d) else d, int(left), i + 1])
	_alert("verres", glasses_total > 0 and glasses_clean <= 1, "Plus qu'un verre propre ! Passe à la plonge avant que ça boive au goulot.")
	_alert("canettes", cans_total() <= 3, "Le frigo est presque vide (%d canettes). Le Carrefourre ferme pas tout de suite, cours-y." % cans_total())


func _alert(key: String, on: bool, text: String) -> void:
	if on and not _alerts.get(key, false):
		_alerts[key] = true
		notify("Alerte Rupture", text)
	elif not on:
		_alerts[key] = false


# ---------------------------------------------------------------- Matériel market

## Fresh second-hand listings for the day (they expire at night), and a new trend
## every week.
func new_market() -> void:
	market = []
	var att := []
	var deco := []
	for id in Catalog.ITEMS:
		var it: Dictionary = Catalog.ITEMS[id]
		if it.price <= 0 or it.kind in ["boisson"] or it.level > level + 1:
			continue
		(att if it.kind == "attraction" else deco).append(id)
	att.shuffle()
	deco.shuffle()
	var picks := att.slice(0, mini(4, att.size())) + deco.slice(0, mini(3, deco.size()))
	for id in picks:
		var it: Dictionary = Catalog.ITEMS[id]
		var r := randf()
		var cond := "bon" if r < 0.4 else ("use" if r < 0.75 else ("hs" if r < 0.9 else "neuf"))
		var cd: Dictionary = Catalog.CONDITIONS[cond]
		var price := int(round(float(it.price) * float(cd.mult) * randf_range(0.88, 1.12) / 5.0)) * 5
		_lid += 1
		market.append({"lid": "%d_%d" % [day, _lid], "item": id, "cond": cond, "price": maxi(price, 5),
			"seller": Catalog.SELLERS[randi() % Catalog.SELLERS.size()], "temper": randf(), "views": randi_range(3, 60),
			"haggled": false, "sold": false})
	if trend.is_empty() or day >= int(trend.get("until", 0)):
		var pool := Catalog.ITEMS.keys().filter(func(k: String) -> bool: return Catalog.ITEMS[k].kind == "attraction" and not Catalog.ITEMS[k].get("need_only", false) and Catalog.ITEMS[k].price > 0 and Catalog.ITEMS[k].level <= level + 2)
		if pool.size() > 0:
			var tid: String = pool[randi() % pool.size()]
			trend = {"item": tid, "until": day + 7}
			if day > 1:
				notify("Matériel", "Tendance de la semaine : « %s » est à la mode dans le quartier ! Les clients vont se l'arracher." % Catalog.ITEMS[tid].name)


func trend_item() -> String:
	return str(trend.get("item", "")) if day < int(trend.get("until", 0)) else ""


func listing(lid: String) -> Dictionary:
	for l in market:
		if l.lid == lid:
			return l
	return {}


## Number of a given item on order, whatever its condition.
func ordered(id: String) -> int:
	return orders.filter(func(o: String) -> bool: return Catalog.base_id(o) == id).size() 		+ express.filter(func(e: Dictionary) -> bool: return Catalog.base_id(e.id) == id).size()
