# Plan : nouveaux potes dans le vrai jeu, bières parodiques, gestion sérieuse

Plan seulement, aucun fichier du projet n'a été modifié. Tout ce qui suit vient de la lecture du code
(E:\tabac, Godot 4.7, GDScript). Les numéros de lignes sont ceux d'aujourd'hui.

Règle de ton (du patron) : **le monde est bête, la gestion est sérieuse**. Les potes, les t-shirts,
les bières, le pipi pixelisé et la physique d'ivrogne sont idiots ; les chiffres derrière (prix,
marges, stock, salaires, hygiène, licence, avis) sont vrais, lisibles, et chaque gag a une
conséquence comptable. Chaque section ci-dessous dit donc « ce que ça change côté gestion ».

---

## 0. Résumé en dix lignes

1. `Npc` garde son nom et son rôle de « fiche de la personne » (argent, satisfaction, actions [E],
   groupes `npc` / `holdable`), mais il n'est plus un `CharacterBody3D` avec un `Avatar` : il porte
   un `PoteBody` (le corps) et un `PoteMind` (le choix), et sa machine à états `match state`
   devient des `Activite`.
2. `ClientMind` reste **ce qu'il ressent** (besoins de `Catalog.NEEDS`, testé, lié à la satisfaction) ;
   `PoteMind` devient **ce qu'il décide** (choix par utilité, persistance, refus) et lit `ClientMind`
   au lieu de son propre dictionnaire `envies`.
3. Le chemin reste celui du navmesh (murs, zones, mobilier, mode construction) ; `PoteBody` marche
   de coin en coin avec son esquive. Les étages (mezzanine) sont le gros morceau incertain.
4. Le personnel = `Staff` avec un `PoteBody`, une tenue (t-shirt dédié + accessoire) et des
   `Activite` de métier ; planning et salaires à l'heure côté gestion.
5. Performance : le modèle fait **~56 000 triangles** (3,4 Mo) ; 40 clients = 2,2 M de triangles
   skinnés + ombres. Il faut des LOD de maillage avant tout le reste, puis des paliers de
   « vie » (modificateurs coupés au loin) et des plafonds de poupées de chiffon.
6. 10 bières parodiques + 1 soft, dans `Catalog.DRINKS` avec prix, coût, force, popularité par
   type de client ; logos dessinés en Python/PIL (`tools/logos/bieres.py`) ; logo sur le verre, le
   fût, les poignées de tireuse, l'ardoise et le téléphone.
7. Les robinets ne sont plus liés à une boisson : on branche n'importe quel fût sur n'importe quel
   bec (`Game.taps`), le stock de fûts devient un vrai stock (cave).
8. Pipi : activité `ActPisser`, pose procédurale, mosaïque façon Sims sur le bassin ; dehors ou
   contre un mur s'il n'y a pas de toilettes ou s'il est trop ivre : hygiène et réputation.
