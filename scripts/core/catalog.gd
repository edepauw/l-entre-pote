class_name Catalog
extends RefCounted

## Everything that can be bought, hired or met. All player-facing text lives here.

## kind: "attraction" earns money, "deco" adds ambiance, "trash" eats mess.
## level: reputation level needed to see it in the shop.
## model: "kit/file" Kenney model, or "proc:<name>" built in code (see Props).
const ITEMS := {
	"comptoir": {
		"name": "Comptoir", "desc": "Le comptoir du bar, avec sa tireuse à trois becs. Les clients y commandent à boire.",
		"kind": "attraction", "price": 260, "level": 0, "model": "proc:comptoir", "size": Vector2(3.6, 1.0), "height": 1.1,
		"earn": 3, "use_time": 7.0, "slots": 3, "cap": 60, "wear": 1.5, "mess": 0.35, "messes": ["verre", "flaque"],
		"anim": "interact-right", "fun": 1.0, "serves": {"soif": 70}, "bar": true,
	},
	# --- Besoins : on y va parce qu'il le faut, pas pour s'amuser (ne compte pas comme un tour).
	"toilettes": {
		"name": "Toilettes", "desc": "Des toilettes. Indispensables quand la bière coule, à nettoyer souvent.",
		"kind": "attraction", "price": 300, "level": 0, "model": "furniture/toilet", "scale": 2.4, "size": Vector2(0.9, 1.1),
		"earn": 0, "use_time": 6.0, "slots": 1, "cap": 1, "wear": 6.0, "mess": 0.1, "messes": ["flaque"],
		"anim": "idle", "fun": 0.0, "serves": {"vessie": 100}, "need_only": true, "upkeep": "menage",
		"alert_broken": "BOUCHÉES", "alert_wear": "C'EST SALE",
	},
	"distrib_snack": {
		"name": "Distributeur de snacks", "desc": "Chips et barres chocolatées. Calme la faim des clients, laisse des miettes.",
		"kind": "attraction", "price": 500, "level": 0, "model": "arcade/vending-machine", "scale": 2.6, "size": Vector2(1.3, 1.2),
		"earn": 2, "use_time": 4.0, "slots": 1, "cap": 40, "wear": 2.0, "mess": 0.45, "messes": ["chips"],
		"anim": "interact-right", "fun": 0.5, "serves": {"faim": 60}, "label": "SNACKS",
	},
	"jukebox": {
		"name": "Juke-box", "desc": "Un juke-box à pièces. Les clients choisissent la musique.",
		"kind": "attraction", "price": 350, "level": 0, "model": "proc:jukebox", "size": Vector2(1.0, 0.7),
		"earn": 2, "use_time": 4.0, "slots": 1, "cap": 30, "wear": 1.0, "mess": 0.4, "messes": ["verre", "flaque"],
		"anim": "interact-left", "fun": 0.6,
	},
	"poing": {
		"name": "Machine à coup de poing", "desc": "On frappe le punching-ball, la machine affiche la force. S'use vite.",
		"kind": "attraction", "price": 450, "level": 0, "model": "proc:poing", "size": Vector2(1.1, 1.0),
		"earn": 2, "use_time": 4.0, "slots": 1, "cap": 40, "wear": 7.0, "mess": 0.1, "messes": ["chips"],
		"anim": "attack-melee-right", "fun": 1.2,
	},
	"billard": {
		"name": "Billard", "desc": "Une table de billard pour deux joueurs.",
		"kind": "attraction", "price": 900, "level": 1, "model": "proc:billard", "size": Vector2(2.6, 1.6),
		"earn": 5, "use_time": 16.0, "slots": 2, "cap": 80, "wear": 3.0, "mess": 0.3, "messes": ["verre", "chips"],
		"anim": "holding-both", "fun": 1.5,
	},
	"babyfoot": {
		"name": "Baby-foot", "desc": "Un baby-foot pour deux joueurs.",
		"kind": "attraction", "price": 650, "level": 1, "model": "proc:babyfoot", "size": Vector2(1.7, 1.2),
		"earn": 3, "use_time": 10.0, "slots": 2, "cap": 50, "wear": 4.0, "mess": 0.2, "messes": ["chips", "flaque"],
		"anim": "holding-both", "fun": 1.3,
	},
	"flipper": {
		"name": "Flipper", "desc": "Un flipper électrique, une bille à la fois.",
		"kind": "attraction", "price": 700, "level": 2, "model": "arcade/pinball", "scale": 2.6, "size": Vector2(1.3, 2.0),
		"earn": 3, "use_time": 8.0, "slots": 1, "cap": 50, "wear": 4.5, "mess": 0.15, "messes": ["chips"],
		"anim": "holding-both", "fun": 1.3,
	},
	"borne": {
		"name": "Borne d'arcade", "desc": "Une borne d'arcade avec un jeu de casse-briques.",
		"kind": "attraction", "price": 750, "level": 2, "model": "arcade/arcade-machine", "scale": 2.6, "size": Vector2(1.1, 1.4),
		"earn": 3, "use_time": 9.0, "slots": 1, "cap": 50, "wear": 3.5, "mess": 0.2, "messes": ["chips", "gum"],
		"anim": "holding-both", "fun": 1.3,
	},
	"pince": {
		"name": "Machine à pince", "desc": "Une machine à peluches : on guide la pince, on attrape un lot.",
		"kind": "attraction", "price": 950, "level": 3, "model": "arcade/claw-machine", "scale": 2.6, "size": Vector2(1.7, 1.8),
		"earn": 4, "use_time": 6.0, "slots": 1, "cap": 70, "wear": 3.0, "mess": 0.1, "messes": ["gum"],
		"anim": "interact-right", "fun": 1.1,
	},
	"fletchettes": {
		"name": "Cible de fléchettes", "desc": "Une cible électronique, trois fléchettes par partie, deux joueurs.",
		"kind": "attraction", "price": 500, "level": 3, "model": "proc:flechettes", "size": Vector2(1.2, 0.5),
		"earn": 2, "use_time": 7.0, "slots": 2, "cap": 40, "wear": 2.0, "mess": 0.25, "messes": ["verre"],
		"anim": "holding-right-shoot", "fun": 1.1,
	},
	"airhockey": {
		"name": "Air hockey", "desc": "Une table d'air hockey pour deux joueurs.",
		"kind": "attraction", "price": 1300, "level": 4, "model": "arcade/air-hockey", "scale": 2.6, "size": Vector2(2.6, 1.8),
		"earn": 5, "use_time": 10.0, "slots": 2, "cap": 80, "wear": 4.0, "mess": 0.2, "messes": ["flaque"],
		"anim": "holding-right", "fun": 1.4,
	},
	"canap": {
		"name": "Coin console", "desc": "Un canapé, une télé et une console de course pour trois joueurs.",
		"kind": "attraction", "price": 1100, "level": 4, "model": "proc:canap", "size": Vector2(2.6, 2.4),
		"earn": 4, "use_time": 18.0, "slots": 3, "cap": 90, "wear": 1.5, "mess": 0.5, "messes": ["chips", "flaque", "verre"],
		"anim": "sit", "fun": 1.4,
	},
	"basket": {
		"name": "Jeu de basket", "desc": "Lancers au panier chronométrés.",
		"kind": "attraction", "price": 1500, "level": 5, "model": "arcade/basketball-game", "scale": 2.6, "size": Vector2(1.7, 2.6),
		"earn": 5, "use_time": 8.0, "slots": 1, "cap": 80, "wear": 4.0, "mess": 0.15, "messes": ["flaque"],
		"anim": "holding-right-shoot", "fun": 1.4,
	},
	"danse": {
		"name": "Tapis de danse", "desc": "Les pieds suivent les flèches à l'écran.",
		"kind": "attraction", "price": 1800, "level": 6, "model": "arcade/dance-machine", "scale": 2.6, "size": Vector2(1.9, 2.7),
		"earn": 6, "use_time": 10.0, "slots": 1, "cap": 90, "wear": 4.0, "mess": 0.3, "messes": ["flaque"],
		"anim": "emote-yes", "fun": 1.6,
	},
	"bowling": {
		"name": "Piste de bowling", "desc": "Une piste de bowling complète. Prend beaucoup de place.",
		"kind": "attraction", "price": 4200, "level": 7, "model": "proc:bowling", "size": Vector2(2.2, 13.0),
		"earn": 9, "use_time": 20.0, "slots": 3, "cap": 160, "wear": 2.5, "mess": 0.35, "messes": ["chips", "verre", "flaque"],
		"anim": "holding-right-shoot", "fun": 2.0,
	},
	# --- Déco : rend les clients heureux autour ---
	"etagere": {"name": "Étagère à bouteilles", "desc": "Des bouteilles devant un grand miroir, derrière le comptoir.", "kind": "deco", "price": 400, "level": 0, "model": "proc:etagere", "size": Vector2(2.4, 0.45), "ambiance": 1.5},
	"fut_kro": {"name": "Fût de Kronenbourre", "desc": "30 demis de Kronenbourre. La blonde de base : tout le monde en prend, marge correcte. À brancher sous le comptoir.", "kind": "boisson", "price": 45, "level": 0, "drink": "kro"},
	"fut_carl": {"name": "Fût de Carlsberk", "desc": "30 demis de Carlsberk. Premier prix : grosse marge, mais les clients ne s'en vantent pas. À brancher sous le comptoir.", "kind": "boisson", "price": 32, "level": 0, "drink": "carl"},
	"fut_hein": {"name": "Fût de Heinekon", "desc": "30 demis de Heinekon. La valeur sûre des jeunes, donne un peu envie de danser. À brancher sous le comptoir.", "kind": "boisson", "price": 55, "level": 1, "drink": "hein"},
	"fut_seize": {"name": "Fût de 1669", "desc": "30 demis de 1669. La « premium » : les habitués l'adorent. À brancher sous le comptoir.", "kind": "boisson", "price": 60, "level": 1, "drink": "seize"},
	"fut_stella": {"name": "Fût de Stella Partouze", "desc": "30 demis de Stella Partouze. Fait causer : les groupes se forment, pourboires en hausse. À brancher sous le comptoir.", "kind": "boisson", "price": 68, "level": 2, "drink": "stella"},
	"fut_corn": {"name": "Fût de Cornard Extra", "desc": "30 demis de Cornard Extra. Légère : on en boit plus, et on court aux toilettes. À brancher sous le comptoir.", "kind": "boisson", "price": 62, "level": 2, "drink": "corn"},
	"fut_bit": {"name": "Fût de Bitweiser", "desc": "30 demis de Bitweiser. La bière des joueurs. À brancher sous le comptoir.", "kind": "boisson", "price": 50, "level": 2, "drink": "bit"},
	"fut_desp": {"name": "Fût de Désespérados", "desc": "30 demis de Désespérados. Remplit la piste… et les bagarres. À brancher sous le comptoir.", "kind": "boisson", "price": 75, "level": 3, "drink": "desp"},
	"fut_leche": {"name": "Fût de Lèche Blonde", "desc": "30 demis de Lèche Blonde. Bière d'abbaye : on reste longtemps et on monte vite. À brancher sous le comptoir.", "kind": "boisson", "price": 85, "level": 4, "drink": "leche"},
	"fut_guin": {"name": "Fût de Guignasse", "desc": "30 demis de Guignasse. Noire, lente à tirer : pourboire double si elle est parfaite. À brancher sous le comptoir.", "kind": "boisson", "price": 90, "level": 5, "drink": "guin"},
	"fut_ducul": {"name": "Fût de Ducul", "desc": "30 demis de Ducul. La tueuse : marge maximale, ivre mort en 4 verres. À brancher sous le comptoir.", "kind": "boisson", "price": 110, "level": 6, "drink": "ducul"},
	"fut_schwep": {"name": "Fût de Schwepètes", "desc": "30 verres de Schwepètes. Le soft : les capitaines de soirée, et ça dessoûle un peu. À brancher sous le comptoir.", "kind": "boisson", "price": 25, "level": 0, "drink": "schwep"},
	"verres": {"name": "Carton de 6 verres", "desc": "Six verres à bière neufs.", "kind": "boisson", "price": 18, "level": 0, "glasses": 6},
	# The fridges (Frigo): the cans out of their cartons and cold, a tip for every cold one served.
	"petit_frigo": {"name": "Petit frigo", "desc": "Frigo de bar à porte vitrée, 24 canettes. Porte fermée, il les rafraîchit : une canette fraîche servie, c'est 1 € de pourboire en plus.", "kind": "deco", "price": 120, "level": 0, "model": "proc:frigo", "size": Vector2(0.93, 0.55), "height": 1.24, "ambiance": 0.0},
	"grand_frigo": {"name": "Grand frigo", "desc": "Le coffre réfrigéré à couvercle vitré : 48 canettes, et glacées. Une canette glacée servie, c'est 2 € de pourboire en plus.", "kind": "deco", "price": 420, "level": 1, "model": "proc:grand_frigo", "size": Vector2(1.8, 0.81), "height": 0.82, "ambiance": 0.0},
	# Tables bring people: each place at a table is a client the bar can hold at a time
	# ("standing": places; clients order from their place, see Npc).
	# The boss's first bar ("bar": clients order at it, like the zinc): the till on it
	# (Props._table_camping, Bar.setup_table); the cans in their cartons, then in fridges.
	"table_camping": {"name": "Table de camping", "desc": "Pliante, un peu bancale : ton premier bar. La caisse dessus, les cartons de canettes à côté. Les clients y prennent leur canette et repartent : pour qu'ils restent, il faut des tables.", "kind": "attraction", "bar": true, "price": 40, "level": 0, "model": "proc:table_camping", "size": Vector2(1.55, 1.0), "height": 0.9,
		"earn": 3, "use_time": 7.0, "slots": 3, "cap": 60, "wear": 0.6, "mess": 0.25, "messes": ["canette"], "anim": "interact-right", "fun": 1.0, "serves": {"soif": 70}, "ambiance": 0.1},
	"mange_debout": {"name": "Mange-debout", "desc": "Table haute pour deux, on y pose son verre.", "kind": "deco", "price": 90, "level": 0, "model": "deco/mange_debout", "scale": 1.0, "size": Vector2(0.8, 0.8), "ambiance": 0.4, "standing": 2},
	"cartons": {"name": "Pile de cartons", "desc": "Laissée par l'ancien proprio. Moche.", "kind": "deco", "price": 0, "level": 99, "model": "deco/cartons", "scale": 1.0, "size": Vector2(1.9, 1.3), "ambiance": -2.0, "junk": true},
	"plante": {"name": "Plante en pot", "desc": "Une plante verte.", "kind": "deco", "price": 60, "level": 0, "model": "furniture/pottedPlant", "scale": 2.4, "ambiance": 1.0},
	"tabouret": {"name": "Tabouret de bar", "desc": "Un tabouret haut.", "kind": "deco", "price": 40, "level": 0, "model": "furniture/stoolBar", "scale": 2.4, "ambiance": 0.5},
	"table": {"name": "Table ronde", "desc": "Une table ronde. Les clients y posent leurs verres.", "kind": "deco", "price": 120, "level": 0, "model": "furniture/tableRound", "scale": 2.0, "ambiance": 1.0},
	"poubelle": {"name": "Poubelle", "desc": "Les clients proches y jettent leurs déchets au lieu du sol.", "kind": "trash", "price": 80, "level": 0, "model": "furniture/trashcan", "scale": 2.4, "ambiance": 0.0},
	"lampe": {"name": "Lampadaire", "desc": "Lampadaire à lumière chaude.", "kind": "deco", "price": 90, "level": 0, "model": "furniture/lampRoundFloor", "scale": 2.4, "ambiance": 1.0, "light": Color(1.0, 0.75, 0.45)},
	"neon_rose": {"name": "Néon rose", "desc": "Un néon rose, joli la nuit.", "kind": "deco", "price": 150, "level": 1, "model": "proc:neon", "size": Vector2(1.4, 0.3), "ambiance": 2.0, "light": Color(1.0, 0.3, 0.7)},
	"neon_bleu": {"name": "Néon bleu", "desc": "Un néon bleu, joli la nuit.", "kind": "deco", "price": 150, "level": 1, "model": "proc:neon", "size": Vector2(1.4, 0.3), "ambiance": 2.0, "light": Color(0.3, 0.6, 1.0)},
	"enceinte": {"name": "Enceinte", "desc": "Une enceinte, la musique porte plus loin.", "kind": "deco", "price": 200, "level": 1, "model": "furniture/speaker", "scale": 2.4, "ambiance": 2.0},
	"canape": {"name": "Canapé", "desc": "Les clients s'y assoient entre deux parties.", "kind": "deco", "price": 260, "level": 2, "model": "furniture/loungeSofa", "scale": 2.4, "ambiance": 1.5},
	"tapis": {"name": "Grand tapis", "desc": "Un grand tapis.", "kind": "deco", "price": 110, "level": 2, "model": "furniture/rugRounded", "scale": 2.4, "ambiance": 1.0, "flat": true},
	"distrib": {"name": "Distributeur de boissons", "desc": "Vend des canettes tout seul, rapporte un peu.", "kind": "attraction", "price": 550, "level": 2, "model": "arcade/vending-machine", "scale": 2.6, "size": Vector2(1.3, 1.2), "earn": 2, "use_time": 3.0, "slots": 1, "cap": 40, "wear": 2.0, "mess": 0.3, "messes": ["canette"], "anim": "interact-right", "fun": 0.6, "serves": {"soif": 50}},
	"palmier": {"name": "Palmier en pot", "desc": "Une grande plante tropicale.", "kind": "deco", "price": 180, "level": 3, "model": "proc:palmier", "size": Vector2(1.0, 1.0), "ambiance": 2.0},
	"boule": {"name": "Boule à facettes", "desc": "Boule disco qui tourne et colore la salle.", "kind": "deco", "price": 400, "level": 5, "model": "proc:disco", "size": Vector2(0.8, 0.8), "ambiance": 3.5, "light": Color(1.0, 1.0, 1.0)},
}

