class_name Catalog
extends RefCounted

## Everything that can be bought, hired or met. All player-facing text lives here.

## kind: "attraction" earns money, "deco" adds ambiance, "trash" eats mess.
## level: reputation level needed to see it in the shop.
## model: "kit/file" Kenney model, or "proc:<name>" built in code (see Props).
const ITEMS := {
	"comptoir": {
		"name": "Le Zinc-Zinc", "desc": "Le comptoir du bar. Un demi, un café, une limonade : ça tinte dans la caisse.",
		"kind": "attraction", "price": 0, "level": 0, "model": "proc:comptoir", "size": Vector2(3.6, 1.0),
		"earn": 3, "use_time": 7.0, "slots": 3, "cap": 60, "wear": 1.5, "mess": 0.35, "messes": ["verre", "flaque"],
		"anim": "interact-right", "fun": 1.0,
	},
	"grattage": {
		"name": "Le Gratte-Ciel", "desc": "Présentoir à jeux à gratter. On gratte, on perd, on jette le ticket par terre.",
		"kind": "attraction", "price": 0, "level": 0, "model": "proc:grattage", "size": Vector2(1.0, 0.7),
		"earn": 2, "use_time": 4.0, "slots": 1, "cap": 30, "wear": 1.0, "mess": 0.55, "messes": ["tickets"],
		"anim": "interact-left", "fun": 0.6,
	},
	"poing": {
		"name": "Le Coup de Poing Final", "desc": "Machine à coup de poing. Les costauds frappent, la machine encaisse… jusqu'à un certain point.",
		"kind": "attraction", "price": 450, "level": 0, "model": "proc:poing", "size": Vector2(1.1, 1.0),
		"earn": 2, "use_time": 4.0, "slots": 1, "cap": 40, "wear": 7.0, "mess": 0.1, "messes": ["chips"],
		"anim": "attack-melee-right", "fun": 1.2,
	},
	"billard": {
		"name": "La Queue de Bill'Art", "desc": "Un billard au tapis vert pomme. Deux joueurs, beaucoup de mauvaise foi.",
		"kind": "attraction", "price": 900, "level": 1, "model": "proc:billard", "size": Vector2(2.6, 1.6),
		"earn": 5, "use_time": 16.0, "slots": 2, "cap": 80, "wear": 3.0, "mess": 0.3, "messes": ["verre", "chips"],
		"anim": "holding-both", "fun": 1.5,
	},
	"babyfoot": {
		"name": "Le Baby-Fou", "desc": "Baby-foot. Les pissettes sont interdites, mais personne ne respecte la règle.",
		"kind": "attraction", "price": 650, "level": 1, "model": "proc:babyfoot", "size": Vector2(1.7, 1.2),
		"earn": 3, "use_time": 10.0, "slots": 2, "cap": 50, "wear": 4.0, "mess": 0.2, "messes": ["chips", "flaque"],
		"anim": "holding-both", "fun": 1.3,
	},
	"flipper": {
		"name": "Le Flipper Flippé", "desc": "Un flipper qui fait plus de bruit que tout le quartier réuni.",
		"kind": "attraction", "price": 700, "level": 2, "model": "arcade/pinball", "scale": 2.6, "size": Vector2(1.3, 2.0),
		"earn": 3, "use_time": 8.0, "slots": 1, "cap": 50, "wear": 4.5, "mess": 0.15, "messes": ["chips"],
		"anim": "holding-both", "fun": 1.3,
	},
	"borne": {
		"name": "La Borne d'Arcadie", "desc": "Une borne d'arcade rétro. Le high score appartient à un certain « Jean-Mi ».",
		"kind": "attraction", "price": 750, "level": 2, "model": "arcade/arcade-machine", "scale": 2.6, "size": Vector2(1.1, 1.4),
		"earn": 3, "use_time": 9.0, "slots": 1, "cap": 50, "wear": 3.5, "mess": 0.2, "messes": ["chips", "gum"],
		"anim": "holding-both", "fun": 1.3,
	},
	"pince": {
		"name": "Pince-Mi Pince-Moi", "desc": "Machine à pince. Personne n'a jamais rien gagné. Elle rapporte gros.",
		"kind": "attraction", "price": 950, "level": 3, "model": "arcade/claw-machine", "scale": 2.6, "size": Vector2(1.7, 1.8),
		"earn": 4, "use_time": 6.0, "slots": 1, "cap": 70, "wear": 3.0, "mess": 0.1, "messes": ["gum"],
		"anim": "interact-right", "fun": 1.1,
	},
	"fletchettes": {
		"name": "Cible-Moi Si Tu Peux", "desc": "Fléchettes électroniques. Visez le centre, pas le patron.",
		"kind": "attraction", "price": 500, "level": 3, "model": "proc:flechettes", "size": Vector2(1.2, 0.5),
		"earn": 2, "use_time": 7.0, "slots": 2, "cap": 40, "wear": 2.0, "mess": 0.25, "messes": ["verre"],
		"anim": "holding-right-shoot", "fun": 1.1,
	},
	"airhockey": {
		"name": "L'Air de Rien", "desc": "Air hockey. Le palet vole, les doigts aussi.",
		"kind": "attraction", "price": 1300, "level": 4, "model": "arcade/air-hockey", "scale": 2.6, "size": Vector2(2.6, 1.8),
		"earn": 5, "use_time": 10.0, "slots": 2, "cap": 80, "wear": 4.0, "mess": 0.2, "messes": ["flaque"],
		"anim": "holding-right", "fun": 1.4,
	},
	"canap": {
		"name": "Canap' Diem", "desc": "Coin canapé avec télé et console. On cueille le jour… et la manette.",
		"kind": "attraction", "price": 1100, "level": 4, "model": "proc:canap", "size": Vector2(2.6, 2.4),
		"earn": 4, "use_time": 18.0, "slots": 3, "cap": 90, "wear": 1.5, "mess": 0.5, "messes": ["chips", "flaque", "verre"],
		"anim": "sit", "fun": 1.4,
	},
	"basket": {
		"name": "Le Panier Percé", "desc": "Lancer de ballons au panier. Le compteur s'affole, le portefeuille aussi.",
		"kind": "attraction", "price": 1500, "level": 5, "model": "arcade/basketball-game", "scale": 2.6, "size": Vector2(1.7, 2.6),
		"earn": 5, "use_time": 8.0, "slots": 1, "cap": 80, "wear": 4.0, "mess": 0.15, "messes": ["flaque"],
		"anim": "holding-right-shoot", "fun": 1.4,
	},
	"danse": {
		"name": "La Dance Révolution Française", "desc": "Tapis de danse. Les pieds suivent les flèches, la dignité suit la sortie.",
		"kind": "attraction", "price": 1800, "level": 6, "model": "arcade/dance-machine", "scale": 2.6, "size": Vector2(1.9, 2.7),
		"earn": 6, "use_time": 10.0, "slots": 1, "cap": 90, "wear": 4.0, "mess": 0.3, "messes": ["flaque"],
		"anim": "emote-yes", "fun": 1.6,
	},
	"bowling": {
		"name": "Le Bowl d'Air", "desc": "Une vraie piste de bowling. Strike garanti ou presque. Prévoir de la place.",
		"kind": "attraction", "price": 4200, "level": 7, "model": "proc:bowling", "size": Vector2(2.2, 13.0),
		"earn": 9, "use_time": 20.0, "slots": 3, "cap": 160, "wear": 2.5, "mess": 0.35, "messes": ["chips", "verre", "flaque"],
		"anim": "holding-right-shoot", "fun": 2.0,
	},
	# --- Déco : rend les clients heureux autour ---
	"plante": {"name": "La Plante Verte de Rire", "desc": "Une plante en pot. Elle écoute les clients sans juger.", "kind": "deco", "price": 60, "level": 0, "model": "furniture/pottedPlant", "scale": 2.4, "ambiance": 1.0},
	"tabouret": {"name": "Le Tabouret de Soi", "desc": "Tabouret de bar. Confort discutable, style indiscutable.", "kind": "deco", "price": 40, "level": 0, "model": "furniture/stoolBar", "scale": 2.4, "ambiance": 0.5},
	"table": {"name": "La Table de Multiplication", "desc": "Table ronde. On y pose les verres, et parfois les coudes.", "kind": "deco", "price": 120, "level": 0, "model": "furniture/tableRound", "scale": 2.0, "ambiance": 1.0},
	"poubelle": {"name": "La Poubelle la Vie", "desc": "Les clients proches y jettent leurs déchets au lieu du sol (enfin, parfois).", "kind": "trash", "price": 80, "level": 0, "model": "furniture/trashcan", "scale": 2.4, "ambiance": 0.0},
	"lampe": {"name": "La Lampe à Huile de Coude", "desc": "Lampadaire chaleureux. Indispensable une fois la nuit tombée.", "kind": "deco", "price": 90, "level": 0, "model": "furniture/lampRoundFloor", "scale": 2.4, "ambiance": 1.0, "light": Color(1.0, 0.75, 0.45)},
	"neon_rose": {"name": "Le Néon-Bulle Rose", "desc": "Un néon qui fait « bzzz ». Très joli la nuit.", "kind": "deco", "price": 150, "level": 1, "model": "proc:neon", "size": Vector2(1.4, 0.3), "ambiance": 2.0, "light": Color(1.0, 0.3, 0.7)},
	"neon_bleu": {"name": "Le Néon-Bulle Bleu", "desc": "Le même, en plus froid. Ambiance after.", "kind": "deco", "price": 150, "level": 1, "model": "proc:neon", "size": Vector2(1.4, 0.3), "ambiance": 2.0, "light": Color(0.3, 0.6, 1.0)},
	"enceinte": {"name": "L'Enceinte Acoustique de Faire", "desc": "Une enceinte. Le son monte, l'ambiance aussi.", "kind": "deco", "price": 200, "level": 1, "model": "furniture/speaker", "scale": 2.4, "ambiance": 2.0},
	"canape": {"name": "Le Sofa-Mille", "desc": "Canapé d'attente. Les clients s'y affalent entre deux parties.", "kind": "deco", "price": 260, "level": 2, "model": "furniture/loungeSofa", "scale": 2.4, "ambiance": 1.5},
	"tapis": {"name": "Le Tapis Volant de Bureau", "desc": "Un grand tapis. Cache les taches d'avant.", "kind": "deco", "price": 110, "level": 2, "model": "furniture/rugRounded", "scale": 2.4, "ambiance": 1.0, "flat": true},
	"distrib": {"name": "La Machine à Sous-Bocks", "desc": "Distributeur de boissons. Rapporte un peu, sans personne derrière.", "kind": "attraction", "price": 550, "level": 2, "model": "arcade/vending-machine", "scale": 2.6, "size": Vector2(1.3, 1.2), "earn": 2, "use_time": 3.0, "slots": 1, "cap": 40, "wear": 2.0, "mess": 0.3, "messes": ["canette"], "anim": "interact-right", "fun": 0.6},
	"palmier": {"name": "Le Palmier Arès", "desc": "Une grande plante tropicale. Vacances garanties dans un hangar.", "kind": "deco", "price": 180, "level": 3, "model": "proc:palmier", "size": Vector2(1.0, 1.0), "ambiance": 2.0},
	"boule": {"name": "La Boule à Facettes de Bœuf", "desc": "Boule disco. Les danseurs l'adorent, les épileptiques un peu moins.", "kind": "deco", "price": 400, "level": 5, "model": "proc:disco", "size": Vector2(0.8, 0.8), "ambiance": 3.5, "light": Color(1.0, 1.0, 1.0)},
}

