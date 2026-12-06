class_name ClientTrait
extends RefCounted

## Each client comes with one trait of character (Npc.caractere): a bit daft, but it weighs on the
## takings. Kept here, apart from Npc: the data, the numbers, and what each one does on its own
## (Npc calls in at the right moments: arriving, served, glass finished, every couple of seconds).
## The boss reads it when he looks at the client ("Gégé · Le Con · content…").

const ALL := {
	"con": {"name": "Le Con", "desc": "Sa canette finie, il la jette sur quelqu'un."},
	"ambianceur": {"name": "L'Ambianceur", "desc": "Ceux à qui il parle restent plus longtemps."},
	"pique": {"name": "Le Pique-assiette", "desc": "Boit dans les verres posés des autres. Ça finit mal."},
	"radin": {"name": "Le Radin", "desc": "Prend le moins cher, jamais de pourboire, chipote sur le prix."},
	"genereux": {"name": "Le Généreux", "desc": "Paie sa tournée à toute sa table (il lui faut une table)."},
	"pilier": {"name": "Le Pilier de comptoir", "desc": "Reste toute la soirée, ne se plaint jamais."},
	"raleur": {"name": "Le Râleur", "desc": "Râle sur tout et plombe l'ambiance. Un coup de poing le calme."},
	"maladroit": {"name": "Le Maladroit", "desc": "Renverse son verre et en recommande un."},
	"dragueur": {"name": "Le Dragueur", "desc": "Va coller les autres clients. Souvent ça les agace."},
	"chanteur": {"name": "Le Chanteur", "desc": "Se met dans un coin de la salle et chante."},
	"petit": {"name": "Le Petit Joueur", "desc": "Ivre à la deuxième canette."},
	"eponge": {"name": "L'Éponge", "desc": "Boit vite, boit beaucoup, tient bien."},
	"nostalgique": {"name": "Le Nostalgique", "desc": "Préfère le bar miteux d'avant."},
	"fetard": {"name": "Le Fêtard", "desc": "Arrive avec des potes."},
	"grincheux": {"name": "Le Grincheux du matin", "desc": "Grognon avant 20 h, adorable après une bière."},
	"critique": {"name": "Le Critique", "desc": "Laisse un avis en ligne en partant : bon ou mauvais, ça compte triple."},
	"gratteur": {"name": "Le Gratteur", "desc": "Achète un ticket à gratter à chaque bière."},
	"rapporteur": {"name": "Le Rapporteur", "desc": "Te signale les fouteurs de merde."},
	"fantome": {"name": "Le Fantôme", "desc": "« Je te paie après. » Il faut lui réclamer l'ardoise."},
}

const RALE := ["Elle est tiède ta musique.", "C'est cher pour ce que c'est.", "Y'a un courant d'air, non ?", "De mon temps les bars c'était autre chose.", "Il met un temps fou le patron.", "Et la déco, c'est fait exprès ?"]
const DRAGUE := ["Tu viens souvent ici ?", "T'as de beaux yeux, tu sais.", "On s'est pas déjà vus quelque part ?", "Je t'offrirais bien un verre… si j'avais des sous."]
const AVIS_BONS := ["Patron au top, bière fraîche, j'y retourne.", "Ambiance de ouf, je recommande.", "Un vrai bar de quartier comme on les aime."]
const AVIS_MAUVAIS := ["Service lent, déco douteuse.", "J'ai attendu ma bière une éternité.", "Bof bof. Le patron a une drôle de tête."]


## A trait for a new client, at random.
static func pick() -> String:
	var keys := ALL.keys()
	return keys[randi() % keys.size()]


static func name_of(t: String) -> String:
	return ALL[t].name if ALL.has(t) else ""


## Drink makes him this much drunker than an ordinary client.
static func drunk_mult(t: String) -> float:
	return {"petit": 2.6, "eponge": 0.45, "pilier": 0.7}.get(t, 1.0)