## Structure pieces, sold per grid cell / edge in build mode.
## Floors: price per m², appeal (what clients think of it, the bare concrete is -1).
const STRUCT := {
	"sol_lino": {"name": "Lino des années 80", "price": 4, "appeal": 1, "kind": "floor", "color": Color(0.8, 0.78, 0.62), "color2": Color(0.62, 0.7, 0.55),
		"surf": {"pattern": 2, "a": Color(0.84, 0.8, 0.64), "b": Color(0.66, 0.74, 0.58), "j": Color(0.7, 0.7, 0.6), "cell": Vector2(0.33, 0.33), "joint": 0.004, "vary": 0.04, "rough": 0.4}},
	"sol_beton": {"name": "Béton ciré", "price": 6, "appeal": 1, "kind": "floor", "color": Color(0.55, 0.56, 0.58), "color2": Color(0.5, 0.51, 0.53)},
	"sol_carrelage": {"name": "Carrelage de bistrot", "price": 8, "appeal": 2, "kind": "floor", "color": Color(0.88, 0.84, 0.76), "color2": Color(0.62, 0.36, 0.28)},
	"sol_moquette": {"name": "Moquette de bowling", "price": 9, "appeal": 2, "kind": "floor", "color": Color(0.22, 0.16, 0.42), "color2": Color(0.95, 0.4, 0.5)},
	"sol_parquet": {"name": "Parquet ciré", "price": 10, "appeal": 3, "kind": "floor", "color": Color(0.62, 0.42, 0.26), "color2": Color(0.55, 0.36, 0.22)},
	"sol_tomettes": {"name": "Tomettes à l'ancienne", "price": 11, "appeal": 3, "kind": "floor", "color": Color(0.75, 0.38, 0.25), "color2": Color(0.7, 0.35, 0.22),
		"surf": {"pattern": 5, "a": Color(0.78, 0.4, 0.26), "b": Color(0.7, 0.34, 0.22), "j": Color(0.9, 0.82, 0.7), "cell": Vector2(0.25, 0.25), "joint": 0.01, "vary": 0.1, "rough": 0.6}},
	"sol_damier": {"name": "Damier noir et blanc", "price": 13, "appeal": 4, "kind": "floor", "color": Color(0.95, 0.94, 0.9), "color2": Color(0.1, 0.1, 0.12),
		"surf": {"pattern": 2, "a": Color(0.96, 0.95, 0.91), "b": Color(0.12, 0.12, 0.14), "j": Color(0.7, 0.7, 0.7), "cell": Vector2(0.4, 0.4), "joint": 0.004, "vary": 0.02, "rough": 0.25}},
	"mur": {"name": "Mur en briques", "price": 25, "kind": "wall", "color": Color(0.66, 0.34, 0.26)},
	"mur_blanc": {"name": "Cloison blanche", "price": 18, "kind": "wall", "color": Color(0.9, 0.88, 0.84)},
	"muret": {"name": "Muret", "price": 12, "kind": "low_wall", "color": Color(0.36, 0.3, 0.26)},
	"escalier": {"name": "Escalier", "price": 300, "kind": "stairs", "color": Color(0.45, 0.32, 0.22)},
	"plancher": {"name": "Plancher d'étage", "price": 30, "kind": "deck", "color": Color(0.55, 0.4, 0.28), "color2": Color(0.5, 0.36, 0.24)},
}