## Structure pieces, sold per grid cell / edge in build mode.
const STRUCT := {
	"sol_carrelage": {"name": "Carrelage de bistrot", "price": 8, "kind": "floor", "color": Color(0.88, 0.84, 0.76), "color2": Color(0.62, 0.36, 0.28)},
	"sol_parquet": {"name": "Parquet ciré", "price": 10, "kind": "floor", "color": Color(0.62, 0.42, 0.26), "color2": Color(0.55, 0.36, 0.22)},
	"sol_moquette": {"name": "Moquette de bowling", "price": 9, "kind": "floor", "color": Color(0.22, 0.16, 0.42), "color2": Color(0.95, 0.4, 0.5)},
	"sol_beton": {"name": "Béton ciré", "price": 6, "kind": "floor", "color": Color(0.55, 0.56, 0.58), "color2": Color(0.5, 0.51, 0.53)},
	"mur": {"name": "Mur en briques", "price": 25, "kind": "wall", "color": Color(0.66, 0.34, 0.26)},
	"mur_blanc": {"name": "Cloison blanche", "price": 18, "kind": "wall", "color": Color(0.9, 0.88, 0.84)},
	"muret": {"name": "Muret", "price": 12, "kind": "low_wall", "color": Color(0.36, 0.3, 0.26)},
	"escalier": {"name": "Escalier", "price": 300, "kind": "stairs", "color": Color(0.45, 0.32, 0.22)},
	"plancher": {"name": "Plancher d'étage", "price": 30, "kind": "deck", "color": Color(0.55, 0.4, 0.28), "color2": Color(0.5, 0.36, 0.24)},
}

