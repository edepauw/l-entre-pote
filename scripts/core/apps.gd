class_name Apps
extends RefCounted

## The phone's AppStore: apps bought with the bar's money (Game.buy_app), saved with the
## game (Game.apps). The base apps (Matériel, Boissons…) are free and already there.
## "soon": in the store, not for sale yet.

const STORE := [
	{"id": "meteo", "name": "Météo du Zinc", "price": 25, "col": Color(0.2, 0.6, 0.95),
		"pitch": "Ce soir : 80 % de chances de soif.",
		"desc": "Prévoit l'affluence de ce soir et des deux suivants. Un soir de rush, on remplit le frigo ; un soir mort, on évite de racheter trois fûts pour rien."},
	{"id": "express", "name": "Coursier Express", "price": 45, "col": Color(0.9, 0.2, 0.25),
		"pitch": "Un scooter, un casque, aucune notion du code de la route.",
		"desc": "Tes commandes (Matériel, Boissons) arrivent en 30 minutes au lieu de demain 16 h, jusqu'à 23 h. 5 € le coursier, pourboire non compris (et non donné)."},
	{"id": "livret", "name": "Livret Pote", "price": 60, "col": Color(0.15, 0.55, 0.3),
		"pitch": "Ton argent travaille. Toi aussi, mais lui il se plaint pas.",
		"desc": "Chaque nuit, ton solde rapporte 1 % d'intérêts (30 € maximum par nuit). Plus tu gardes de trésorerie, plus ça tombe."},
	{"id": "alerte", "name": "Alerte Rupture", "price": 15, "col": Color(0.95, 0.55, 0.1),
		"pitch": "Comme ta mère, mais pour les fûts.",
		"desc": "Un SMS dès qu'un fût passe sous 6 demis, que le frigo n'a presque plus de canettes ou qu'il ne reste qu'un verre propre. Fini le « y'a plus de blonde » à 23 h."},
	{"id": "annuaire", "name": "Annuaire des Potes", "price": 35, "col": Color(0.45, 0.3, 0.75), "soon": true,
		"pitch": "Ils ont tous un CV. Certains l'ont même relu.",
		"desc": "Trouver des extras pour un soir de rush, payés à la nuit."},
	{"id": "pub", "name": "TikTac Pub", "price": 80, "col": Color(0.1, 0.1, 0.12), "soon": true,
		"pitch": "Une vidéo de ton zinc en musique. Viral garanti (ou pas).",
		"desc": "Une campagne de pub : plus de monde pendant trois soirs."},
	{"id": "happy", "name": "Happy Hour", "price": 30, "col": Color(0.95, 0.35, 0.65), "soon": true,
		"pitch": "Moins cher = plus de monde = plus de vaisselle.",
		"desc": "Lance une heure à prix cassés quand la salle est vide."},
	{"id": "repavis", "name": "Réponse Pro", "price": 40, "col": Color(0.3, 0.3, 0.35), "soon": true,
		"pitch": "« Merci pour votre retour, Kevin. Nous aussi on vous aime pas. »",
		"desc": "Répond poliment aux mauvais avis à ta place."},
]

## The courier's fee for each express delivery.
const EXPRESS_FEE := 5
## Last hour an express courier still rides (game minutes, 23 h).
const EXPRESS_UNTIL := 23.0 * 60.0
## How long an express delivery takes (game minutes).
const EXPRESS_DELAY := 30.0
const LIVRET_RATE := 0.01
const LIVRET_MAX := 30


static func get_app(id: String) -> Dictionary:
	for a in STORE:
		if a.id == id:
			return a
	return {}


## The day's affluence in words, for a multiplier around 1.
static func affluence_text(f: float) -> String:
	if f < 0.85:
		return "Calme plat"
	if f < 0.97:
		return "Tranquille"
	if f < 1.1:
		return "Normal"
	if f < 1.22:
		return "Ça va bouger"
	return "Gros rush"