## Wall coverings for the room, applied wall by wall: price per metre of wall, appeal.
const WALLPAPERS := {
	"decrepi": {"name": "Crépi fatigué", "price": 0, "appeal": -2,
		"surf": {"pattern": 8, "a": Color(0.74, 0.73, 0.66), "b": Color(0.6, 0.62, 0.53), "j": Color(0.45, 0.42, 0.36), "rough": 0.95}},
	"creme": {"name": "Peinture crème", "price": 6, "appeal": 1, "surf": {"pattern": 0, "a": Color(0.97, 0.9, 0.76), "rough": 0.85}},
	"vert": {"name": "Vert bistrot", "price": 9, "appeal": 2, "surf": {"pattern": 0, "a": Color(0.22, 0.45, 0.36), "rough": 0.7}},
	"rayures": {"name": "Papier rayé bonbon", "price": 12, "appeal": 3,
		"surf": {"pattern": 6, "a": Color(0.98, 0.9, 0.88), "b": Color(0.93, 0.58, 0.58), "j": Color(1, 1, 1), "cell": Vector2(0.16, 1.0), "joint": 0.006, "rough": 0.8}},
	"brique": {"name": "Briques apparentes", "price": 14, "appeal": 3,
		"surf": {"pattern": 1, "a": Color(0.8, 0.4, 0.29), "b": Color(0.72, 0.34, 0.25), "j": Color(0.93, 0.86, 0.76), "cell": Vector2(0.5, 0.2), "joint": 0.016, "vary": 0.05, "rough": 0.9}},
	"metro": {"name": "Carreaux métro", "price": 16, "appeal": 3,
		"surf": {"pattern": 1, "a": Color(0.97, 0.97, 0.95), "b": Color(0.92, 0.94, 0.95), "j": Color(0.66, 0.68, 0.72), "cell": Vector2(0.2, 0.1), "joint": 0.006, "vary": 0.02, "rough": 0.25}},
	"fleuri": {"name": "Papier fleuri 70's", "price": 15, "appeal": 4,
		"surf": {"pattern": 7, "a": Color(0.98, 0.86, 0.56), "b": Color(0.92, 0.46, 0.2), "j": Color(0.5, 0.22, 0.1), "cell": Vector2(0.34, 0.34), "rough": 0.8}},
	"lambris": {"name": "Lambris en bois", "price": 18, "appeal": 4,
		"surf": {"pattern": 3, "a": Color(0.74, 0.5, 0.3), "b": Color(0.68, 0.45, 0.27), "j": Color(0.42, 0.26, 0.15), "cell": Vector2(1.4, 0.14), "joint": 0.005, "vary": 0.05, "rough": 0.5}},
	"nuit": {"name": "Papier bleu nuit étoilé", "price": 22, "appeal": 5,
		"surf": {"pattern": 7, "a": Color(0.13, 0.17, 0.33), "b": Color(0.95, 0.78, 0.32), "j": Color(1, 0.92, 0.6), "cell": Vector2(0.42, 0.42), "rough": 0.6}},
}