## Staff, unlocked by reputation level. Salary is paid each night.
const STAFF := {
	"caisse": {"name": "Sophie Nances", "job": "Employée", "desc": "Fait le tour des machines et récupère l'argent.", "salary": 60, "level": 2, "model": "character-female-b"},
	"menage": {"name": "Serge Pillière", "job": "Agent de nettoyage", "desc": "Nettoie tout ce que les clients salissent.", "salary": 55, "level": 3, "model": "character-male-d"},
	"maintenance": {"name": "Gégé Laclé", "job": "Agent de maintenance", "desc": "Entretient et répare les machines.", "salary": 70, "level": 4, "model": "character-worker"},
	"securite": {"name": "Bruno Videur", "job": "Sécurité", "desc": "Sort les fauteurs de troubles et ramasse les KO.", "salary": 90, "level": 5, "model": "character-soldier"},
}

## Reputation levels: points needed and a title.
const LEVELS := [
	[0, "Le rade du coin"],
	[60, "Le troquet qui bouge"],
	[180, "La guinguette du hangar"],
	[380, "Le repaire des potes"],
	[680, "La salle des fêtes foraines"],
	[1100, "Le palais du n'importe quoi"],
	[1700, "La cathédrale du fun"],
	[2500, "Le temple du loisir"],
	[3600, "L'Entre-Potes légendaire"],
]