## Changes on arrival: how long he stays, how fast he drinks.
static func on_setup(n: Npc) -> void:
	n.avatar.drink_mult = drunk_mult(n.caractere)
	match n.caractere:
		"pilier":
			n.max_visits += 4
		"eponge":
			n.max_visits += 2
		"grincheux":
			if Game.minutes < 20.0 * 60.0:
				n.sat -= 10.0


## What a round lasts for him (Npc._start_drinking's timer).
static func drink_time(t: String, base: float) -> float:
	return base * {"eponge": 0.55, "pilier": 1.3}.get(t, 1.0)


static func say(n: Npc, text: String, col := Color(1, 1, 1), dur := 2.5) -> void:
	n.say(text, col, dur)
	n.avatar.say(text, col, dur)


## Every two seconds or so, what he does on his own.
static func tick(n: Npc) -> void:
	if n.ko or n.thrown or n.state in ["leave", "trouble"]:
		return
	var w := n.world
	match n.caractere:
		"ambianceur":
			if n.state in ["boire", "commande", "wander", "choose"]:
				for o: Npc in near_clients(n, 3.2):
					if o.state == "boire":
						o.timer += 1.6
					o.sat += 0.6
					if not o.has_meta("ambiance"):
						o.set_meta("ambiance", true)
						o.max_visits += 1
				if randf() < 0.12:
					n.avatar.gesture("emote-yes", 0.8)
		"raleur":
			if not n.calmed and randf() < 0.14:
				say(n, RALE[randi() % RALE.size()], Color(1, 0.75, 0.55))
				for o: Npc in near_clients(n, 3.5):
					o.sat -= 1.5
		"rapporteur":
			if n.has_meta("rapporte"):
				return
			for o in w.npc_root.get_children():
				if o is Npc and o.is_trouble and not o.revealed and not o.ko and o.global_position.distance_to(n.global_position) < 12.0:
					n.set_meta("rapporte", true)
					o.revealed = true
					o.set_meta("signale", true)
					say(n, "Patron ! Lui là-bas, il cherche les embrouilles.", Color(1, 0.9, 0.5), 3.0)
					Game.toast.emit("%s (rapporteur) te signale %s : tu peux le sortir" % [n.display_name, o.display_name], Color(1, 0.85, 0.4))
					return
		"pique":
			if n.state in ["choose", "wander"] and randf() < 0.5:
				var g := parked_glass_for(n)
				if g:
					n.start_pique(g)
		"dragueur":
			if n.state == "wander" or (n.state == "boire" and randf() < 0.25):
				if randf() < 0.3:
					var cands := near_clients(n, 9.0).filter(func(o: Npc) -> bool: return o.state == "boire")
					if not cands.is_empty():
						n.start_drague(cands[randi() % cands.size()])
		"chanteur":
			if n.state == "boire" and n.visits >= 1 and not n.has_meta("a_chante") and randf() < 0.35:
				n.set_meta("a_chante", true)
				n.start_chant(corner_for(n))
		"maladroit":
			if n.state == "boire" and n.arrived() and randf() < 0.05:
				n.spill()


## The clients within r metres of him (not himself, not troublemakers, standing).
static func near_clients(n: Npc, r: float) -> Array:
	var out := []
	for o in n.world.npc_root.get_children():
		if o is Npc and o != n and o.role == "client" and not o.is_trouble and not o.ko and not o.thrown \
				and o.global_position.distance_to(n.global_position) < r:
			out.append(o)
	return out


## A glass put down on a table by a client gone off somewhere (Npc.parked), or null.
static func parked_glass_for(n: Npc) -> Npc:
	var best: Npc = null
	var best_d := 14.0
	for o in n.world.npc_root.get_children():
		if o is Npc and o != n and o.parked != null and is_instance_valid(o.parked.rb) and o.parked.fill > 0.15 \
				and not o.parked.rb.has_meta("pique"):
			var d: float = o.parked.rb.global_position.distance_to(n.global_position)
			if d < best_d and o.global_position.distance_to(o.parked.rb.global_position) > 3.0:
				best_d = d
				best = o
	return best