## False ceiling of the room: height bought from the Travaux, one step at a time.
const CEILINGS := [
	{"h": 3.2, "name": "Plafond bas", "appeal": -1.0, "cost": 0, "desc": "On se cogne presque. Ça fait cave."},
	{"h": 4.2, "name": "Plafond classique", "appeal": 0.5, "cost": 2500, "desc": "Une vraie hauteur de bistrot, on respire."},
	{"h": 5.4, "name": "Plafond haut", "appeal": 1.5, "cost": 6000, "desc": "Volume de brasserie parisienne. Les clients adorent."},
	{"h": 7.0, "name": "Double hauteur", "appeal": 2.5, "cost": 12000, "desc": "Une salle immense : de quoi construire une mezzanine à l'étage."},
]

## What the evening reviews talk about.
const REVIEW_CATS := {
	"deco": "Décoration", "proprete": "Propreté", "amusement": "Amusement", "service": "Service", "confort": "Confort",
}
const REVIEW_TEXTS := {
	"deco": {
		"bad": ["On se croirait dans un entrepôt. Les murs font peur, un coup de papier peint ne ferait pas de mal.", "Béton nu et murs tachés… L'ambiance est aussi froide que la bière.", "Sympa mais vraiment moche. Un peu de déco et je reviens !"],
		"mid": ["Correct. Avec un vrai sol et quelques plantes, ce serait chaleureux.", "Le lieu a du potentiel, il manque juste un peu de déco."],
		"good": ["Quelle déco ! Le papier peint est magnifique, on s'y sent bien.", "Superbe ambiance, on resterait des heures.", "Le décor est canon, j'ai pris 30 photos."],
	},
	"proprete": {
		"bad": ["Verres sales partout, sol qui colle. Passez un coup de balai !", "Des flaques, des chips écrasées… Un peu de ménage svp.", "Pas un verre propre à 22 h. Faut faire la plonge, patron !"],
		"mid": ["Plutôt propre, quelques verres traînaient sur les tables.", "Propre dans l'ensemble, un ou deux détails."],
		"good": ["Nickel ! Tables propres, verres qui brillent.", "Propre comme un sou neuf, bravo."],
	},
	"amusement": {
		"bad": ["On s'ennuie un peu. Il manque des jeux : billard, baby-foot ?", "Pas grand-chose à faire à part boire. Mettez des machines !"],
		"mid": ["Quelques jeux sympas, on en voudrait un ou deux de plus.", "Bonne base, il manque juste un baby-foot pour les soirées."],
		"good": ["Plein de jeux, on ne voit pas le temps passer !", "Entre le billard et les machines, soirée géniale."],
	},
	"service": {
		"bad": ["Attendu une éternité au comptoir pour une blonde.", "Personne derrière le bar, j'ai fini par partir.", "Plus de bière à 23 h, sérieusement ?"],
		"mid": ["Service correct, un peu d'attente aux heures de pointe.", "Bière bonne, service un peu lent."],
		"good": ["Service rapide, pression parfaite, rien à dire.", "Le patron tire la meilleure pression du quartier !"],
	},
	"confort": {
		"bad": ["Pas de toilettes après trois bières ? Sérieusement ?", "J'avais faim, rien à grignoter. Je suis allé au kebab d'en face.", "Toilettes bouchées toute la soirée. Beurk."],
		"mid": ["Il manque un petit truc à grignoter, sinon ça va.", "Les toilettes mériteraient un coup de serpillière."],
		"good": ["Tout ce qu'il faut : à boire, à grignoter, et des toilettes propres !", "On ne manque de rien, on reste toute la soirée."],
	},
}