const CLIENT_NAMES := [
	"Jean Bonneau", "Claire Voyante", "Marc Assin", "Gérard Menvussa", "Sarah Croche", "Alain Térieur",
	"Alex Térieur", "Jean Peuplus", "Paul Ochon", "Annie Versaire", "Laurent Outan", "Justin Ptipeu",
	"Sam Suffit", "Yves Remord", "Larry Golade", "Otto Mobile", "Pierre Kiroul", "Agathe Zeblouse",
	"Jacques Célère", "Mélanie Zette", "Sophie Stiquée", "Ella Fatigue", "Gédéon Ledos", "Jean Registre",
	"Lucie Fer", "Henri Golo", "Rémi Fasol", "Elsa Lamenthe", "Djamel Dacier", "Odile Igence",
]

const TROUBLE_NAMES := ["Ray Volté", "Al Kolo", "Rocky Bal-Boum", "Bob Agarre", "Jean-Mi Lébouteil", "Kévin Tamarre", "Teddy Fficile", "Gaston Lagaffe-Pas"]

const CLIENT_MODELS := [
	"character-male-a", "character-male-b", "character-male-c", "character-male-e", "character-male-f", "character-male-g",
	"character-female-a", "character-female-c", "character-female-d", "character-female-e", "character-female-f",
]
const TROUBLE_MODELS := ["character-raider", "character-zombie", "character-male-g", "character-knight"]

const HAPPY_LINES := [
	"Santé !", "C'est ma tournée… de toi.", "J'adore ce hangar !", "Encore une !", "Quel endroit, mes aïeux !",
	"Le patron est un génie.", "On se croirait à Vegas… en Picardie.", "Je reviens demain !", "Ça c'est du loisir !",
]
const GRUMBLE_LINES := {
	"cassé": ["C'est en panne !", "Elle marche, votre machine ?", "Remboursez !"],
	"sale": ["C'est collant par terre…", "Ça manque de serpillière ici.", "Beurk."],
	"plein": ["La caisse déborde, je paie comment ?", "Plus de place dans la tirelire !"],
	"attente": ["Ça bouge pas vite…", "Y'a rien de libre ?", "Je m'ennuie."],
	"ko": ["Il y a un monsieur par terre…", "Quelqu'un réveille le type ?"],
	"bagarre": ["Oh là là, ça cogne !", "Je me casse d'ici !"],
}
const TROUBLE_LINES := ["Tu me cherches ?", "C'est qui le patron ici ?!", "Je vais tout casser !", "Hé ho, le loufiat !", "Tu veux ma photo ?"]

const MESS := {
	"verre": {"name": "Verre renversé", "time": 1.0},
	"flaque": {"name": "Flaque de bière", "time": 1.2},
	"tickets": {"name": "Tickets perdants", "time": 0.8},
	"chips": {"name": "Miettes de chips", "time": 0.9},
	"gum": {"name": "Chewing-gum", "time": 1.6},
	"canette": {"name": "Canette écrasée", "time": 0.7},
	"bris": {"name": "Bris de bouteille", "time": 1.4},
}

## Clutter zones of the hangar: rect (x0, z0, x1, z1) and cost to clear.
const ZONES := [
	{"id": "z_nord", "name": "Le coin des palettes", "rect": Rect2(-17, -11, 12, 9), "cost": 300},
	{"id": "z_centre", "name": "Le cimetière à cartons", "rect": Rect2(-5, -11, 11, 9), "cost": 600},
	{"id": "z_est", "name": "L'allée des bâches", "rect": Rect2(6, -11, 11, 9), "cost": 1000},
	{"id": "z_sudest", "name": "Le fond du hangar", "rect": Rect2(6, -2, 11, 13), "cost": 1600},
]


static func item(id: String) -> Dictionary:
	return ITEMS.get(id, {})


static func level_for(points: float) -> int:
	var lv := 0
	for i in LEVELS.size():
		if points >= LEVELS[i][0]:
			lv = i
	return lv


static func shop_ids(level: int) -> Array:
	var out := []
	for id in ITEMS:
		if ITEMS[id].level <= level and ITEMS[id].price > 0:
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool: return ITEMS[a].price < ITEMS[b].price)
	return out