## A corner of the room to sing in: the walkable spot farthest from everyone, near a wall.
static func corner_for(n: Npc) -> Vector3:
	var w := n.world
	var best := n.global_position
	var best_s := -INF
	for _k in 24:
		var p := w.client_point(Vector3(randf_range(-World.HALF_X, World.HALF_X), 0, randf_range(-World.HALF_Z, World.HALF_Z)))
		if not w.is_inside(p) or w.in_clutter(p) or p.distance_to(n.global_position) > 20.0:
			continue
		var crowd := 0.0
		for o in w.npc_root.get_children():
			if o is Npc and o != n:
				crowd += 1.0 / maxf(1.0, o.global_position.distance_to(p))
		var bar := Bar.of(w)
		var from_bar: float = p.distance_to(bar.global_position) if bar else 0.0
		var s := from_bar * 0.3 - crowd * 4.0 + randf()
		if s > best_s:
			best_s = s
			best = p
	return best


## He threw his empty can at someone (Le Con): it flies, it hits, it hurts the bar's name.
static func throw_can(n: Npc, victim: Npc) -> void:
	var w := n.world
	var c := Props.blend("bar/canette")
	w.add_child(c)
	var a := n.global_position + Vector3(0, 1.5, 0)
	c.global_position = a
	n.avatar.gesture("holding-right-shoot", 0.6)
	say(n, ["Attrape !", "Hop, panier !", "Et un trois points !"][randi() % 3], Color(1, 0.9, 0.5), 1.5)
	var tw := w.create_tween()
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(victim) or not is_instance_valid(c):
			return
		var e := victim.global_position + Vector3(0, 1.55, 0)
		c.global_position = a.lerp(e, t) + Vector3(0, sin(t * PI) * 1.2, 0)
		c.rotation = Vector3(t * 16.0, t * 7.0, 0), 0.0, 1.0, 0.6)
	tw.tween_callback(func() -> void:
		var hit_at := victim.global_position + Vector3(0, 1.55, 0) if is_instance_valid(victim) else a
		if is_instance_valid(c):
			hit_at = c.global_position
			c.queue_free()
		if not is_instance_valid(victim):
			return
		# It bounces off his head and falls: the can, empty, on the floor.
		var back := (victim.global_position - a)
		back.y = 0.0
		EmptyCan.spawn(w, "", hit_at, -back.normalized() * 1.5 + Vector3(0, 2.0, 0))
		Sfx.play_at("thud", victim.global_position, 1.8, -6.0)
		if victim.ko:
			return
		victim.avatar.flop.hit(victim.global_position + Vector3(0, 1.6, 0), (victim.global_position - a).normalized() * 30.0)
		victim.sat -= 12.0
		Game.add_reputation(-0.3)
		Game.toast.emit("%s (le con) a jeté sa canette sur %s" % [n.display_name, victim.display_name], Color(1, 0.75, 0.55))
		if randf() < 0.3 and is_instance_valid(n) and not n.ko:
			# It doesn't go down well.
			victim.fight(n, "Tu me cherches, toi ?!")
		else:
			say(victim, ["Aïe ! Mais ça va pas ?!", "Hé ! Abruti !", "Non mais je rêve…"][randi() % 3], Color(1, 0.75, 0.55), 2.0))


## His review on the way out (Le Critique): stars from how his evening went.
static func review(n: Npc) -> void:
	var stars := clampi(int(round((n.sat - 20.0) / 16.0)), 1, 5)
	var text: String = (AVIS_BONS if stars >= 4 else AVIS_MAUVAIS)[randi() % 3] if stars != 3 else "Correct, sans plus."
	Game.notify("Avis · %s" % n.display_name, "%s « %s »" % ["★".repeat(stars) + "☆".repeat(5 - stars), text])
	Game.add_reputation((stars - 3) * 1.5)