## Client needs, 0 = satisfied, 100 = unbearable. rate: points per second of real time.
## start: random value on arrival. warn: the client starts thinking about it (and loses
## satisfaction); crit: it can't wait any more and leaves if nothing in the bar answers it.
## level: reputation rank from which clients have this need (rank 0 keeps the tutorial simple).
const NEEDS := {
	"soif": {"name": "Soif", "rate": 0.45, "start": Vector2(35, 70), "warn": 60.0, "crit": 92.0, "day": 1, "icon": "🍺"},
	"ennui": {"name": "Ennui", "rate": 0.25, "start": Vector2(10, 30), "warn": 60.0, "crit": 90.0, "day": 1},
	"vessie": {"name": "Envie pressante", "rate": 0.08, "start": Vector2(0, 25), "warn": 60.0, "crit": 88.0, "day": 4, "icon": "🚽"},
	"faim": {"name": "Faim", "rate": 0.22, "start": Vector2(0, 45), "warn": 65.0, "crit": 92.0, "day": 4, "icon": "🍔"},
}
## What a drink does to the needs.
## (Was DRINK_NEEDS: each drink now says what it does to soif and vessie, see DRINKS.)
## Thoughts when a need gets pressing ("warn") and when there is nothing for it ("none").
const THOUGHTS := {
	"soif": {"warn": ["J'ai le gosier sec…", "Une petite mousse, ce serait pas de refus.", "Soif !"],
		"none": ["Y'a rien à boire ici ?"]},
	"ennui": {"warn": ["Je m'ennuie un peu…", "Y'a rien à faire ?", "Bon, on joue à quoi ?"],
		"none": ["On s'ennuie ferme ici."]},
	"vessie": {"warn": ["Où sont les toilettes ?", "Faut que j'aille au petit coin…", "Trop de bière, là."],
		"none": ["Pas de toilettes ?! Je rentre chez moi !", "Même pas de WC… Je file."]},
	"faim": {"warn": ["J'ai un petit creux.", "Y'a des chips quelque part ?", "Mon ventre gargouille…"],
		"none": ["Rien à grignoter ? Je vais au kebab.", "J'ai trop faim, je m'en vais."]},
}
## What the boss reads about tonight's complaints on the phone.
const COMPLAINT_LABELS := {
	"service": "attente au comptoir", "attente": "rien de libre", "sec": "plus rien à boire", "sale": "saleté",
	"cassé": "machines en panne", "plein": "caisses pleines", "toilettes": "pas de toilettes", "faim": "rien à manger",
	"soif": "personne pour servir", "wc_sale": "toilettes sales", "bagarre": "bagarres", "ko": "clients KO",
}

## Staff, unlocked by reputation level. Salary is paid each night.
const STAFF := {
	"caisse": {"name": "Sophie", "job": "Serveuse", "desc": "Sert les clients au comptoir et récupère l'argent des machines.", "salary": 60, "level": 2, "model": "pote-sophie"},
	"menage": {"name": "Serge", "job": "Agent de nettoyage", "desc": "Nettoie tout ce que les clients salissent.", "salary": 55, "level": 3, "model": "pote-serge"},
	"maintenance": {"name": "Gérard", "job": "Agent de maintenance", "desc": "Entretient et répare les machines.", "salary": 70, "level": 4, "model": "pote-gege"},
	"securite": {"name": "Bruno", "job": "Sécurité", "desc": "Sort les fauteurs de troubles et ramasse les KO.", "salary": 90, "level": 5, "model": "pote-bruno"},
}

