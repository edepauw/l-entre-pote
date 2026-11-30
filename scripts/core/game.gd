extends Node

## Run state of the current save: money, time of day, reputation, orders, staff.
## The world fills `layout` (structure + placed objects) before saving.

signal money_changed(amount: int, delta: int)
signal reputation_changed(points: float, level: int)
signal opened_changed(open: bool)
signal day_started(day: int)
signal toast(text: String, color: Color)

const SAVE_PATH := "user://entrepotes.json"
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
var staff: Array = []         # hired staff ids
var staff_pending: Array = [] # hired today, arrive tomorrow
var zones_cleared: Array = []
var layout := {}
var tutorial_step := 0

## Night ledger, reset every day.
var tonight := {}
var last_night := {}


func reset() -> void:
	money = 600
	day = 1
	minutes = DAY_START
	is_open = false
	reputation = 0.0
	level = 0
	orders = []
	deliveries = ["poing"]
	stock = []
	staff = []
	staff_pending = []
	zones_cleared = []
	layout = {}
	tutorial_step = 0
	time_scale = 1.0
	paused = false
	_new_ledger()
	last_night = {}


func _new_ledger() -> void:
	tonight = {"income": 0, "clients": 0, "happy": 0, "angry": 0, "fights": 0, "kicked": 0, "repairs": 0, "cleaned": 0, "rep": 0.0, "spent": 0}


func add_money(amount: int, reason := "") -> void:
	money += amount
	if amount > 0:
		tonight.income += amount
	money_changed.emit(money, amount)


func spend(amount: int) -> bool:
	if money < amount:
		toast.emit("Pas assez d'argent (%s)" % fmt(amount), UiTheme.BAD)
		return false
	money -= amount
	tonight.spent += amount
	money_changed.emit(money, -amount)
	return true


func add_reputation(points: float) -> void:
	reputation = maxf(0.0, reputation + points)
	tonight.rep += points
	var lv := Catalog.level_for(reputation)
	if lv != level:
		var up := lv > level
		level = lv
		if up:
			toast.emit("Nouveau rang : %s !" % Catalog.LEVELS[lv][1], UiTheme.GOLD)
	reputation_changed.emit(reputation, level)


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
	tonight.salaries = pay
	tonight.day = day
	last_night = tonight.duplicate()
	day += 1
	minutes = DAY_START
	is_open = false
	deliveries.append_array(orders)
	orders = []
	staff.append_array(staff_pending)
	staff_pending = []
	_new_ledger()
	money_changed.emit(money, -pay)
	day_started.emit(day)
	return last_night


static func fmt(amount: int) -> String:
	var s := str(absi(amount))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if amount < 0 else "") + s + out + " €"


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> void:
	var data := {
		"version": 1, "money": money, "day": day, "reputation": reputation, "orders": orders, "deliveries": deliveries,
		"stock": stock, "staff": staff, "staff_pending": staff_pending, "zones": zones_cleared, "layout": layout,
		"tutorial": tutorial_step, "last_night": last_night,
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
	orders = data.get("orders", [])
	deliveries = data.get("deliveries", [])
	stock = data.get("stock", [])
	staff = data.get("staff", [])
	staff_pending = data.get("staff_pending", [])
	zones_cleared = data.get("zones", [])
	layout = data.get("layout", {})
	tutorial_step = int(data.get("tutorial", 99))
	last_night = data.get("last_night", {})
	return true


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
