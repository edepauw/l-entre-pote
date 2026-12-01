class_name Catalog
extends RefCounted

## Everything that can be bought, hired or met. All player-facing text lives here.

## kind: "attraction" earns money, "deco" adds ambiance, "trash" eats mess.
## level: reputation level needed to see it in the shop.
## model: "kit/file" Kenney model, or "proc:<name>" built in code (see Props).
const ITEMS := {
	"comptoir": {
		"name": "Le Zinc-Zinc", "desc": "Le comptoir du bar. Un demi, un café, une limonade : ça tinte dans la caisse.",
		"kind": "attraction", "price": 0, "level": 0, "model": "proc:comptoir", "size": Vector2(3.6, 1.0), "height": 1.1,
		"earn": 3, "use_time": 7.0, "slots": 3, "cap": 60, "wear": 1.5, "mess": 0.35, "messes": ["verre", "flaque"],
		"anim": "interact-right", "fun": 1.0, "serves": {"soif": 70},
	},
	# --- Besoins : on y va parce qu'il le faut, pas pour s'amuser (ne compte pas comme un tour).
	"toilettes": {
		"name": "Le Petit Coin Coin", "desc": "Des toilettes. Plus la bière coule, plus elles deviennent indispensables… et sales.",
		"kind": "attraction", "price": 300, "level": 0, "model": "furniture/toilet", "scale": 2.4, "size": Vector2(0.9, 1.1),
		"earn": 0, "use_time": 6.0, "slots": 1, "cap": 1, "wear": 6.0, "mess": 0.1, "messes": ["flaque"],
		"anim": "idle", "fun": 0.0, "serves": {"vessie": 100}, "need_only": true, "upkeep": "menage",
		"alert_broken": "BOUCHÉES", "alert_wear": "C'EST SALE",
	},
	"distrib_snack": {
		"name": "Le Snack-Attaque", "desc": "Distributeur de chips et de barres chocolatées. Ça cale un creux, ça rapporte, ça miette.",
		"kind": "attraction", "price": 500, "level": 0, "model": "arcade/vending-machine", "scale": 2.6, "size": Vector2(1.3, 1.2),
		"earn": 2, "use_time": 4.0, "slots": 1, "cap": 40, "wear": 2.0, "mess": 0.45, "messes": ["chips"],
		"anim": "interact-right", "fun": 0.5, "serves": {"faim": 60}, "label": "SNACKS",
	},
	"jukebox": {
		"name": "Le Juke-Box Office", "desc": "Un juke-box à pièces. Une chanson, un verre, et tout le bar chante faux.",
		"kind": "attraction", "price": 350, "level": 0, "model": "proc:jukebox", "size": Vector2(1.0, 0.7),
		"earn": 2, "use_time": 4.0, "slots": 1, "cap": 30, "wear": 1.0, "mess": 0.4, "messes": ["verre", "flaque"],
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
	"etagere": {"name": "L'Étagère à Gnôle", "desc": "Des bouteilles de toutes les couleurs devant un grand miroir. Le cœur d'un vrai bar.", "kind": "deco", "price": 400, "level": 0, "model": "proc:etagere", "size": Vector2(2.4, 0.45), "ambiance": 1.5},
	"fut_blonde": {"name": "Fût de blonde", "desc": "30 demis de blonde. À brancher sous le comptoir.", "kind": "boisson", "price": 45, "level": 0, "drink": "blonde"},
	"fut_ambree": {"name": "Fût d'ambrée", "desc": "30 demis d'ambrée, pour les connaisseurs.", "kind": "boisson", "price": 55, "level": 0, "drink": "ambree"},
	"fut_limonade": {"name": "Fût de limonade", "desc": "30 verres de limonade. Les enfants et les chauffeurs vous remercient.", "kind": "boisson", "price": 25, "level": 0, "drink": "limonade"},
	"verres": {"name": "Carton de 6 verres", "desc": "Six verres à bière tout neufs. Ils finiront sous une table.", "kind": "boisson", "price": 18, "level": 0, "glasses": 6},
	"mange_debout": {"name": "Le Mange-Debout", "desc": "Table haute pour deux. On y pose son verre et on refait le monde.", "kind": "deco", "price": 90, "level": 0, "model": "deco/mange_debout", "scale": 1.0, "size": Vector2(0.8, 0.8), "ambiance": 0.4, "standing": 2},
	"cartons": {"name": "Pile de cartons", "desc": "Laissée par l'ancien proprio. Moche.", "kind": "deco", "price": 0, "level": 99, "model": "deco/cartons", "scale": 1.0, "size": Vector2(1.9, 1.3), "ambiance": -2.0, "junk": true},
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
	"distrib": {"name": "La Machine à Sous-Bocks", "desc": "Distributeur de boissons. Rapporte un peu, sans personne derrière.", "kind": "attraction", "price": 550, "level": 2, "model": "arcade/vending-machine", "scale": 2.6, "size": Vector2(1.3, 1.2), "earn": 2, "use_time": 3.0, "slots": 1, "cap": 40, "wear": 2.0, "mess": 0.3, "messes": ["canette"], "anim": "interact-right", "fun": 0.6, "serves": {"soif": 50}},
	"palmier": {"name": "Le Palmier Arès", "desc": "Une grande plante tropicale. Vacances garanties dans un hangar.", "kind": "deco", "price": 180, "level": 3, "model": "proc:palmier", "size": Vector2(1.0, 1.0), "ambiance": 2.0},
	"boule": {"name": "La Boule à Facettes de Bœuf", "desc": "Boule disco. Les danseurs l'adorent, les épileptiques un peu moins.", "kind": "deco", "price": 400, "level": 5, "model": "proc:disco", "size": Vector2(0.8, 0.8), "ambiance": 3.5, "light": Color(1.0, 1.0, 1.0)},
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

## False ceiling of the room: height bought from the Gros Bras, one step at a time.
const CEILINGS := [
	{"h": 3.2, "name": "Plafond bas", "appeal": -1.0, "cost": 0, "desc": "On se cogne presque. Ça fait cave."},
	{"h": 4.2, "name": "Plafond classique", "appeal": 0.5, "cost": 800, "desc": "Une vraie hauteur de bistrot, on respire."},
	{"h": 5.4, "name": "Plafond haut", "appeal": 1.5, "cost": 1800, "desc": "Volume de brasserie parisienne. Les clients adorent."},
	{"h": 7.0, "name": "Double hauteur", "appeal": 2.5, "cost": 3500, "desc": "Une salle immense : de quoi construire une mezzanine à l'étage."},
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
const DRINK_NEEDS := {"blonde": {"soif": -70.0, "vessie": 30.0}, "ambree": {"soif": -70.0, "vessie": 30.0}, "limonade": {"soif": -75.0, "vessie": 15.0}}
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
	"caisse": {"name": "Sophie Nances", "job": "Employée", "desc": "Fait le tour des machines et récupère l'argent.", "salary": 60, "level": 2, "model": "pote-sophie"},
	"menage": {"name": "Serge Pillière", "job": "Agent de nettoyage", "desc": "Nettoie tout ce que les clients salissent.", "salary": 55, "level": 3, "model": "pote-serge"},
	"maintenance": {"name": "Gégé Laclé", "job": "Agent de maintenance", "desc": "Entretient et répare les machines.", "salary": 70, "level": 4, "model": "pote-gege"},
	"securite": {"name": "Bruno Videur", "job": "Sécurité", "desc": "Sort les fauteurs de troubles et ramasse les KO.", "salary": 90, "level": 5, "model": "pote-bruno"},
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

## Phone flavour.
const MUM_TEXTS := [
	"T'as mangé ? Pas que des chips hein.", "Tu rentres à quelle heure ? Je laisse la lumière.",
	"Ta tante Josiane demande si tu fais des prix pour les anniversaires.", "Bisous mon grand. Couvre-toi, il fait frais dans ton hangar.",
	"J'ai vu ton bar sur internet ! Enfin je crois. C'est bien le hangar gris ?", "Ton père dit que le billard c'est un bon investissement. Il veut jouer gratuit.",
]
const WELCOME := [
	["Tonton Roger", "Salut fiston ! Le bar est à toi maintenant. Je t'ai laissé un fût de blonde et un de limonade sous le zinc, et 10 verres."],
	["Tonton Roger", "Quand un fût est vide : tu le débranches, tu le jettes, et tu en commandes chez Brass'Express. Et lave tes verres, bon sang."],
	["Tonton Roger", "Je te préviens, c'est pas joli-joli : crépi moisi et béton nu. Les clients aiment la déco, ils restent plus longtemps dans un bel endroit. Touche [B] : Papier peint mur par mur, et Sols."],
	["Tonton Roger", "Ah, et tourne la pancarte OUVERT, sinon personne vient. Je te fais confiance. Bises, Roger."],
]

const TROUBLE_NAMES := ["Ray Volté", "Al Kolo", "Rocky Bal-Boum", "Bob Agarre", "Jean-Mi Lébouteil", "Kévin Tamarre", "Teddy Fficile", "Gaston Lagaffe-Pas"]

## What clients ask for at the bar, poured at the tap tower of the zinc.
## tap: index of the tap on the counter (0 red, 1 blue, 2 yellow handle).
const DRINKS := {
	"blonde": {"name": "une blonde", "tap": 2, "color": Color(1.0, 0.72, 0.12), "foam": true,
		"asks": ["Une blonde !", "Un demi de blonde, patron !", "Une pression bien fraîche !", "Une blonde, s'te plaît !"]},
	"ambree": {"name": "une ambrée", "tap": 0, "color": Color(0.75, 0.3, 0.08), "foam": true,
		"asks": ["Une ambrée !", "Un demi d'ambrée !", "Une ambrée, et pas trop de mousse !"]},
	"limonade": {"name": "une limonade", "tap": 1, "color": Color(0.75, 0.92, 1.0), "foam": false,
		"asks": ["Une limonade !", "Une limo, s'il vous plaît !", "Un truc sans alcool… une limonade ?"]},
}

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
	{"id": "z_arriere", "name": "L'arrière-boutique", "rect": Rect2(-10.5, -2, 8, 7.5), "cost": 150,
		"sign": [Vector3(-9.7, 0, 5.85), 0.0],
		"desc": "Derrière le zinc, la réserve de l'ancien proprio. Assez de place pour un billard."},
	{"id": "z_ouest", "name": "Le coin des fûts rouillés", "rect": Rect2(-18, -2, 7.5, 14), "cost": 250,
		"sign": [Vector3(-10.15, 0, 9.6), PI / 2],
		"desc": "Des fûts vides et des caisses de limonade périmée. Tout le côté ouest, jusqu'aux vitrines."},
	{"id": "z_atelier", "name": "L'atelier de Tonton", "rect": Rect2(-2.5, -2, 8.5, 14), "cost": 400,
		"sign": [Vector3(-2.85, 0, 7.6), -PI / 2],
		"desc": "L'établi de Tonton Roger, ses outils et sa vieille mobylette. Une belle salle avec vitrine."},
	{"id": "z_nord", "name": "Le coin des palettes", "rect": Rect2(-17, -11, 12, 9), "cost": 300,
		"desc": "Des palettes empilées jusqu'au plafond. Derrière, de la place pour un billard."},
	{"id": "z_centre", "name": "Le cimetière à cartons", "rect": Rect2(-5, -11, 11, 9), "cost": 600,
		"desc": "Mille cartons vides que personne n'a jamais ouverts. Bientôt ta salle de jeux ?"},
	{"id": "z_est", "name": "L'allée des bâches", "rect": Rect2(6, -11, 11, 9), "cost": 1000,
		"desc": "Des bâches, des bidons, et une odeur de garage. Assez grand pour un bowling."},
	{"id": "z_sudest", "name": "Le fond du hangar", "rect": Rect2(6, -2, 11, 13), "cost": 1600,
		"desc": "Tout le côté est, avec ses grandes vitres. De quoi doubler la surface du bar."},
]


## Ids from older saves, before the bar stopped being a tabac.
const RENAMED := {"vitrine": "etagere", "grattage": "jukebox"}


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
## New, from the "Le Bon Coup Pro" catalogue: always there, but dearer.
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
	return ITEMS.get(fix_id(id), {})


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