## Reputation levels: points needed and a title.
const LEVELS := [
	[0, "Bar de quartier"],
	[60, "Bar animé"],
	[180, "Bar connu"],
	[380, "Bar réputé"],
	[680, "Salle de jeux"],
	[1100, "Grande salle de jeux"],
	[1700, "Complexe de loisirs"],
	[2500, "Lieu incontournable"],
	[3600, "Légende de la ville"],
]

const CLIENT_NAMES := [
	"Julien", "Claire", "Marc", "Gérard", "Sarah", "Alain", "Nadia", "Paul", "Annie", "Laurent",
	"Justine", "Samir", "Yves", "Léa", "Thomas", "Pierre", "Agathe", "Jacques", "Mélanie", "Sophie",
	"Karim", "Élodie", "Hugo", "Camille", "Lucie", "Henri", "Rémi", "Elsa", "Djamel", "Odile",
]

## Phone flavour.
const MUM_TEXTS := [
	"T'as mangé ? Pas que des chips hein.", "Tu rentres à quelle heure ? Je laisse la lumière.",
	"Ta tante Josiane demande si tu fais des prix pour les anniversaires.", "Bisous mon grand. Couvre-toi, il fait frais dans ton hangar.",
	"J'ai vu ton bar sur internet ! Enfin je crois. C'est bien le hangar gris ?", "Ton père dit que le billard c'est un bon investissement. Il veut jouer gratuit.",
]
const WELCOME := [
	["Tonton Roger", "Salut fiston ! Le local est à toi, avec mon vieux zinc et la glacière derrière. Pas de fût, pas de tireuse qui marche : tu vas acheter des packs au Carrefourre, juste à gauche en sortant, et tu sers en canette. Je t'ai laissé 6 verres et 60 balles."],
	["Tonton Roger", "Les canettes vides, ils les jettent par terre. Ramasse, sinon ça fait boui-boui."],
	["Tonton Roger", "Je te préviens, c'est pas joli-joli : crépi moisi et béton nu. Les clients aiment la déco, ils restent plus longtemps dans un bel endroit. En mode construction tu peux changer le papier peint et les sols."],
	["Tonton Roger", "Ah, et tourne la pancarte OUVERT, sinon personne vient. Je te fais confiance. Bises, Roger."],
]

## Cans in a pack bought at the supermarket.
const PACK := 6


## What a pack of drink d costs at the supermarket: dearer per serving than a keg (that is
## what the taps are for), a little under what the clients pay.
static func pack_price(d: String) -> int:
	var it: Dictionary = ITEMS.get("fut_" + d, {})
	return maxi(4, int(ceil(float(it.get("price", 40)) / 30.0 * PACK * 1.35)))


const TROUBLE_NAMES := ["Rayan", "Alex", "Rocky", "Bob", "Jean-Michel", "Kévin", "Teddy", "Gaston"]

## What clients ask for at the bar: parodies of the world's best-known beers (and one soft).
## Any keg goes on any of the three taps (Game.taps). marque: the brand; name: as asked for;
## prix: a demi, paid into the counter's till; cout: the keg of 30, at the wholesaler; force:
## how much one glass goes to the head (PoteBody.drunk, 1 = out cold); level: the bar's level
## to order it; tirage: how fast it pours; soif / vessie: what a glass does to those needs;
## logo: its label (tools/logos/bieres.py).
const DRINKS := {
	"kro": {"marque": "Kronenbourre", "name": "une Kronenbourre", "prix": 3, "cout": 45, "force": 0.11, "level": 0, "tirage": 1.0, "alcool": true,
		"color": Color(0.98, 0.76, 0.2), "foam": true, "soif": -70, "vessie": 30, "logo": "res://models/bar/bieres/kro_logo.png",
		"asks": ["Une Kro !", "Une Kronenbourre, patron !", "Un demi de Kro bien frais !"]},
	"carl": {"marque": "Carlsberk", "name": "une Carlsberk", "prix": 2, "cout": 32, "force": 0.09, "level": 0, "tirage": 1.0, "alcool": true,
		"color": Color(0.95, 0.8, 0.35), "foam": true, "soif": -70, "vessie": 30, "logo": "res://models/bar/bieres/carl_logo.png",
		"asks": ["Une Carlsberk… la moins chère.", "Un demi de Carlsberk, je suis fauché.", "Une Carlsberk, c'est probablement la pire mais bon."]},
	"hein": {"marque": "Heinekon", "name": "une Heinekon", "prix": 4, "cout": 55, "force": 0.12, "level": 1, "tirage": 1.0, "alcool": true,
		"color": Color(0.98, 0.78, 0.22), "foam": true, "soif": -70, "vessie": 30, "logo": "res://models/bar/bieres/hein_logo.png",
		"asks": ["Une Heinekon !", "Une Heine', s'te plaît !", "Une Heinekon bien fraîche !"]},
	"seize": {"marque": "1669", "name": "une 1669", "prix": 4, "cout": 60, "force": 0.12, "level": 1, "tirage": 1.0, "alcool": true,
		"color": Color(0.97, 0.74, 0.18), "foam": true, "soif": -70, "vessie": 30, "logo": "res://models/bar/bieres/seize_logo.png",
		"asks": ["Une 1669 !", "Une Seize-Soixante-Neuf, patron.", "Une 1669, c'est la classe."]},
	"stella": {"marque": "Stella Partouze", "name": "une Stella", "prix": 5, "cout": 68, "force": 0.13, "level": 2, "tirage": 1.0, "alcool": true,
		"color": Color(0.98, 0.8, 0.25), "foam": true, "soif": -70, "vessie": 30, "logo": "res://models/bar/bieres/stella_logo.png",
		"asks": ["Une Stella Partouze !", "Une Stella, et pas de commentaire.", "Une Partouze ! Euh… une Stella."]},
	"corn": {"marque": "Cornard Extra", "name": "une Cornard", "prix": 5, "cout": 62, "force": 0.1, "level": 2, "tirage": 1.0, "alcool": true,
		"color": Color(1.0, 0.9, 0.5), "foam": false, "soif": -70, "vessie": 40, "logo": "res://models/bar/bieres/corn_logo.png",
		"asks": ["Une Cornard avec du citron !", "Une Cornard Extra !", "Une Cornard, c'est l'été !"]},
	"bit": {"marque": "Bitweiser", "name": "une Bitweiser", "prix": 4, "cout": 50, "force": 0.11, "level": 2, "tirage": 1.0, "alcool": true,
		"color": Color(0.98, 0.82, 0.3), "foam": true, "soif": -70, "vessie": 30, "logo": "res://models/bar/bieres/bit_logo.png",
		"asks": ["Une Bitweiser !", "Une Bit', patron !", "Une Bitweiser, le roi des bières… paraît-il."]},
	"desp": {"marque": "Désespérados", "name": "une Désespérados", "prix": 5, "cout": 75, "force": 0.15, "level": 3, "tirage": 1.0, "alcool": true,
		"color": Color(0.95, 0.72, 0.2), "foam": true, "soif": -70, "vessie": 30, "logo": "res://models/bar/bieres/desp_logo.png",
		"asks": ["Une Désespérados !", "Une Désesp', j'ai le cafard.", "Une Désespérados, goût téquila !"]},
	"leche": {"marque": "Lèche Blonde", "name": "une Lèche", "prix": 6, "cout": 85, "force": 0.17, "level": 4, "tirage": 1.0, "alcool": true,
		"color": Color(0.85, 0.45, 0.1), "foam": true, "soif": -70, "vessie": 30, "logo": "res://models/bar/bieres/leche_logo.png",
		"asks": ["Une Lèche !", "Une Lèche Blonde, patron.", "Une Lèche bien servie !"]},
	"guin": {"marque": "Guignasse", "name": "une Guignasse", "prix": 6, "cout": 90, "force": 0.13, "level": 5, "tirage": 0.6, "alcool": true,
		"color": Color(0.1, 0.06, 0.04), "foam": true, "soif": -70, "vessie": 30, "logo": "res://models/bar/bieres/guin_logo.png",
		"asks": ["Une Guignasse !", "Une Guignasse, et prends ton temps !", "Une Guinn'… Guignasse !"]},
	"ducul": {"marque": "Ducul", "name": "une Ducul", "prix": 7, "cout": 110, "force": 0.24, "level": 6, "tirage": 1.0, "alcool": true,
		"color": Color(0.98, 0.84, 0.35), "foam": true, "soif": -70, "vessie": 30, "logo": "res://models/bar/bieres/ducul_logo.png",
		"asks": ["Une Ducul !", "Une Ducul, la plus forte !", "Donne-moi une Ducul, je veux oublier."]},
	"schwep": {"marque": "Schwepètes", "name": "une Schwepètes", "prix": 3, "cout": 25, "force": 0.0, "level": 0, "tirage": 1.0, "alcool": false,
		"color": Color(0.85, 0.95, 1.0), "foam": false, "soif": -75, "vessie": 15, "logo": "res://models/bar/bieres/schwep_logo.png",
		"asks": ["Une Schwepètes !", "Un soft, une Schwepètes.", "Je conduis : une Schwepètes."]},
}
## Drink ids of older saves.
const DRINK_RENAMED := {"blonde": "kro", "ambree": "leche", "limonade": "schwep"}

