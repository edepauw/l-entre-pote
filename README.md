# L'Entre-Potes

Bar · Jeux · Loisirs. Tu reprends un petit bar de quartier installé dans un coin d'un immense hangar. Le jeu se joue à la première personne.
Déballe les colis, place les attractions, tourne la pancarte « OUVERT » et fais tourner la boutique de 16 h à 2 h du matin.

## Comment on joue

- **Le geste de base** : tu vises au réticule et tu **maintiens [E]** pour récupérer l'argent des machines, réparer, nettoyer, déballer un colis, réveiller un client KO ou jeter dehors un fauteur de troubles.
- **Le cycle** : la journée commence à 16 h, boutique fermée. Les clients n'arrivent qu'une fois la pancarte tournée sur « OUVERT ». Retourne-la sur « FERMÉ » quand tu veux (fermeture obligatoire à 2 h). Un bilan de la nuit s'affiche ensuite, avec le paiement des salaires.
- **Le téléphone [Tab]** :
  - *Le Bon Coup* : commander des attractions et de la déco, livrées devant la porte le lendemain à 16 h ;
  - *Job & Potes* : embaucher du personnel ;
  - *Mes Sous* : les comptes ;
  - *Réput'* : ton rang et ce qu'il débloque.
- **Construire [B]** :
  - sur la grille : sols, murs, cloisons, murets, planchers d'étage (mezzanines) et escaliers ;
  - en placement libre : tout le reste, posé là où tu regardes (molette pour tourner, Maj pour aligner) ;
  - les planchers d'étage se posent en visant le plafond au-dessus de toi ;
  - les zones encombrées du hangar se déblaient contre de l'argent, en maintenant [E] devant leur panneau.
- **Le personnel** (débloqué avec la réputation) : Sophie Nances (caisse), Serge Pillière (ménage), Gégé Laclé (maintenance), Bruno Videur (sécurité).
- **Les fauteurs de troubles** : ils secouent les machines, lancent des bouteilles, donnent des coups de queue de billard. Les victimes tombent dans les pommes, au sens propre.

## Touches

| Action | Touche |
| --- | --- |
| Regarder | Souris |
| Marcher | ZQSD (WASD sur clavier QWERTY) |
| Courir / sauter | Maj / Espace |
| Agir | E (maintenir, en visant) |
| Téléphone | Tab |
| Construire | B, puis 1 à 0 et X pour choisir l'outil |
| Tourner un objet | Molette (Maj : par quarts de tour) |
| Libérer la souris | Alt maintenu |
| Pause | Échap |

## Lancer le jeu

- `lancer.bat` : lance le jeu ;
- `editeur.bat` : ouvre le projet dans l'éditeur Godot 4.7.2 ;
- export Windows : `export/windows/EntrePotes.exe` (preset « Windows »).

## Tests automatiques

```
Godot_v4.7.2-stable_mono_win64_console.exe --path . --audio-driver Dummy --position 6000,6000 -- --test=all --out=captures/t
```

Tests disponibles : `start`, `ragdoll`, `trouble`, `build`, `staff`, `night`, `phone`, `gallery`, `menu`, `vue`, `potes`, `all`.

Reconstruire les modèles Blender (Blender 2.93) :

```
blender -b -P tools/blender/characters.py -- models/chars/character-male-a.glb models/potes [dossier_apercus]
blender -b -P tools/blender/bar_props.py -- models/bar
blender -b -P tools/blender/deco_props.py -- models/deco
```

## Crédits

- Personnages : kit modulaire maison (`tools/blender/characters.py`), tirés au hasard par `PoteGen` ; squelette et animations repris de Kenney Mini Characters (CC0).
- Comptoir, étagère à bouteilles, enseigne « BAR », juke-box et déco du hangar : modélisés dans Blender (`tools/blender/bar_props.py`, `tools/blender/deco_props.py`).
- Autres modèles 3D : [Kenney](https://kenney.nl) (Mini Arcade, Furniture Kit, Food Kit), licence CC0.
- Bruits de pas : Kenney Impact Sounds, licence CC0.
- Sons et musique : synthétisés dans le jeu.
- Moteur : Godot Engine 4.7.