9. Section « Gestion sérieuse » : ce qui existe (caisse des machines, salaires, avis, marché
   d'occasion, travaux) et ce qu'on ajoute par petits pas (prix par bière, marge, pertes, planning,
   hygiène, licence, graphiques).
10. 22 étapes testables ; on ne supprime `avatar.gd`, `pote_life.gd`, `pote_gen.gd`, `ragdoll.gd`,
    `pote-kit.glb` qu'à la fin, quand `grep` ne trouve plus rien.

---

## 1. Inventaire : l'ancien système, et qui s'en sert

### 1.1 Les fichiers de l'ancien système

| Fichier | Rôle |
|---|---|
| `scripts/world/npc.gd` (1215 l.) | `Npc extends CharacterBody3D` : client, fauteur de troubles, base du personnel. `NavigationAgent3D`, états `arrive / choose / go / commande / use / wander / boire / defi / duel / servi / leave / trouble`, besoins, verre en main, ivresse, KO, expulsion, actions [E]. |
| `scripts/world/staff.gd` | `Staff extends Npc` : cherche un travail (`hold_action` des `holdable` + `dirty_glass`), y va, tient le geste `job.time * 1.35`, appelle `hold_done`. `JOBS` par rôle. |
| `scripts/world/avatar.gd` | `Avatar` : corps du kit Kenney (`PoteGen.build`), clips `idle/walk/sprint/sit/interact-*/holding-*/attack-melee-*/emote-*`. |
| `scripts/world/pote_life.gd` | `PoteLife` (SkeletonModifier3D) : bras pendants, respiration, clignement, bouche, gorgée. |
| `scripts/world/pote_gen.gd` | `PoteGen` : personnages aléatoires `rnd:<seed>`, `rnd_t:<seed>`, préréglages `pote-patron`, `pote-sophie`, `pote-serge`, `pote-gege`, `pote-bruno` (ce ne sont pas des fichiers .glb : des recettes sur `models/potes/pote-kit.glb`). |
| `scripts/world/ragdoll.gd` | `Ragdoll` : poupée de chiffon du squelette Kenney, pommes et étoiles, `LAYER_RAG = 8`. |
| `scripts/world/client_mind.gd` | `ClientMind` : besoins 0..100, `urgency / critical / full / shown / new_warning / score(item) / used(item) / drank / summary`. |

### 1.2 Qui appelle quoi (résultat du grep `Npc|Avatar|PoteLife|PoteGen|Ragdoll|ClientMind|Staff`)

| Appelant | Ce qu'il utilise | À faire |
|---|---|---|
| `world.gd` 448 `_spawn_day_things` | `Staff.new()`, `setup_staff`, `home`, `global_position` | garder l'API |
| `world.gd` 579-605 `client_count`, `_spawn_client` | `Npc.new()`, `setup(w, "rnd:…", nom, trouble)`, `role`, `thrown`, `is_trouble` | `model` devient une graine de look |
| `world.gd` 608 `_check_end_of_night` | `c.ragdoll.queue_free()` | passer par `Npc.remove()` |
| `world.gd` 1074 `mood_at` | `n.ko`, `n.thrown`, `n.hold_pos()` | garder |
| `world.gd` 1117-1180 `random_client`, `trouble_started`, `knocked_out`, `thrown_out`, `throw_bottle` | `flee()`, `_grumble`, `say`, `avatar.gesture("attack-melee-left")`, `_look`, `knock_out(push, by)` | réécrire avec `FightMoves` |
| `player.gd` 11, 46 | `Avatar` « pote-patron », ombre seule | voir 1.4 |
| `player.gd` 35, 148-201 | `Npc.LAYER_CHARS`, `Ragdoll.LAYER_RAG`, `c is Npc`, `n.ragdoll == parent` | couches et méta à refaire |
| `bar.gd` 271 `serve(i, client: Npc)` | `client.global_position`, `client.receive(info)` | le verre glisse jusqu'à sa place, il le prend |
| `placeable.gd` 377-423 | `n.state == "defi"`, `n.defi_machine`, `rival.duel_over`, `n.display_name`, `n.avatar.gesture("emote-yes")` | garder `state` lisible, geste de joie procédural |
| `hud.gd` 150 `start_minigame(p, rival: Npc)` | `defi_score`, `display_name`, `duel_started()` | garder |
| `phone.gd` 58, `phone_ui.gd` 838 | `PoteGen.PRESETS[…].colors` (main du patron, portraits Embauche) | déplacer ces couleurs dans `Catalog.STAFF` |
| `staff.gd` | `avatar.play("interact-right")` | geste procédural (`FightMoves.reach`) |
| `tests.gd` | `_serve_pint`, `_spawn`, `_potes` (Avatar, PoteGen, clip `sit`), `_besoins` (ClientMind), `_ragdoll` (`n.ragdoll.is_resting()`, squelette), `_trouble`, `_staff`, `_start`, `_salle`, `_night`, `_gallery`, `_machines`, `_jeux`, `_deco` | voir 9 |
| `README.md` | commande `characters.py`, liste des tests | mettre à jour à la fin |

### 1.3 Chaque comportement de l'ancien PNJ, et son équivalent

Légende : **Prêt** = existe dans le nouveau système ; **Brancher** = existe, à relier ;
**À faire** = à construire ; **Gros** = gros ou incertain.

| # | Comportement (ancien) | Où | Nouveau système | État | Ce que ça change côté gestion |
|---|---|---|---|---|---|
| 1 | Arriver de la rue, entrer par la porte, repartir | `_think` arrive/leave, `world.entry_point / exit_point` | `ActArriver`, `ActPartir` (nouvelles) ; hors du hangar le corps est en palier « loin » | À faire | compte des entrées par heure, taux de remplissage (graphique) |
| 2 | Marcher par le navmesh, se débloquer | `go_to`, `agent`, `_stuck` | `PoteBody.walk_to` en ligne droite + esquive + `keep_out` ; pas de murs | **Gros** (voir 3) | – |
| 3 | Choisir une attraction (score, distance, tendance, record, variété) | `_choose` | `PoteMind._pick` + candidats `Placeable` notés par `ClientMind.score` | Brancher | popularité par machine déjà lisible ; ajouter « utilisation par nuit » |
| 4 | Réserver une place, y aller, regarder l'écran | `Placeable.free_slot / reserve / slot_world / release` | `ActJouer(p: Placeable)` : même contrat que `SoireeComptoir.take_slot` | À faire | – |
| 5 | Jouer à une machine (clip Kenney `data.anim`) | `_start_use`, `avatar.play` | Poses procédurales par famille (voir 4.3) ; aucun clip autre que `idle` / `walk` | À faire, moyen | `use_done` : caisse de la machine, usure, pannes (inchangé) |
| 6 | S'asseoir (coin console `anim: sit`, canapé, tabouret) | clip `sit` | **Rien** : pas de pose assise, pas de clip | **Gros** | confort (avis « Confort »), durée de séjour |
| 7 | Commander au comptoir, bulle avec le verre voulu et la patience | `_order_drink`, `_show_order`, `NeedBubble.show_order` | `ActBoire` (attend un verre au comptoir) + bulle | Brancher | attente au comptoir = plainte « service », ventes perdues chiffrées |
| 8 | Être servi par le patron (verre en main, [E]) ou verre glissé sur le zinc | `hold_action` job `give`, `Bar.serve`, `receive` | `ActBoire` phase 2 : `glass_at(slot)` puis `moves.reach` et `PoteBody.take` | Brancher | prix du verre encaissé (voir 7), pourboire sur verre parfait |
| 9 | Être servi par Sophie | `serve()`, `Bar.staff_pour` | `ActServir` de Sophie pose une `Chope` à la place du client | À faire | un verre propre et 0,9 demi de fût en moins, comme aujourd'hui |
| 10 | Mauvaise boisson, verre léger, qui déborde | `receive`, `Catalog.SERVED_LINES` | garder tel quel dans `Npc.receive` | Brancher | qualité de service notée, pertes de mousse (stock) |
| 11 | Boire : verre dans la moufle, gorgées, niveau qui baisse | `_start_drinking … _place_glass` (250 lignes) | `PoteBody.take / _sips`, `FightMoves.held / sip`, `Chope` | **Prêt** (supprime 250 lignes) | – |
| 12 | Baver, gouttes, taches | `_dribble`, `Spill` | `BeerDrops` (un seul nuage pour la salle) | Prêt ; les gouttes ne salissent pas encore | bière renversée = flaques (`Mess`) à nettoyer, stock perdu compté |
| 13 | Aller boire à un mange-debout, près d'une table | `_drink_spot`, méta `standers` | `ActPoser` + `SoireeCausette` (tables hautes), `ActFlaner` | Brancher : les tables deviennent les `Placeable` `mange_debout`, `table` | la déco utile se mesure (occupation des tables) |
| 14 | Poser le verre vide (table, zinc, sol) | `DirtyGlass.put_down` | `PoteBody._done_with_glass` : posé aux pieds ou jeté par-dessus l'épaule | Brancher | verre sale à ramasser ; verre jeté = **verre cassé**, stock de verres en moins, bris à balayer |
| 15 | Ivresse (en verres : `TIPSY 0.8`, `SMASHED 3.0`, `FALL_AT 2.4`), démarche en zigzag, chute | `_stagger`, `fall_drunk` | `PoteBody.drunk` 0..1, `FloppyBody`, `Balance`, `RecoverySteps`, `LimpBody`, « ivre mort » à 100 % | Prêt, **échelle à unifier** | cœur de la gestion : plus ivre = plus de ventes, plus de casse (voir 7.4) |
| 16 | Besoins soif / ennui / vessie / faim, bulle, départ si jauge pleine | `_mind_tick`, `ClientMind`, `NeedBubble` | garder `ClientMind` ; `PoteMind` choisit | Brancher (voir 2) | plaintes par cause, déjà dans `Game.tonight.complaints` |
| 17 | Toilettes | item `toilettes` (`need_only`, `serves vessie 100`) | `ActPisser` (voir 6) | À faire | hygiène, plainte « wc_sale », pipi sauvage |
| 18 | Manger (distributeur de snacks) | item `distrib_snack` | `ActJouer` générique (pose « bouton ») puis sachet en main ? | À faire, petit | marge du snack, miettes |
| 19 | Regarder la déco en entrant, rester plus longtemps | `_look_around`, `world.beauty()` | à reprendre dans `ActArriver` | Brancher | lien déco → nombre de tournées (`max_visits`) |
| 20 | Satisfaction, réputation au départ, heureux / fâchés | `sat`, `_depart` | rester dans `Npc` | Brancher | inchangé, base des avis |
| 21 | Râler, pensées à voix haute (bouche qui bouge, pas de texte) | `say`, `_grumble`, `_think_aloud` | `PoteBody.say` affiche un `Label3D` ; `TalkMoves.talking` pour le geste | Décider : le vrai jeu n'écrit rien au-dessus des têtes (voir questions) | plaintes comptées |
| 22 | Défi au patron (pari, score à battre) | `_maybe_challenge`, `duel_started / duel_over` | `ActDefi` (fait signe : `TalkMoves` + bras levé) | À faire, petit | paris dans le relevé bancaire |
| 23 | Battre un record | `Placeable.client_try_record` | geste de joie procédural (bras levés de `DanceMoves` « raise ») | Petit | – |
| 24 | Fauteur de troubles : secouer une machine, lancer une bouteille, coup | `_start_trouble`, `_trouble_tick`, `world.throw_bottle` | `FightMoves.punch / kick / throw_it`, code de `bagarre.gd` (encore dans son bac à sable) | Brancher, moyen | bagarres = réputation, casse, clients qui fuient, sécurité utile |
| 25 | KO « dans les pommes », réveil au verre d'eau | `knock_out`, `wake_up`, job `wake` | `FloppyBody.hit` jusqu'à la chute, `LimpBody`, `PoteBody._get_up` | Brancher ; **le KO n'est plus instantané** : un coup peut juste faire tituber | nombre de KO, temps au sol (plainte « ko ») |
| 26 | Vengeur qui frappe le fauteur | `world.knocked_out` | `ActBagarre` courte | Brancher | – |
| 27 | Fuir une bagarre | `flee` | `ActPartir` avec `pace` plus haut | Petit | clients perdus chiffrés |
| 28 | Attraper (`grabbed`) puis sortir un fauteur (vol plané vers la porte) | `hold_begin`, `throw_out` | `LimpBody.create` avec une impulsion ; version sérieuse : Bruno le **porte** dehors | À faire ; porter = **Gros** | expulsions, temps d'intervention |
| 29 | Fiche du client quand on le regarde (`mind.summary(sat)`) | `hold_action` job `info` | garder, ajouter ivresse et ce qu'il a bu / payé | Brancher | lecture directe de la gestion dans la salle |
| 30 | Viser un client avec le réticule | `player._ray_hit`, couches 4 et 8 | `PoteBody.solid` est sur la couche **1** (= `Geo.LAYER_WORLD`) : il serait cuit dans le navmesh et bloquerait le patron | **À corriger** en premier | – |
| 31 | Fin de nuit : tout le monde disparaît | `_check_end_of_night` | `Npc.remove()` qui appelle `PoteBody.remove()` | Petit | – |
| 32 | Étages (`level()`, `Structure.LEVEL_H = 3.4`, escaliers) | navmesh | `PoteBody` fixe `position.y = 0` ; `StairFeet` existe dans `escalier.gd` seulement | **Gros** | – |
| 33 | Nouveau : danser, discuter en groupe, se poser | – | `ActDanser`, `ActDiscuter`, `ActPoser`, `SoireePiste`, `SoireeCausette` | Prêt, à poser sur des `Placeable` (jukebox, tapis de danse, boule à facettes, tables) | ambiance mesurée, la piste donne soif (ventes) |

### 1.4 L'avatar du patron

`player.gd` crée un `Avatar` « pote-patron » qui ne sert qu'à **son ombre**
(`SHADOW_CASTING_SETTING_SHADOWS_ONLY`) et `avatar.locomote(flat)`. Le téléphone lit la couleur de
peau de `PoteGen.PRESETS["pote-patron"]`. Proposition : un `PoteBody` réduit (modèle + clips
`idle`/`walk`, sans modificateurs, ombre seule) ; la couleur de peau va dans une constante de
`Catalog`. Petit, mais à ne pas oublier avant de supprimer `Avatar`.

---

## 2. Un seul esprit : que garder de `PoteMind` et de `ClientMind`

### Recommandation

**Garder les deux classes, avec des rôles nets, et supprimer le doublon (`PoteMind.envies`).**

- `ClientMind` (inchangé de nom, étendu) = **ce qu'il ressent**. Raisons :
  - c'est lui que la gestion lit : `Catalog.NEEDS` (jour d'apparition, `warn`, `crit`), pénalité de
    satisfaction plafonnée (`MAX_PENALTY`), `summary()` pour la fiche, `shown()` / `full()` pour la
    bulle, `score(item)` / `used(item)` pour les machines, `drank()` ;
  - il est pur (pas de nœud) et déjà testé (`tests.gd` `_besoins`, lignes 969-1060) ;
  - l'échelle 0..100 est celle des données du catalogue et des bulles.