## Fill of the glass, from 0 (empty) to 1 (brim). The white line is at LINE.
const LINE := 0.9
const PERFECT := Vector2(0.84, 0.97)

const SERVED_LINES := {
	"parfait": ["Pile poil ! Chapeau, patron.", "Ça, c'est un demi !", "Magnifique, la mousse !", "Le geste parfait."],
	"bien": ["Merci patron !", "Santé !", "Ça fait du bien."],
	"leger": ["Il est à moitié vide, ton verre…", "Radin, va !", "Tu remplis jusqu'au trait, normalement."],
	"deborde": ["Ça colle de partout !", "Tu m'en as mis sur les doigts !", "Il déborde, ton verre…"],
	"faux": ["C'est pas ce que j'ai demandé !", "J'avais dit autre chose…", "Tu m'écoutes quand je parle ?"],
}

const HAPPY_LINES := [
	"Santé !", "C'est ma tournée… de toi.", "J'adore ce hangar !", "Encore une !", "Quel endroit, mes aïeux !",
	"Le patron est un génie.", "On se croirait à Vegas… en Picardie.", "Je reviens demain !", "Ça c'est du loisir !",
]
const GRUMBLE_LINES := {
	"cassé": ["C'est en panne !", "Elle marche, votre machine ?", "Remboursez !"],
	"sale": ["C'est collant par terre…", "Ça manque de serpillière ici.", "Beurk."],
	"plein": ["La caisse déborde, je paie comment ?", "Plus de place dans la tirelire !"],
	"attente": ["Ça bouge pas vite…", "Y'a rien de libre ?", "Je m'ennuie."],
	"service": ["On peut être servi, ici ?", "Patron ! Y'a quelqu'un ?!", "Je vais boire ailleurs."],
	"ko": ["Il y a un monsieur par terre…", "Quelqu'un réveille le type ?"],
	"wc_sale": ["Les toilettes… quelle horreur.", "Faudrait nettoyer les WC, patron !"],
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

## Clutter zones of the hangar: rect (x, z, width, depth) and cost to clear. The bar starts
## as a small room by the door (8 x 6.5 m); the first three zones are the cheap ones around it.
## sign: where the price board stands (position, rotation) when the default spot would be
## inside another closed zone.
const ZONES := [
	{"id": "z_arriere", "name": "L'arrière-boutique", "rect": Rect2(-10.5, -2, 8, 7.5), "cost": 2500,
		"sign": [Vector3(-9.7, 0, 5.85), 0.0],
		"desc": "Derrière le comptoir, l'ancienne réserve. Assez de place pour un billard."},
	{"id": "z_ouest", "name": "Côté ouest", "rect": Rect2(-18, -2, 7.5, 14), "cost": 3500,
		"sign": [Vector3(-10.15, 0, 9.6), PI / 2],
		"desc": "Tout le côté ouest jusqu'aux vitrines, encombré de vieux fûts."},
	{"id": "z_atelier", "name": "L'atelier", "rect": Rect2(-2.5, -2, 8.5, 14), "cost": 5000,
		"sign": [Vector3(-2.85, 0, 7.6), -PI / 2],
		"desc": "L'ancien atelier de Tonton Roger, avec une vitrine sur la rue."},
	{"id": "z_nord", "name": "Fond nord-ouest", "rect": Rect2(-17, -11, 12, 9), "cost": 4500,
		"desc": "Rempli de palettes. De la place pour un billard."},
	{"id": "z_centre", "name": "Fond nord", "rect": Rect2(-5, -11, 11, 9), "cost": 8000,
		"desc": "Rempli de cartons vides. Grande salle au milieu du hangar."},
	{"id": "z_est", "name": "Fond nord-est", "rect": Rect2(6, -11, 11, 9), "cost": 12000,
		"desc": "Bâches et bidons. Assez long pour une piste de bowling."},
	{"id": "z_sudest", "name": "Côté est", "rect": Rect2(6, -2, 11, 13), "cost": 18000,
		"desc": "Tout le côté est, avec ses grandes vitres. Double la surface du bar."},
]


## Ids from older saves, before the bar stopped being a tabac.
const RENAMED := {"vitrine": "etagere", "grattage": "jukebox", "fut_blonde": "fut_kro", "fut_ambree": "fut_leche", "fut_limonade": "fut_schwep"}


static func fix_id(id: String) -> String:
	var base := id.get_slice("#", 0)
	return RENAMED.get(base, base)


## The boss's skill game on each machine: kind and a colour for its screen.
const GAMES := {
	"poing": ["jauge", Color(1.0, 0.35, 0.25)], "pince": ["jauge", Color(0.95, 0.45, 0.85)], "basket": ["jauge", Color(1.0, 0.6, 0.2)],
	"fletchettes": ["cible", Color(0.3, 0.85, 0.45)], "billard": ["cible", Color(0.35, 0.85, 0.4)], "airhockey": ["cible", Color(0.35, 0.7, 1.0)], "bowling": ["cible", Color(1.0, 0.75, 0.25)],
	"babyfoot": ["rythme", Color(0.4, 0.8, 1.0)], "flipper": ["rythme", Color(1.0, 0.4, 0.6)], "borne": ["rythme", Color(0.6, 0.5, 1.0)], "danse": ["rythme", Color(1.0, 0.3, 0.8)], "canap": ["rythme", Color(0.4, 1.0, 0.6)],
}


## Second-hand items travel as "id#condition" (orders, parcels, stock) until placed.
static func base_id(id: String) -> String:
	return fix_id(id)


static func cond_of(id: String) -> String:
	return id.get_slice("#", 1) if "#" in id else "bon"


## Condition of a second-hand item: price factor, wear on arrival, how fast it wears.
const CONDITIONS := {
	"neuf": {"name": "Neuf", "mult": 1.0, "wear": 0.0, "rate": 0.8, "color": Color(0.2, 0.65, 0.35),
		"desc": "Jamais servi, s'use lentement."},
	"bon": {"name": "Très bon état", "mult": 0.75, "wear": 12.0, "rate": 1.0, "color": Color(0.25, 0.5, 0.9),
		"desc": "Quelques rayures, rien de grave."},
	"use": {"name": "Usé", "mult": 0.5, "wear": 50.0, "rate": 1.35, "color": Color(0.9, 0.55, 0.1),
		"desc": "A vécu. S'abîme plus vite, à entretenir souvent."},
	"hs": {"name": "À réparer", "mult": 0.3, "wear": 100.0, "rate": 1.5, "color": Color(0.85, 0.25, 0.2),
		"desc": "En panne à l'arrivée : il faudra le réparer avant de gagner un sou."},
}
## New, from the "Matériel neuf" catalogue: always there, but dearer.
const NEW_MARKUP := 1.35
const SELLERS := ["Gégé59", "Brocante_Lulu", "JeanMi_du_Nord", "Mamie Arcade", "Le Roi du Flip", "DédéDéstock", "Sylvie_Vintage", "BarAvendre62", "Tonton_Flipper", "Karine_Débarras"]


## Popularity stars (1..5) and how fast an attraction wears, for the shop.
static func needs_text(it: Dictionary) -> String:
	var out := []
	for n in it.get("serves", {}):
		out.append(NEEDS[n].name.to_lower())
	return ", ".join(out)


static func popularity(it: Dictionary) -> int:
	return clampi(int(round((float(it.get("fun", 1.0)) - 0.6) * 5.0)), 1, 5)


static func wear_label(it: Dictionary) -> String:
	var w := float(it.get("wear", 2.0))
	return "faible" if w < 2.0 else ("moyenne" if w < 4.0 else "forte")


static func item(id: String) -> Dictionary:
	if id.begins_with("carton:") or id.begins_with("rouleau:"):
		return chantier_item(id)
	return ITEMS.get(fix_id(id), {})


## Floors and wallpapers come in boxes (Matériel > Déco), laid by hand with the box in his
## arms (Chantier): a box of tiles covers TILE_M2 m² of floor, a roll ROLL_M metres of wall.
const TILE_M2 := 4
const ROLL_M := 5


static func chantier_ids() -> Array:
	var out := []
	for f in STRUCT:
		if STRUCT[f].kind == "floor":
			out.append("carton:" + f)
	for w in WALLPAPERS:
		if int(WALLPAPERS[w].price) > 0:
			out.append("rouleau:" + w)
	return out


static func chantier_item(id: String) -> Dictionary:
	var fin := id.get_slice(":", 1)
	if id.begins_with("carton:") and STRUCT.has(fin):
		var f: Dictionary = STRUCT[fin]
		return {"name": "Carton de %s" % f.name.to_lower(), "kind": "chantier", "fin": fin, "floor": true, "level": 0,
			"price": int(f.price) * TILE_M2, "appeal": f.get("appeal", 0), "color": f.color,
			"desc": "%d m² de %s, à poser toi-même : carton en main, vise le sol et [E]." % [TILE_M2, f.name.to_lower()]}
	if id.begins_with("rouleau:") and WALLPAPERS.has(fin):
		var w: Dictionary = WALLPAPERS[fin]
		return {"name": "Rouleau : %s" % w.name.to_lower(), "kind": "chantier", "fin": fin, "floor": false, "level": 0,
			"price": int(w.price) * ROLL_M, "appeal": w.get("appeal", 0), "color": w.surf.a,
			"desc": "%d m de mur en %s : rouleau en main, vise un mur de la salle et [E]." % [ROLL_M, w.name.to_lower()]}
	return {}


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