- `PoteMind` (déplacé de `scripts/world/soiree/` vers `scripts/world/`) = **ce qu'il décide**.
  On garde tout son mécanisme, qui est ce que l'ancien `_choose` n'avait pas : `SATED`, `SWITCH`,
  `MIN_TIME`, `_refused` (ne pas réessayer tout de suite ce qui vient d'échouer), goûts personnels
  `gout`, une activité qui dit `done`, `answering()`, `also()`.
  Il perd `envies` et `RISE` : il lit `mind.value(n) / 100`.

### Les besoins après fusion (`Catalog.NEEDS`)

| id | Existant ? | Monte avec | Calmé par | Bulle | Fait partir ? |
|---|---|---|---|---|---|
| `soif` | oui | le temps, la danse (×2, `THIRSTY_DANCING`) | chaque gorgée (`PoteBody.gulped` → `SIP_QUENCH`) au lieu du `-70` d'un coup de `drank()` | oui | oui |
| `ennui` | oui | le temps, ×3 sans rien à faire | machines (`used`), danse et causette (un peu) | non | oui (plainte « attente ») |
| `vessie` | oui | le temps, **chaque gorgée** selon la bière (`DRINKS[x].vessie`) | `ActPisser` | oui | non : il se soulage où il peut (voir 6) |
| `faim` | oui | le temps, l'alcool un peu | snack | oui | oui |
| `bouger` | nouveau (`"envie": true`) | l'alcool (`SIP_MOVE`), la musique | piste de danse | non | non |
| `causer` | nouveau | le temps | groupe (`SoireeCausette`) | non | non |
| `repos` | nouveau | danse, marche, chutes, ivresse | table, canapé, tabouret | non | non |

Les trois nouveaux portent `"envie": true` : `ClientMind.tick` ne leur applique **pas** de pénalité
de satisfaction et ils ne font jamais partir. Ainsi `_besoins` reste vrai sans retouche de fond.

### Le choix

`PoteMind.scores()` renvoie non plus 5 clés fixes mais une liste de **candidats** :
`{activite, valeur}`. Valeur = urgence du besoin × goût × ce que la chose offre (`serves`, `fun`),
divisée par la distance (comme `_choose` aujourd'hui : `/(1 + d/12)`), × tendance
(`Game.trend_item()`), × `record_pull()`, ÷ variété. Les candidats viennent de :
`world.attractions()` (machines, comptoir, toilettes, snacks), la piste, les groupes, les tables,
« flâner », « partir » (quand `visits >= max_visits` ou que la jauge est pleine).

Honnêteté : c'est le réglage le plus délicat du chantier. Le bac à sable `soiree.gd` a déjà un
mode sans fenêtre (`--test=600`, rapport toutes les 30 s) : on l'étend pour imprimer aussi les
chiffres de gestion (verres vendus, plaintes) afin de régler sans regarder.

### Rythme de pensée

`Npc._mind_tick` est déjà à 1 Hz ; `PoteMind.CHOOSE` 0,8-1,4 s ; `PoteBody.THINK` 0,25-0,4 s.
Garder ces trois rythmes, décalés par individu (déjà fait par `randf`).

---

## 3. Se déplacer dans le vrai hangar

Aujourd'hui `PoteBody` : ligne droite vers `goal`, esquive (`_look_ahead`), coude à coude
(`ELBOW_ROOM`), `bounds` (un rectangle), `keep_out` (fonction), `position.y = 0`.
Le vrai jeu : murs posés par le joueur, zones fermées, mobilier, comptoir (interdit derrière :
`world.is_behind_bar`), mezzanines, navmesh recuit à chaque pose (`request_bake`).

### Proposition (par ordre de risque)

1. **Chemin par le navmesh, pas par un agent.** Dans `PoteBody`, nouvelle méthode
   `walk_path(to)` : `NavigationServer3D.map_get_path(map, position, to, true)` une fois (et de
   nouveau si le but bouge de plus de 0,5 m ou si le navmesh a été recuit), puis `walk_to` vers le
   coin suivant. L'esquive et le coude à coude restent. `bounds` et `keep_out` sont remplacés par
   « si je sors du navmesh de plus de 0,3 m, ramène-moi » (`map_get_closest_point`, une fois par
   `THINK`, pas par image). Pas de `NavigationAgent3D` par pote (40 agents avec évitement coûtent
   plus que nos 40 tests de coude).
2. **Couches de collision** (à faire avant tout essai dans le vrai jeu) :
   `PoteBody.solid.collision_layer = Npc.LAYER_CHARS` (4), jamais 1 (sinon cuit dans le navmesh car
   `PARSED_GEOMETRY_STATIC_COLLIDERS` + masque `LAYER_WORLD`, et le patron bute dedans) ;
   `Chope.release` : couche dédiée (16, « objets »), masque monde ; `LimpBody` a déjà `LAYER_RAG`
   (vérifier que c'est 8 comme `Ragdoll.LAYER_RAG`, sinon le réticule du patron ne le voit pas).
   `solid.set_meta("pote", id)` devient `set_meta("npc", self)` pour que `player._update_focus`
   retrouve le `Npc` (aujourd'hui il teste `c is Npc`).
3. **Tituber sans traverser les murs.** `Balance` déplace le corps (`bal.u`) sans regarder le
   décor. Ajouter un test de mur court (un rayon ou `map_get_closest_point`) : contre un mur,
   `bal.u` s'annule, et c'est drôle (il s'appuie). Petit.
4. **Étages : gros et incertain.** `Structure` permet escaliers et planchers d'étage (3,4 m).
   Il faut : `position.y` suivi sur le chemin (lissé comme dans `escalier.gd` : `BODY_FOLLOW`),
   `StairFeet` ajouté à `PoteBody` avec `ground = func(x, z)` fourni par `Structure` (à écrire :
   hauteur du sol en un point), `LimpBody` qui tombe dans l'escalier (existe dans le bac à sable),
   le coude à coude limité à ceux du même niveau (`absf(dy) < 0.6`, déjà dans `escalier.gd`).
   Proposition : **étape tardive** ; d'ici là les potes restent au rez-de-chaussée (`PoteMind`
   ignore les `Placeable` avec `level > 0`). Question au patron : y a-t-il des sauvegardes avec
   des machines à l'étage ?
5. **Vitesse.** `PoteBody.WALK = 1.0` m/s (réaliste) contre `Npc.speed` 2,0-2,6. Le hangar fait
   36 × 24 m : traverser prend 30 s au lieu de 14. Le rythme de la soirée (`use_time`,
   `SERVE_PATIENCE = 40`, intervalle d'arrivée) est réglé pour l'ancienne vitesse. Proposition :
   `pace` 1,5 dans le vrai jeu (le clip suit : `anim.speed_scale`), 2,2 dehors dans la rue, et
   revoir les durées. Côté gestion : la taille de la salle devient un vrai paramètre (temps de
   trajet = moins de tournées par client).

---

## 4. Les activités

Toutes héritent de `Activite` (`start / tick / stop / answering / also`, `nom`, `envie`, `done`).
`Activite.room: Soiree` devient `room: World` (ou une petite interface `Lieu` que `Soiree` et
`World` remplissent : `comptoir`, `piste`, `causette`, `random_spot`). Ajouter `etat: String`
pour que `Npc.state` (lu par `placeable.challenger()`, `hold_action`, les tests) reste lisible :
`ActBoire.etat = "commande"`, `ActDefi.etat = "defi"`, etc.

### 4.1 Clients

| Activité | Base | Détail |
|---|---|---|
| `ActArriver` | nouvelle | de la rue à `world.entry_point()`, puis `_look_around` (beauté → `max_visits`). |
| `ActBoire` | existe | `room.comptoir` devient `Bar` : `Bar` reçoit les 6 fonctions que `ActBoire` appelle sur `SoireeComptoir` (`take_slot`, `stand_point`, `facing`, `glass_at`, `take_glass`, `free_slot`), posées sur les places du `Placeable` comptoir (`slot_defs`, 3 places). Entre « arrivé » et « verre posé » : commande (`_order_drink`, bulle `show_order`, patience). Abandon après `SERVE_PATIENCE` au lieu de `GIVE_UP = 25`. |
| boire le verre | `PoteBody._sips` | pas une activité : il sirote pendant `ActFlaner / ActPoser / ActDiscuter / ActDanser`. Plus de « état boire » : `_drink_tick` et ses 250 lignes disparaissent. |
| `ActJouer(p)` | nouvelle | réserve la place, y va (`slot_world(i)[0]`), se tourne (`[1]`), pose selon `data.pose`, dure `use_time`, puis `_finish_use` (inchangé : `use_done`, `mind.used`, record, saleté). |
| `ActPisser` | nouvelle | voir 6. |
| `ActManger` | `ActJouer` + sachet | optionnel : un objet en main (`moves.held`) grignoté avec `moves.sip`. |
| `ActDanser` | existe | `SoireePiste` créé par un `Placeable` : le tapis de danse `danse`, ou une zone autour du `jukebox` / de la `boule`. Le tempo vient du juke-box. |
| `ActDiscuter`, `ActPoser` | existent | `SoireeCausette.tables` = les `Placeable` `mange_debout` (2 places, `standing`), `table` ; `zone` = le navmesh ; `blocked` = piste + derrière le bar. Remplace `_drink_spot` et la méta `standers`. |
| `ActFlaner` | existe | `room.random_spot` = `world.wander_point`. |
| `ActDefi` | nouvelle | reprend `_maybe_challenge` ; fait signe au patron (`talk.look_at` = le patron, bras levé). |
| `ActPartir` | nouvelle | `world.exit_point()`, puis `_depart()` (réputation, heureux / fâché). `flee()` = la même, plus vite. |
| `ActBagarre` | depuis `bagarre.gd` | fauteur de troubles : cible (`world.random_client`), s'approche, `moves.punch / kick / throw_it`, ou secoue une machine (`add_wear`). Remplace `_trouble_tick` et `world.throw_bottle` (la bouteille devient un vrai objet lancé, comme dans le bac à sable). |

### 4.2 KO, chute, expulsion (dans `Npc`, pas des activités)

- `Npc.ko` devient un accesseur : `body.down`. `Npc.ragdoll` → `body._doll` (rendre public :
  `PoteBody.doll`). `hold_pos()` = bassin de la poupée (`doll.bodies["Hips"]`) à la place de
  `ragdoll.center()`.
- `knock_out(push, by)` = `body.flop.hit(point, impulsion)` assez fort pour tomber, ou appel
  direct `body.flop.fall()` quand le jeu **veut** un KO (test `_ragdoll`). Les compteurs
  (`Game.tonight.fights`, réputation −1,5, `world.knocked_out`) se branchent sur le signal
  `PoteBody.fell` avec la cause (coup / ivresse), pour ne plus compter une simple glissade comme
  une bagarre.
- Réveil au verre d'eau (job `wake`) : `PoteBody` a `_down_t` ; ajouter `wake()` qui le met à 0.
  Ivre mort (`out_cold`) : le verre d'eau le réveille mais il reste à `OUT_AT - SLEPT_OFF`.
- `throw_out()` : version 1, la même blague qu'aujourd'hui (impulsion vers `world.door_point()`
  sur le `LimpBody`). Version 2 (plus tard) : Bruno le traîne par le col. Porter un corps mou =
  contrainte physique entre deux squelettes : incertain, à garder pour la fin.
- `PoteBody._get_up` **réinstancie le modèle** à chaque relevé (`_build_model`) : 7 modificateurs
  + matériau. À 40 clients ivres c'est un à-coup possible : à mesurer, sinon garder l'instance et
  seulement réinitialiser le squelette.

### 4.3 Poses de machines (aucun clip, tout procédural)

Le catalogue a 9 valeurs d'`anim` Kenney. On les remplace par `data.pose`, servi par un nouveau
modificateur `UseMoves` (même famille que `TalkMoves`, placé avant `RecoverySteps`) ou par
`FightMoves.reach / reach_at` (déjà là : viser un point avec la main).

| `pose` | Machines | Comment |
|---|---|---|
| `deux_mains` | billard (penché), baby-foot, flipper, borne, air hockey | deux `reach_at` sur des points de la machine (à ajouter à `slot_defs` : `mains`), dos penché, petites secousses |
| `bouton` | juke-box, distributeurs, pince | une main tendue, appuis |
| `frappe` | machine à coup de poing | `moves.punch(side, cible)` : existe |
| `lancer` | fléchettes, basket, bowling | `moves.throw_it()` : existe |
| `danse` | tapis de danse | `dancing = true` : existe |
| `assis` | coin console, canapé, tabouret | **à faire** : bassin descendu à la hauteur du siège, cuisses à l'horizontale (IK des jambes comme `DanceMoves`), `FloppyBody` garde le dos mou. Sans clip `sit` c'est le plus risqué visuellement ; solution de repli : ajouter un clip `assis` dans `base_anims.py`. |
| `debout` | toilettes (remplacé par `ActPisser`) | – |

Version 1 acceptable : `deux_mains`, `bouton`, `frappe`, `lancer`, `danse` ; `assis` = debout
derrière le canapé en attendant.

### 4.4 Paroles

`PoteBody.say` écrit un `Label3D` ; l'ancien jeu a choisi de ne **rien écrire au-dessus des têtes**
(`Npc.say` ne fait que bouger la bouche). Proposition : `Npc.say` appelle `body.talk.talking`
pendant la durée (gestes des mains + sourcils de `PoteEyes`), et garde le `Label3D` seulement en
mode debug (`_label` « 37 % · au bar » aussi). La bulle de besoin `NeedBubble` reste, à 2,25 m
(le nouveau corps mesure environ la même taille : `SCALE 2.1`, capsule 1,8 m).

---

## 5. Le personnel avec `PoteBody`

`Staff extends Npc` reste ; son `_think` (idle / go / work) devient trois activités :
`ActPoste` (rentrer à `home`), `ActAllerAuTravail`, `ActTravailler` (geste `moves.reach_at` vers
`_target_pos()` pendant `job.time * 1.35`, puis `hold_done`). `_find_job` ne change pas (il lit
`hold_action` de tout ce qui est `holdable` / `dirty_glass`). Le personnel ne boit pas
(`drunk = 0`, `may_sip = false`), ne tombe pas tout seul (`SWAY_CHANCE` nul), mais peut être
bousculé (Bruno encaisse : `FloppyBody` avec une masse plus forte).

### Tenues

Le modèle n'a qu'un corps : `base_peau`, `bottom__pants`, `top_patron` (matériau `tshirt`), `yeux`.
La différence se fait donc par : texture du haut, teinte du pantalon et de la peau (matériaux
dupliqués, 4 personnes seulement), échelle, et un accessoire sur un os (`BoneAttachment3D`).
Les hauts passent par le pipeline existant (`tshirt_patron.py` → dessin 2048 × 1024 →
`tshirt_appliquer.py <dessin> <nom>`), rangés dans `models/potes/tenues/` (pas dans `tshirts/`,
sinon les clients les tirent au sort : `PoteBody` lit tout le dossier).

| Qui | Haut (dessiné sur le patron) | Autre | Accessoire | Métiers (`Staff.JOBS`) |
|---|---|---|---|---|
| Sophie, serveuse (`caisse`) | polo noir « L'ENTRE-POTES » + **tablier bordeaux dessiné** sur le devant, cordon dans le dos | pantalon noir | plateau ou torchon à la ceinture | `serve`, `cash` ; nouveau : `debarrasser` (ramener les verres au bar quand Serge n'est pas là ?) |
| Serge, ménage (`menage`) | blouse bleue de travail, « SERGE » brodé | pantalon gris | serpillière ou seau en main (`moves.held`) | `clean`, `glass`, `repair` (toilettes : `upkeep: "menage"`) |
| Gérard, maintenance (`maintenance`) | bleu de chauffe gris, poche avec tournevis dessinés, tache de graisse | pantalon bleu | caisse à outils en main | `repair` |
| Bruno, sécurité (`securite`) | t-shirt noir moulant « SÉCURITÉ » devant et dos (variante idiote : « SÉCU-RIT-PAS ») | échelle 1,10, pantalon noir | oreillette, lunettes noires (petit maillage sur l'os `Head`) | `trouble`, `wake` ; nouveau : `videur` (refuser l'entrée, voir 7.6) |

`Catalog.STAFF[x].model` (« pote-sophie »…) devient `tenue`, plus `peau`, `pantalon`, `echelle`,
et les couleurs du portrait de l'appli Embauche (aujourd'hui lues dans `PoteGen.PRESETS`,
`phone_ui.gd` 838).

Sophie aujourd'hui « tire hors champ » (`Bar.staff_pour`). Version 1 : pareil, mais elle va
derrière le bar (il faut un point « barman » par comptoir : `-Z` local) et pose une `Chope` à la
place du client. Version 2 : elle tire vraiment (le levier bouge, 3 s par verre) : c'est ce qui
rend son débit mesurable côté gestion.

### Côté gestion (personnel)

Existant : salaire fixe par nuit (`Game.salaries()`), embauche qui arrive le lendemain.
À approfondir (voir 8) : salaire **à l'heure** et **planning** par créneau (16-20 h, 20-23 h,
23-2 h), débit mesuré (verres servis, m² nettoyés, réparations, expulsions par nuit), fatigue
simple (au-delà de 8 h : plus lent), pourboires partagés.

---

## 6. Le pipi pixelisé (façon Sims)

Rien à cacher (le modèle est habillé) : c'est justement la blague.

### 6.1 Où et quand (`ActPisser`, besoin `vessie`)

`PoteMind` propose `ActPisser` quand `mind.urgency("vessie") > 0`. Elle choisit la cible :

1. des **toilettes** libres et en état (`Placeable` `toilettes`, 1 place) : y va, se tourne vers la
   cuvette (`slot_world(i)[1]`) ;
2. sinon, si `mind.critical("vessie")` ou `body.drunk > 0.75` : **n'importe où de discret** :
   le point de mur le plus proche (bord du navmesh : `map_get_closest_point` puis recul),
   une plante (`plante`, `palmier` : priorité, c'est plus drôle), un coin, ou dehors contre la
   façade ; ivre mort : sur place, voire couché ;
3. sinon il se retient (la jauge monte, bulle).

Aujourd'hui un client sans toilettes **s'en va** avec une plainte (`_mind_tick`, jauge pleine).
Nouveau : il ne part plus pour ça, il se soulage, et c'est le bar qui paie (voir 6.4). Le départ
reste possible pour un client sobre et « bien élevé » (trait de caractère, voir 7.3).

### 6.2 La pose (procédurale)

Dans `UseMoves` (ou une fonction de `FightMoves`, qui sait déjà viser une main vers un point) :

- debout face à la cuvette / au mur, à 0,35 m, pieds un peu écartés (IK des jambes de
  `DanceMoves`), bassin légèrement en avant, dos un peu cambré, tête baissée, puis relevée
  (soulagement, yeux mi-clos : `PoteEyes.shut` à moitié) ;
- les deux mains devant le bassin : `reach_at = os Hips + avant × 0,18 − 0,05 en hauteur` ;
  avec un verre en main, une seule main (l'autre tient la chope et il peut siroter) ;
- ivre : `FloppyBody` le fait osciller, la main libre s'appuie au mur (`reach_at` sur le mur) ;
- durée 5-9 s (plus longue selon la jauge), petite secousse à la fin (deux coups de bassin),
  puis il repart (sans se laver les mains : pas de lavabo dans le jeu ; idée de gestion plus bas).
- Le jet : un `MeshInstance3D` cylindre fin comme `PoteBody._stream`, du bassin vers la cuvette /
  le pied du mur, teinte jaune ; gouttes par `BeerDrops` (même nuage, couleur par goutte à
  ajouter, ou second nuage jaune).

### 6.3 La mosaïque

Un petit quad qui suit le bassin, avec un shader qui pixelise **ce qu'il y a derrière lui**.

- Nœud : `MeshInstance3D` (QuadMesh 0,34 × 0,30 m), enfant d'un `BoneAttachment3D` sur `Hips`,
  décalé de 0,12 m vers l'avant, **face caméra** (billboard dans le vertex shader), visible
  seulement pendant la pose de `ActPisser` (apparition 0,15 s avant que les mains arrivent,
  disparition après la secousse). Un seul par pote, créé à la demande, rendu au pool ensuite.
- Shader spatial, `render_mode unshaded, depth_test_disabled, cull_disabled` ;
  `uniform sampler2D ecran : hint_screen_texture, filter_nearest;` ; grille en espace écran :

  ```glsl
  vec2 pas = taille_bloc / VIEWPORT_SIZE;          // p. ex. 14 px
  vec2 uv = (floor(SCREEN_UV / pas) + 0.5) * pas;
  ALBEDO = texture(ecran, uv).rgb;
  ```

  Les blocs sont alignés sur l'écran et « nagent » quand le corps bouge : c'est l'effet Sims.
  Le quad étant en avant du bassin et sans test de profondeur, il couvre aussi les mains.
- `taille_bloc` suit la distance (blocs de taille constante **dans le monde**, environ 4 cm), pour
  que la mosaïque reste lisible de loin et pas ridicule de près (ou si : à régler à l'œil).
- Coût : la texture d'écran est copiée une fois par image dès qu'un matériau la lit, quel que soit
  le nombre de quads : coût fixe, faible. Limites connues : les objets transparents (verres)
  derrière le quad n'apparaissent pas dans la texture d'écran ; le quad lui-même est dans la passe
  transparente (ordre de tri avec le verre en main : `render_priority` haut).
- Vue du patron à la première personne : rien de spécial, même quad.
- Couché ivre mort qui se fait dessus : le quad suit l'os `Hips` de la poupée (le squelette suit
  les corps rigides), même code.
- Vérification : scène bac à sable `scenes/pipi.tscn` (comme les autres), une cuvette, un mur, une
  plante, `--ivresse=`, `--shots=`.

### 6.4 Ce que ça change côté gestion

| Fait | Conséquence chiffrée |
|---|---|
| Pipi aux toilettes | usure / saleté de la cuvette (`wear: 6.0`, déjà), `wc_sale` au-delà de 70 ; papier / produit = petite dépense d'entretien par usage |
| File d'attente aux toilettes | temps d'attente moyen affiché ; au-delà de 60 s, risque de pipi sauvage |
| Pipi contre un mur / dans une plante / dehors | `Mess` « flaque_pipi » (nouvelle entrée de `Catalog.MESS`, plus longue à nettoyer, `time: 2.0`), **hygiène** −X (nouvel indicateur, voir 8), `mood_at` −, les clients proches râlent (`GRUMBLE_LINES["pipi"]`), plante qui meurt au bout de N fois (déco perdue) |
| Pipi dehors sur la façade | plainte de voisinage (compteur → amende, licence, voir 8) |
| Ratio toilettes / clients | conseil chiffré dans le téléphone : « 1 cuvette pour 15 clients ; hier : 1 pour 31 » |

---

## 7. Les bières parodiques

### 7.1 La carte proposée (10 bières + 1 soft)

Même humour que les t-shirts (« Adi-ass », « The North Fuck », « Lacock », « PUMBA »,
« Cum-White », « DICK »). On imite l'allure (couleurs, formes, typographie), on ne copie jamais un
logo ni une police d'origine : tout est redessiné.

Colonnes de jeu : **fût** = prix d'achat du fût de 30 demis ; **demi** = prix de vente conseillé ;
**force** = ivresse par verre (échelle `PoteBody.drunk`, 1,0 = ivre mort ; aujourd'hui
`GLASS_DRUNK = 0.12` pour toutes) ; **niv.** = niveau de réputation pour la commander.

| id | Nom parodique | Parodie de | Logo / étiquette à imiter | Bière, mousse | fût | demi | force | niv. | Rôle et effet |
|---|---|---|---|---|---|---|---|---|---|
| `kro` | **Kronenbourre** | Kronenbourg | écusson damier rouge et blanc, bandeau rouge, capitales blanches à empattements, « depuis 1664 » → « bourré depuis 16 h 04 » | blonde claire, mousse fine | 45 € | 3 € | 0,11 | 0 | la bière de base, marge correcte, tout le monde en prend (remplace `blonde`) |
| `carl` | **Carlsberk** | Carlsberg | fond vert bouteille, écriture blanche liée avec la feuille de houblon et la couronne ; slogan « Probablement la pire bière du monde » | blonde pâle, peu de mousse | 32 € | 2 € | 0,09 | 0 | premier prix : grosse marge en %, satisfaction −, attire les fauchés ; trop de Carlsberk = avis « Service » qui baisse |
| `hein` | **Heinekon** | Heineken | étiquette ovale verte, bandeau noir, étoile rouge, minuscules blanches avec les « e » qui sourient (ici qui louchent) | blonde dorée, col de mousse 2 doigts | 55 € | 3,5 € | 0,12 | 1 | la valeur sûre des jeunes ; donne envie de danser un peu |
| `seize` | **1669** | 1664 | bleu nuit, chiffres blancs élancés, liseré rouge et or, « Seize Cent Soixante-Neuf » | blonde, mousse crémeuse | 60 € | 4 € | 0,12 | 1 | la « premium » française : satisfaction +, habitués |
| `stella` | **Stella Partouze** | Stella Artois | cartouche blanc bordé rouge et or, cor de chasse (devenu autre chose), capitales rouges à empattements, étoile | blonde brillante, mousse dense | 68 € | 4,5 € | 0,13 | 2 | verre à pied dans la vraie vie ; ici : envie de causer + (les groupes se forment), pourboires + |
| `corn` | **Cornard Extra** | Corona Extra | étiquette blanche, lettres gothiques bleu marine, couronne jaune (avec deux cornes), griffons ; rondelle de citron sur le verre | jaune très pâle, presque pas de mousse | 62 € | 4,5 € | 0,10 | 2 | légère : on en boit plus (soif calmée moins longtemps = plus de tournées), vessie + ; star de l'été (tendance de la semaine) |
| `bit` | **Bitweiser** | Budweiser | nœud papillon rouge, écriture blanche liée, « The King of Bites » | blonde claire, mousse blanche | 50 € | 3,5 € | 0,11 | 2 | bière des joueurs : ennui − pendant les machines, se vend près du billard |
| `desp` | **Désespérados** | Desperados | vert, rouge et jaune, lettrage western à ombre, soleil ; « goût téquila et regrets » | dorée, mousse légère | 75 € | 5 € | 0,15 | 3 | **bouger** ++ (remplit la piste), mais bagarres + : les fauteurs de troubles en raffolent |
| `leche` | **Lèche Blonde** | Leffe | vitrail d'abbaye rouge et or, gothique crème, clocher (penché) | ambrée dorée, grosse mousse ivoire | 85 € | 5,5 € | 0,17 | 4 | bière d'abbaye : clients plus âgés, restent longtemps (repos), montent vite (remplace `ambree`) |
| `guin` | **Guignasse** | Guinness | noir, harpe dorée (cordes molles), capitales crème à empattements, « Good things come to those who wét » | noire, mousse beige épaisse | 90 € | 6 € | 0,13 | 5 | **tirage lent** (`FILL_SPEED` × 0,6, deux temps) : plus dur à servir, pourboire double sur le parfait ; calme la faim (−20) |
| `ducul` | **Ducul** | Duvel | fond blanc, gothique rouge, liseré rouge ; verre tulipe | blonde forte, mousse énorme (ligne de remplissage plus basse) | 110 € | 7 € | 0,24 | 6 | la tueuse : marge maximale, ivre mort en 4 verres ; ventes ++ puis KO, chutes, ménage ; à surveiller |
| `schwep` | **Schwepètes** | Schweppes | étiquette jaune, écriture noire penchée, bulles | limonade claire, pas de mousse | 25 € | 2,5 € | 0 | 0 | le soft (remplace `limonade`) : capitaines de soirée, dessoûle un peu (`drunk` −) : outil de gestion du risque |

En réserve si on en veut plus : **Chiasse Bleue** (Chimay bleue : écusson, bleu roi ; vessie ×2,
toilettes obligatoires), **Hoegourdin** (Hoegaarden : hexagone bleu et blanc, blanche trouble),
**Grimpergen** (Grimbergen : phénix, noir et or), **Pélfoirte** (Pelforth : pélican, rouge et or).

Sur 3 becs on ne sert que 3 boissons à la fois : **choisir sa carte devient une décision de
gestion** (voir 7.5 et 8).

### 7.2 Fabriquer les logos

Même style de pipeline que les t-shirts (Python + PIL, pas de dessin à la main obligatoire) :

- `tools/logos/bieres.py` : une fonction par bière (`ImageDraw` : ovales, bandeaux, étoiles,
  écussons ; textes avec `ImageFont.truetype`). Les scripts actuels utilisent des polices Windows
  (`swgothe.ttf`, `georgiab.ttf`) : pour les bières, mettre 4-5 polices **libres** dans
  `tools/logos/polices/` (gothique, script lié, western, empattements gras, chiffres élancés) pour
  que le résultat ne dépende pas de la machine.
- Sorties dans `models/bar/bieres/` :
  - `<id>_logo.png` 512 × 512 RGBA, fond transparent (verre, poignée, téléphone, bulle) ;
  - `<id>_bande.png` 1024 × 256, bande qui fait le tour du fût (logo répété 2 fois, couleur de
    marque) ;
  - `<id>_plaque.png` 256 × 384 pour l'ardoise / l'étagère (optionnel) ;
  - `planche.png` : toutes les bières sur une seule image, pour vérifier d'un coup d'œil
    (comme `tshirt_guides.png`).
- Les dessins les plus fins (harpe, cor, vitrail) peuvent être retouchés à la main ensuite : le
  script ne réécrit pas un fichier marqué « retouché » (ou on garde les sources dans
  `tools/logos/sources/`).
- Mêmes logos réutilisables en **t-shirts** (`tshirt_appliquer.py`) : des clients en t-shirt
  « Kronenbourre », gratuit.

### 7.3 Poser les logos

| Support | Aujourd'hui | Changement |
|---|---|---|
| **Verre du jeu** `glass.gd` (`Glass`) | cylindres `CylinderMesh`, liquide teinté par `set_drink` | ajouter `_logo: MeshInstance3D` : une **bande courbe** (ArrayMesh, arc de 100°, 8 segments, rayon du verre + 1 mm, à mi-hauteur, UV 0..1), matériau alpha avec `<id>_logo.png`, un matériau par bière en cache statique (comme `PoteBody._shirt_mats`). En vue « main du patron » (`overlay`) : `no_depth_test` et `render_priority` 4 comme le bord. `set_drink("")` cache le logo (verre propre du tapis : pas de marque ; c'est en tirant que la marque « apparaît », comme un verre sérigraphié choisi par le barman). `set_dirty()` garde le logo : on voit ce qui a été bu sur les tables. Pas de `Decal` : il baverait sur les doigts et coûte cher à 40 verres. |
| **Chope** `soiree/chope.gd` | matériaux partagés `_glass_mat`, `beer_mat` (une seule couleur de bière) | `Chope.make(parent, drink)` : liquide = matériau par bière (cache), même bande courbe de logo, mousse (petit cylindre crème, absente aujourd'hui). `PoteBody._stream.material_override` prend le matériau de la bière du verre. `BeerDrops` : une couleur par goutte (MultiMesh `use_colors`) ou on garde l'ambre (acceptable). |
| **Bulle de commande** `need_bubble.gd` `show_order(col, foam, patience)` | petit verre teinté | ajouter le logo en `Sprite3D` à côté du verre : avec 3 blondes de même couleur au robinet, la couleur ne suffit plus à savoir ce qu'il veut. **Indispensable au jeu.** |
| **Fût** `models/bar/fut.glb` (`bar_props.py` `fut()`) | cylindre acier + matériau `bande` teinté par `Bar._tint_keg` et `parcel.gd` | dans `bar_props.py` : donner à la bande des UV qui font le tour (0..1 en U) ; `Bar._tint_keg` et `Parcel` posent `<id>_bande.png` en `albedo_texture` sur le matériau `bande` (override de surface, comme aujourd'hui). Même fonction pour le fût porté (`player._update_carry_view`) et le colis. |
| **Poignées de tireuse** (`comptoir.glb`, nœuds `levier0..2`, boules rouge / bleu / jaune) | couleur fixe par bec | un petit médaillon (quad double face 6 × 8 cm) enfant de chaque `levier%d`, texture `<id>_logo.png` de la bière branchée ; mis à jour dans `Bar.refresh()`. Bec sans fût : médaillon vide. |
| **Ardoise** (le « chalkboard menu » de `world._dressing`) | décor | la carte du soir : logos + prix, lue par les clients (voir 8) ; mise à jour quand on change un fût ou un prix. |
| **Étagère** `etagere_bar.glb` et **enseigne** | bouteilles stylisées, néon « BAR » | plus tard : plaques émaillées des marques au mur (déco achetable par bière, ambiance + et popularité de la marque +). |
| **Téléphone** `phone_ui.gd` `_brass()` (appli Boissons), `_draw_kegs_widget` | liste codée en dur `["fut_blonde", "fut_ambree", "fut_limonade", "verres"]`, couleur du liquide | boucle sur `Catalog.DRINKS`, logo, niveau requis, coût par demi, marge. |

### 7.4 `Catalog.DRINKS`, les fûts, les becs

Aujourd'hui : 3 boissons, chacune clouée à un bec (`DRINKS[x].tap`, `Bar.drink_of(i)`),
`Game.kegs = {boisson: demis restants, -1 = pas de fût}`, un fût acheté va droit sous son bec,
et **le verre n'a pas de prix** : `receive()` appelle `target.use_done(1.0)` qui ajoute
`data.earn` (= 3) à la caisse du comptoir, quelle que soit la boisson.

À changer :

1. `Catalog.DRINKS[id]` : `name` (« une Kronenbourre »), `marque`, `logo`, `color`, `foam`
   (0..1 : hauteur), `foam_color`, `alcool: bool` (gardé pour compatibilité), `force`,
   `prix` (demi, conseillé), `cout_fut`, `level`, `tirage` (vitesse × ), `soif`, `vessie`,
   `bouger`, `faim`, `sat` (bonus de satisfaction), `public` (poids par type de client),
   `asks` (phrases : « Une Kro ! », « Une Guignasse, et prends ton temps ! »).
   `Catalog.DRINK_NEEDS` disparaît (fusionné). Suppression de `tap`.
2. Les articles `fut_<id>` de `Catalog.ITEMS` sont **générés** à partir de `DRINKS`
   (`{"kind": "boisson", "drink": id, "price": cout_fut, "level": level}`) au lieu d'être écrits
   à la main ; `Catalog.RENAMED` reçoit `fut_blonde → fut_kro`, `fut_ambree → fut_leche`,
   `fut_limonade → fut_schwep`.
3. `Game.taps := [{"drink": "", "left": -1.0}, …]` (3 entrées) remplace `Game.kegs`.
   `Bar.drink_of(i)`, `keg_left`, `available`, `_drain`, `point_action` (« ce fût va sous le
   robinet de … » disparaît : n'importe quel fût sur n'importe quel bec libre), `refresh`,
   `staff_pour`, `ready_glass` : à passer par bec. Migration de sauvegarde dans `Game.load_game`
   (`kegs.blonde` → bec 2 `kro`, etc.).
4. `Game.cave := {id: nombre de fûts pleins}` + fût entamé débranché (on peut débrancher un fût
   non vide : `{"kind": "fut", "drink", "left"}`) : un vrai stock. Aujourd'hui le fût livré est un
   colis que le patron porte : garder le geste, mais le colis déballé peut aller en cave
   (un `Placeable` « rack à fûts », ou simplement posé par terre derrière le bar).
5. Le client commande ce qu'il **veut** (`public`, prix affiché, niveau du bar), pas un tirage
   uniforme sur `DRINKS.keys()` comme `_order_drink` aujourd'hui (avec 11 boissons et 3 becs il
   demanderait 8 fois sur 11 une bière absente). Règle : il regarde l'ardoise ; il prend sa
   préférée parmi les becs en service ; sinon une proche (même famille) avec un petit malus ; la
   demande non servie est **comptée** (« 14 demandes de Guignasse hier, pas à la carte ») : c'est
   l'information de gestion qui guide les achats.
6. Ivresse : une seule échelle, celle de `PoteBody` (0..1, 1 = ivre mort). `Npc.drunk`
   (en verres), `TIPSY`, `SMASHED`, `FALL_AT`, `SOBER_RATE` disparaissent ; `tipsy()` = `body.drunk`.
   `PoteBody._sips` : `drunk += gulp * DRINKS[verre.drink].force` (au lieu de `GLASS_DRUNK`).
   `PoteBody.SOBER = 0.0002 /s` est très lent (réglé pour une soirée de 10 min en bac à sable) :
   à régler sur la nuit du jeu (10 h en 8 min).
7. `Chope` et `Glass` : deux classes de verre. Recommandation : **les garder toutes les deux pour
   l'instant**. `Glass` = côté patron (tapis, sous le bec, trait blanc, vue en main, verre sale) ;
   `Chope` = dans la main d'un pote (corps rigide). Passage de l'un à l'autre : au service
   (`Bar.serve` fait glisser le `Glass`, puis crée une `Chope` même boisson, même remplissage, à la
   place du client), et à la fin (`PoteBody.dropped` → si le verre est posé : `DirtyGlass.put_down`
   sur la surface la plus proche, comme avant ; s'il est jeté ou tombe de haut : il **casse**,
   `Mess` « bris », `Game.glasses_total -= 1`). Les deux n'ont pas la même taille
   (`Glass` 17 cm × 1,4 ; `Chope` 25 cm) : aligner sur une seule taille à l'écran. Fusion des deux
   classes : plus tard, pas nécessaire.

### 7.5 Ce que chaque bière change côté gestion

- **Prix libre par bière** (réglé dans le téléphone) autour du prix conseillé : élasticité simple
  (au-dessus du conseillé : moins de commandes et satisfaction − ; en dessous : plus de monde,
  marge −). Le client paie `prix` dans la caisse du comptoir (plus `earn: 3`).
- **Coût par demi** = `cout_fut / 30` ; **marge** affichée par bière et par nuit.
- **Pertes** : trop-plein au tirage (déjà une flaque : `Bar.pour`, `spilled`) = demis perdus
  comptés ; mousse (Ducul, Guignasse) ; purge au branchement (1 demi) ; fût entamé qui **s'évente**
  (au-delà de N jours branché : qualité −, satisfaction −) ; verres renversés par les ivrognes
  (`PoteBody._fall` : `g.fill * 0.5` part en gouttes) = « bière vendue mais bue à moitié » : pas
  une perte de stock, mais une flaque et un client qui recommande plus tôt.
- **Force** → ivresse → (voir 8.3) ventes, puis chutes, bagarres, ménage, KO, pipi sauvage.
- **Popularité par type de client** (`public`) : voir ci-dessous.
- **Tendance de la semaine** (`Game.trend`, existe pour les machines) étendue aux bières.

Types de clients (nouveau, léger : un champ `profil` tiré à l'arrivée, qui règle `gout`,
`public`, budget, tenue à l'alcool) : `habitué`, `jeune`, `joueur`, `ancien`, `fêtard`, `fauché`,
`capitaine de soirée` (ne boit que du soft), et le fauteur de troubles existant. Les t-shirts
peuvent suivre le profil (filtre par profil au lieu du tirage uniforme de `PoteBody.create`) :
on reconnaît les gens à leur look, comme le veut déjà `Avatar` (« No name over the head »).

---

## 8. Gestion sérieuse

### 8.1 Ce qui existe déjà dans le code

| Système | Où | État |
|---|---|---|
| Argent, relevé bancaire | `Game.money`, `add_money`, `spend`, `ledger`, appli `_bank()` | lignes de relevé, pas de catégories ni de graphique |
| Caisse par machine, plafond, collecte | `Placeable.cash`, `data.cap`, job `cash` | bien ; le comptoir encaisse 3 par verre, sans prix |
| Usure, pannes, réparation, état d'occasion | `Placeable.wear`, `broken`, `Catalog.CONDITIONS`, `reliability` | bien |
| Marché d'occasion, neuf plus cher, tendance | `Game.market`, `new_market`, `NEW_MARKUP`, `trend` | bien |
| Commandes livrées le lendemain, colis | `Game.orders`, `deliveries`, `Parcel` | bien ; pas de fournisseur, pas de frais |
| Fûts (30 demis), verres propres / sales, plonge | `Game.kegs`, `glasses_clean`, `glasses_total`, `Bar` | pas de cave, pas de casse de verres, pas de prix au verre |
| Personnel : 4 postes, salaire par nuit | `Catalog.STAFF`, `Game.salaries()` | pas de planning, pas de mesure du travail |
| Réputation, niveaux | `Game.reputation`, `Catalog.LEVELS` | bien |
| Bilan de nuit | `Game.tonight` (`income, clients, happy, angry, fights, kicked, repairs, cleaned, rep, spent, served, perfect, complaints`), `end_night` | chiffres bruts |
| Avis et notes par catégorie | `_night_reviews`, `grades`, `Catalog.REVIEW_CATS` (déco, propreté, amusement, service, confort) | bien ; pas de « sécurité » ni « prix » |
| Plaintes par cause | `Game.complain`, `COMPLAINT_LABELS` | bien, sous-exploité à l'écran |
| Besoins et satisfaction par client | `ClientMind`, `Npc.sat` | bien |
| Beauté, ambiance locale, saleté | `world.beauty()`, `mood_at`, `Mess`, `trash_factor` | bien |
| Zones à débarrasser, plafond, papiers peints | `Catalog.ZONES`, `CEILINGS`, `WALLPAPERS` | bien |

### 8.2 À approfondir ou ajouter, par petits pas

Chaque pas est indépendant, finit par un chiffre visible dans le téléphone et un test.

| Pas | Système | Contenu | Où |
|---|---|---|---|
| G1 | **Prix par boisson** | `Game.prix[id]`, payé à `receive()` ; ticket moyen ; élasticité | `Npc.receive`, `Catalog.DRINKS`, appli Boissons |
| G2 | **Ventes par boisson et par heure** | `Game.tonight.ventes[id]`, `par_heure[h]` (clients présents, verres, recette) | `Game`, nouvelle appli « Compta » |
| G3 | **Coût, marge, pertes** | coût du demi, demis tirés / vendus / perdus (trop-plein, purge, éventé), marge brute par bière | `Bar._drain` (cause), `Game.tonight.pertes` |
| G4 | **Cave et becs** | `Game.cave`, `Game.taps`, fût entamé, date de mise en perce, éventé après N jours | `Bar`, `Parcel`, `Game` |
| G5 | **Fournisseurs** | 2-3 grossistes (prix, délai, minimum de commande, remise par 5 fûts, frais de livraison, consigne du fût vide rendue) ; aujourd'hui le fût vide se jette | `Game.place_order`, appli Boissons |
| G6 | **Verres** | casse (jetés, tombés, bagarre), stock, temps de plonge, rupture de verres propres = ventes perdues chiffrées | `PoteBody.dropped`, `DirtyGlass`, `Bar` |
| G7 | **Demande non servie** | compteur par bière demandée et absente, par cause (pas à la carte, fût vide, attente trop longue) | `ActBoire` |
| G8 | **Ivresse de la salle** | moyenne, nombre au-delà de 75 %, ivres morts ; courbe sur la nuit ; lien affiché avec ventes / incidents | `PoteBody.drunk`, Compta |
| G9 | **Incidents et sécurité** | registre : chutes, bagarres, KO, verres cassés, expulsions, pipi sauvage, heure et auteur ; nouvelle catégorie d'avis « Sécurité » | `Npc` (signal `fell` avec cause), `Catalog.REVIEW_CATS` |
| G10 | **Hygiène** | indicateur 0..100 : saletés au sol × temps, toilettes sales, pipi sauvage, verres sales qui traînent ; pèse sur l'avis « Propreté » et sur le contrôle sanitaire | `world.night_metrics()` (existe : y brancher) |
| G11 | **Planning et salaires à l'heure** | 3 créneaux par personne et par jour, coût horaire, heures de nuit majorées ; charge de travail mesurée (file au comptoir, saletés en attente, pannes en attente) pour décider d'embaucher | `Catalog.STAFF`, `world._spawn_day_things`, appli Embauche |
| G12 | **Refus de service et porte** | le patron (ou Sophie) peut refuser un verre à un client trop ivre (action [E] : « Refuser », il râle, part ou s'énerve) ; Bruno à la porte refuse les fauteurs repérés ; option « verre d'eau offert » | `Npc.hold_action`, `Staff.JOBS` |
| G13 | **Licence et contrôles** | licence IV : points perdus pour ivres morts servis, bagarres, tapage (pipi sur la façade, clients dehors), hygiène basse ; visite d'un contrôleur (un pote en costume) à dates annoncées ou surprises ; amende, fermeture administrative d'un soir | `Game`, SMS de la mairie |
| G14 | **Charges fixes** | loyer, électricité (par machine allumée), assurance (prime qui monte avec les incidents), eau (plonge, toilettes) : prélevés à `end_night` | `Game.end_night` |
| G15 | **Tableaux et graphiques** | appli Compta : résultat de la nuit (recettes par poste, coûts, résultat), 14 dernières nuits en courbes (recette, clients, note, ivresse, incidents), camembert des ventes par bière, tableau stock ; dessiné avec `Painter` (déjà utilisé dans `phone_ui.gd`) | `phone_ui.gd`, `Game.history` (à sauvegarder) |
| G16 | **Happy hour, tournée du patron** | prix réduits sur un créneau, tournée offerte (coût réel, réputation +) | `Game`, appli Boissons |

### 8.3 Le lien central : ivresse = ventes, puis ennuis

À rendre **visible** (c'est le dilemme du jeu) :

| Ivresse du client | Ventes | Coûts et risques |
|---|---|---|
| 0-30 % | soif normale | rien |
| 30-60 % | recommande plus vite (`BETWEEN` raccourci, déjà), danse → soif ×2, cause, reste | bave un peu (gouttes), parle fort |
| 60-85 % | pic de ventes ; prend les bières fortes | titube (`Balance`), renverse (flaques), verres jetés (casse), pipi sauvage, s'embrouille (bagarre si provoqué) |
| 85-100 % | plus de ventes (ne tient plus son verre) | chutes, bouscule les autres (`shove`), occupe Bruno |
| 100 % | zéro | ivre mort au sol 8-12 s puis encore : ambiance − (`mood_at` : −2 par corps), plainte « ko », point de licence, à sortir ou réveiller |

Les leviers du joueur : la carte (forces), les prix, le soft, le refus de service, Bruno, Serge,
le nombre de toilettes, les tables pour se poser (repos fait redescendre), l'heure de fermeture.

---

## 9. Performance

Cible : ~40 clients (`_spawn_client` plafonne à `4 + niveau × 3` : 31 au niveau 9 ; plus le
personnel), 60 images / s, physique à 60 Hz.

### 9.1 Ce qui pèse (lu dans les fichiers)

- **Maillage** : `perso_metal.glb` = 22 297 + 18 528 + 15 004 + 2 368 ≈ **58 000 triangles**, 4
  maillages skinnés, 3,4 Mo. À 40 : 2,3 M de triangles skinnés par image, et autant pour chaque
  cascade d'ombre. L'ancien kit Kenney : quelques centaines de triangles. **C'est le premier
  risque, avant les modificateurs.**
- **Modificateurs** : 7 `SkeletonModifier3D` par pote (8 avec `StairFeet`), en GDScript, à chaque
  tick d'animation (`ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS`). Chacun annonce « un test par tick
  au repos », sauf `GrooveWalk`, `FloppyBody` et `PoteEyes` qui travaillent toujours.
- **`PoteBody.tick`** : appelé par le propriétaire pour tous, chaque image physique ;
  `_look_ahead` parcourt tous les autres (O(n²), mais 3 fois par seconde).
- **Physique** : `LimpBody` = 10 corps rigides + articulations par pote au sol ; `Chope` = 1 corps
  rigide par verre lâché (`SoireeComptoir.MAX_LOOSE = 30`) ; `solid` AnimatableBody par pote.
- **Relevé** : `_build_model()` réinstancie tout à chaque `_get_up`.
- **Texte** : 2 `Label3D` par pote.
- **T-shirts** : 39 textures 2048 × 1024 (~8 Mo de VRAM chacune sans compression, avec mipmaps
  plus) : vérifier l'import (compression VRAM) ; un matériau par t-shirt, partagé : bien.

### 9.2 Plan

1. **Mesurer d'abord** (étape 2 de l'ordre de travail) : `scenes/soiree.tscn -- --potes=45`,
   fenêtre 1600 × 900, relever dans le moniteur de Godot : images / s, `Time/Process`,
   `Time/Physics Process`, `Render/Total Primitives`, `Total Draw Calls`, `Physics/Active Objects`,
   mémoire vidéo. Trois cas : 45 sobres debout ; 45 à 70 % qui marchent ; 15 au sol en même
   temps. Sur la machine du patron et, si possible, une machine modeste. Ajouter à `soiree.gd`
   une option `--perf` qui imprime ces chiffres toutes les 5 s (comme `--test`).
2. **LOD de maillage** (Blender, `tools/blender/base_lod.py` à écrire) : LOD1 ≈ 12 000 triangles,
   LOD2 ≈ 3 000, exportés dans le même .glb ; ou laisser Godot générer les LOD à l'import
   (`meshes/generate_lods`, à vérifier dans `perso_metal.glb.import` : les LOD automatiques
   marchent sur les maillages skinnés mais sont moins propres aux articulations). Le maillage
   de base lui-même peut sans doute descendre à 25 000 sans perte visible (vue à la première
   personne, on voit les potes de près : garder le visage).
3. **Ombres** : ombre portée seulement pour les potes à moins de 12 m ; au-delà, une tache ronde
   sous les pieds (quad) ; LOD2 pour la passe d'ombre.
4. **Paliers de vie** (`PoteBody.lod`, décidé toutes les 0,5 s par distance à la caméra et
   visibilité, avec hystérésis) :

   | Palier | Distance | Actif |
   |---|---|---|
   | 0 près | < 8 m | tout |
   | 1 moyen | 8-18 m | `PoteEyes` coupé (`active = false`), `FloppyBody` un tick sur 2, `TalkMoves` / `DanceMoves` complets |
   | 2 loin | > 18 m ou hors champ | seulement clip + `GrooveWalk` ; `tick` un tick sur 3 (avec `dt × 3`) ; pas de gouttes |
   | 3 dehors | dans la rue | clip seul, pas de `solid` |

   Exception : un pote en train de tomber, de se battre ou visé par le patron remonte au palier 0.
   Un modificateur coupé doit laisser le squelette propre (`FloppyBody` garde un état : le remettre
   à zéro au réveil).
5. **Plafonds** : au plus 6 `LimpBody` simulés à la fois (les suivants : pose figée de la poupée,
   corps rigides gelés dès qu'ils dorment) ; 20 chopes libres dans la salle (les plus vieilles
   deviennent des `DirtyGlass` statiques ou des bris) ; `BeerDrops.COUNT = 800` inchangé.
6. **Pensée** : `PoteMind.tick` (montée des besoins) à 1 Hz comme `_mind_tick` ; le choix déjà
   toutes les 0,8-1,4 s ; candidats (`world.attractions()`) mis en cache par `World` et
   invalidés à la pose / dépose d'un objet (aujourd'hui `_choose` reparcourt tout, avec une boucle
   double pour la variété).
7. **Voisinage** : au-delà de 40, grille de 2 m pour `_look_ahead` ; pas nécessaire avant.
8. **Relevé sans réinstanciation** (si la mesure le demande) : garder `_inst`, détruire le
   `LimpBody`, remettre les os au repos (`skel.reset_bone_poses()`), réactiver les modificateurs.
9. **Chemins** : `map_get_path` seulement au départ et sur recuisson ; jamais par image.

Critère d'acceptation : 40 clients + 4 employés, dont 5 au sol, ≥ 60 images / s sur la machine
du patron, et le temps `Physics Process` sous 6 ms.

---

## 10. Ordre de travail (petites étapes, chacune vérifiable)

Chaque étape laisse le jeu jouable. Les tests cités sont ceux de `scripts/tests.gd`
(`-- --test=<nom>`), les bacs à sable se lancent comme aujourd'hui.

**A. Préparer le corps**

1. **Couches et méta.** `PoteBody.solid` sur la couche 4, `Chope` sur 16, `LimpBody` vérifié sur 8.
   *Vérif.* : `soiree --test=600` donne le même rapport qu'avant.
2. **Mesure de performance** (`--perf`, 45 potes, trois cas). *Sortie* : un tableau de chiffres
   qui décide de l'ampleur de l'étape 3.
3. **LOD de maillage + paliers de vie + ombres.** *Vérif.* : mêmes chiffres, cible atteinte ;
   captures `--shots` près / loin sans saut visible.
4. **`PoteBody` dans un décor** : `walk_path` (navmesh), retour au navmesh, `Balance` arrêté par
   les murs, `room` / `bounds` optionnels. *Vérif.* : nouveau bac à sable `scenes/hangar_potes.tscn`
   qui charge le vrai `World` (une salle avec murs et un comptoir) et 15 `PoteBody` qui flânent
   sans traverser un mur ; test `potes_nav` : aucun pote hors navmesh après 120 s.

**B. Le client**

5. **`Npc` façade.** `Npc extends Node3D`, porte `body: PoteBody` ; `global_position`, `ko`,
   `thrown`, `hold_pos()`, `say`, `tipsy()`, `level()` répondent comme avant ; `ActArriver`,
   `ActFlaner`, `ActPartir` seulement. Derrière un interrupteur `Settings.nouveaux_potes` pour
   pouvoir comparer. *Vérif.* : test `start` : des clients entrent, flânent, sortent ; le patron
   peut les viser (fiche « info »).
6. **Esprit fusionné.** `PoteMind` lit `ClientMind` ; nouveaux besoins `bouger / causer / repos`
   dans `Catalog.NEEDS` avec `envie`. *Vérif.* : test `besoins` passe sans changement de fond ;
   `soiree --test=600` : répartition des activités proche d'avant.
7. **Comptoir.** `Bar` remplit le contrat de `SoireeComptoir` ; `ActBoire` avec commande, bulle,
   patience ; `Bar.serve` → `Chope` ; `receive` ; `PoteBody._sips` ; verre vide → `DirtyGlass` ou
   casse. *Vérif.* : tests `futs`, `start` (`_serve_pint`), capture d'un client qui boit.
8. **Machines.** `ActJouer` + poses `bouton`, `deux_mains`, `frappe`, `lancer`, `danse`.
   *Vérif.* : tests `machines`, `jeux` ; caisse des machines qui monte.
9. **Défi.** `ActDefi`, `duel_started / duel_over`. *Vérif.* : test `jeux` (partie avec rival).
10. **Tables, causette, danse** sur des `Placeable`. *Vérif.* : test `deco` ; capture d'un groupe
    à un mange-debout et de la piste.
11. **Chutes et KO.** `knock_out`, réveil, compteurs par cause, `mood_at`. *Vérif.* : test
    `ragdoll` réécrit (`n.ko`, poupée au repos, réveil au verre d'eau).
12. **Fauteurs de troubles et expulsion.** `ActBagarre` (depuis `bagarre.gd`), bouteille lancée,
    `throw_out`. *Vérif.* : test `trouble`.
13. **Personnel.** `Staff` en activités, tenues, Sophie derrière le bar. *Vérif.* : tests `staff`,
    `night` ; capture des quatre.
14. **Patron** (ombre) et portraits du téléphone sans `PoteGen`. *Vérif.* : tests `vue`, `phone`.

**C. Les bières**

15. **Logos.** `tools/logos/bieres.py`, `models/bar/bieres/`, `planche.png`. *Vérif.* : la planche.
16. **Carte et becs.** `Catalog.DRINKS` nouveau, `fut_*` générés, `Game.taps` + migration,
    appli Boissons en boucle. *Vérif.* : test `futs` adapté ; une vieille sauvegarde se charge.
17. **Logos posés** : verre (`Glass`, `Chope`), bulle de commande, fût, colis, poignées.
    *Vérif.* : captures ; test : `Glass.set_drink("guin")` montre le logo.
18. **Effets par bière** : force, tirage lent, vessie, bouger ; commande selon profil et carte.
    *Vérif.* : test unitaire (4 Ducul → ivre mort ; 4 Schwepètes → 0 %).

**D. Pipi et gestion**

19. **`ActPisser` + mosaïque.** Bac à sable `scenes/pipi.tscn`, puis vrai jeu (toilettes, mur,
    plante), `Mess` « flaque_pipi ». *Vérif.* : capture ; test `besoins` : sans toilettes, plus de
    départ mais une flaque et une plainte.
20. **Gestion G1-G4, G6-G8** (prix, ventes, marges, pertes, cave, verres, demande non servie,
    ivresse) + appli Compta (G15, première version : tableau de la nuit).
    *Vérif.* : test `night` : la somme des ventes par bière = recette du comptoir.
21. **Gestion G9-G14, G16** (incidents, hygiène, planning, refus de service, licence, charges),
    une par une. *Vérif.* : un test par système.
22. **Étages** (`StairFeet`, hauteur du sol par `Structure`). *Vérif.* : bac à sable escalier
    branché sur un vrai escalier de `Structure` ; test `build`.

**E. Ménage final** (seulement quand `grep -rn "Avatar\|PoteLife\|PoteGen\|Ragdoll\b" scripts scenes`
ne renvoie plus rien, et que `--test=all` passe)

- Supprimer : `scripts/world/avatar.gd`, `pote_life.gd`, `pote_gen.gd`, `ragdoll.gd` (+ `.uid`),
  `models/potes/pote-kit.glb` (+ `.import`), `models/potes/pote-base.glb.import` (orphelin),
  `tools/blender/characters.py` et `kit.py` s'ils ne servent qu'au kit (vérifier), le test
  `_potes` (remplacé par une galerie des nouveaux : t-shirts × profils) et `_gallery` adapté,
  `Spill` (`spill.gd`) si `BeerDrops` le remplace partout, `Catalog.DRINK_NEEDS`,
  l'interrupteur `Settings.nouveaux_potes`.
- Dans `npc.gd` : tout le bloc verre / moufle (lignes 606-862), `_stagger`, `fall_drunk`,
  `_update_life`, les états `boire / use / wander`.
- Bacs à sable devenus doublons de `PoteBody` : `boire.gd`, `discussion.gd`, `piste.gd`
  (`bagarre.gd` et `escalier.gd` seulement après les étapes 12 et 22) et leurs scènes. À confirmer
  avec le patron : ils servent encore de bancs d'essai.
- `README.md` : tests, commandes Blender, crédits (le kit Kenney ne sert plus pour les
  personnages ; il reste pour les meubles et machines `kenney(...)`).
- Fichiers `.blend1` et `personnage_edit_avant_*.blend` non suivis : hors sujet, au patron de voir.

---

## 11. Risques

| Risque | Gravité | Parade |
|---|---|---|
| Maillage à 58 000 triangles × 44 | haute | étapes 2-3 avant tout branchement ; plafond de clients provisoire à 25 |
| Pose assise sans clip | moyenne | repli : clip `assis` dans `base_anims.py`, ou rester debout |
| Étages | haute, incertaine | repoussé à l'étape 22 ; rez-de-chaussée seul d'ici là |
| Le KO n'est plus un bouton (la physique décide) | moyenne | `flop.fall()` direct quand la règle du jeu l'exige ; compteurs sur la cause |
| Réglage de la soirée (vitesse de marche divisée par 2, ivresse réelle, besoins fusionnés) | haute pour l'équilibre | mode sans fenêtre avec rapport chiffré ; interrupteur ancien / nouveau le temps de comparer |
| `PoteBody` traverse murs et meubles en titubant | moyenne | étape 4 |
| Corps mous et chopes qui gênent le patron ou tombent hors du monde | moyenne | couches dédiées, plafond, nettoyage hors limites |
| 11 boissons pour 3 becs : clients toujours déçus | moyenne | commande selon la carte (7.4 point 5) ; 4e et 5e bec comme amélioration payante du comptoir (`bar_props.py` : `levier3`, `levier4`) |
| Sauvegardes existantes (`kegs`, ids `fut_blonde`…) | faible | migration dans `load_game`, `Catalog.RENAMED` |
| Texture d'écran de la mosaïque et transparents | faible | accepté |
| Marques : logos « presque pareils » | à décider | noms changés, tout redessiné, aucune police ni image d'origine ; si le jeu est publié ou vendu, risque juridique réel sur l'habillage : avis du patron (voir questions) |
| Humour (noms crus, pipi) et classification d'âge en boutique | à décider | option « noms sages » possible dans `Catalog` |
| `Npc` garde trop de l'ancien code « pour compatibilité » | moyenne | la façade est une étape ; le ménage final (E) est planifié, pas optionnel |

---

## 12. Questions pour le patron

1. **Texte au-dessus des têtes** : l'ancien jeu n'écrit rien (bouche qui bouge), le bac à sable
   affiche « Soif ! » et « 37 % · au bar ». On garde quoi dans le vrai jeu ? (Proposition : rien,
   sauf en debug.)
2. **Étages** : des sauvegardes avec des machines en mezzanine à préserver tout de suite ?
3. **Vitesse de marche** : réaliste (1 m/s, salle « grande ») ou accélérée (1,5) ?
4. **Sexe / diversité des potes** : le nouveau modèle est un seul corps (un gars). Sophie est une
   serveuse : on fait une variante (cheveux, silhouette) dans Blender, ou Sophie devient un gars
   en tablier, ou on garde le prénom tel quel pour la blague ? Même question pour les clientes
   (`CLIENT_NAMES` contient Claire, Sarah, Nadia…) et pour les teintes de peau / cheveux
   (aujourd'hui : t-shirt seul).
5. **Carte des bières** : la liste de 7.1 convient ? Noms à changer ? Combien au lancement (3 de
   base + 1 par niveau) ? On ajoute des becs au comptoir ?
6. **Logos** : « presque pareils » jusqu'où, si le jeu sort publiquement ?
7. **Verres** : un seul type de verre, ou un verre par marque (tulipe Ducul, pinte Guignasse) ?
   Le verre jeté casse-t-il vraiment (stock de verres en moins) ?
8. **KO** : un coup de fauteur de troubles met-il toujours KO (comme aujourd'hui), ou la physique
   décide (parfois il titube seulement) ?
9. **Expulsion** : vol plané comique (comme aujourd'hui) ou Bruno qui porte le type dehors (gros) ?
10. **Pipi** : clients seulement, ou le personnel aussi (pause) ? Ivre mort qui se fait dessus :
    oui / non ? Ajoute-t-on urinoir et lavabo au catalogue (hygiène) ?
11. **Gestion** : quel niveau de sévérité pour la licence (fermeture administrative possible) ?
    Les charges fixes (loyer, assurance) dès le jour 1 ou à partir d'un niveau ?
12. **Bacs à sable** (`boire`, `piste`, `discussion`, `bagarre`, `escalier`, `test_perso`) : on les
    garde comme bancs d'essai une fois leur code repris par `PoteBody` ?
13. **Capitaine de soirée / soft** : on garde une seule boisson sans alcool, ou une petite gamme
    (eau, café pour dessoûler) ?
