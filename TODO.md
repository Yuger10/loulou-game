# TODO — Le Lagon Magique

Feuille de route du jeu. On avance phase par phase, dans l'ordre ; à l'intérieur d'une phase, de haut en bas.
Cocher au fur et à mesure. Les idées nouvelles vont dans la **Boîte à idées**, puis rejoignent une phase quand on décide de les faire.
Le détail de chaque version livrée est dans `PRD-lagon-magique.md`.

Légende : 🔴 indispensable · 🟠 important · 🟢 bonus · ⏳ en cours

---

## 🗺️ Feuille de route

### En continu — Tester avec les enfants 🔴
Ce qui guide tout le reste. Après chaque partie, remplir les **Notes de session** en bas de ce fichier.
- [ ] Session de test avec chaque enfant : quel mini-jeu il préfère, lequel le bloque, de quoi il parle ensuite
- [ ] Vérifier la voix sur iPad / iPhone (Safari exige un toucher avant de parler)
- [ ] Installer une voix française premium (Réglages → Accessibilité → Contenu énoncé → Voix)
- [ ] Vérifier la taille des boutons et la lisibilité au doigt sur leur appareil
- [ ] Ajuster la difficulté selon ce qu'on observe

### Phase 1 — Ne rien perdre 🔴 ✅
La partie est enregistrée dans le navigateur. Safari peut effacer ces données après 7 jours sans utilisation si le jeu n'est pas installé sur l'écran d'accueil, et changer d'appareil fait tout perdre.
- [x] **Sauvegarder / restaurer** une partie dans un fichier (tous les joueurs, toute la progression), depuis le panneau des joueurs — v39
- [x] **Code de transfert** à copier-coller pour passer sur un autre appareil sans fichier — v39
- [x] **Stockage persistant** : demander au navigateur de ne pas effacer les données (`navigator.storage.persist`) — v39
- [x] **Inviter à installer le jeu** sur l'écran d'accueil (explication iPhone/iPad, bouton « Installer » sur Android et ordinateur) — v39
- [x] **Rappel de sauvegarde** discret quand la dernière sauvegarde date de plus de 2 semaines — v39
- [x] **Jeu en ligne en `https://`** : https://yuger10.github.io/loulou-game/ (GitHub Pages, branche `main`) — à installer sur l'écran d'accueil de chaque appareil ; pour garder une partie jouée sur l'ancienne adresse, la transférer avec le code de transfert

### Phase 2 — Espace parents 🟠 ✅
Panneau des joueurs → 👪 *Espace parents*.
- [x] Accès discret réservé aux adultes : une multiplication à résoudre (6 × 6 à 9 × 9), valable 5 minutes — v41
- [x] Progrès par compétence : lecture, nombres, calcul, temps et mesures, formes, sciences, mémoire et logique → à l'aise / en cours / à travailler / pas encore joué — v41
- [x] Enregistrer les réussites et les erreurs par mini-jeu et par palier — v41
- [x] Temps de jeu actif par jour et par enfant (graphique des 7 derniers jours) — v41
- [x] Pause douce réglable par enfant (15 à 60 min) : « Perle est fatiguée, on revient demain ? » ; un adulte peut ajouter 10 min — v41
- [x] Y regrouper les réglages adultes : sauvegarde, prénom / âge / compagnon, remise à zéro — v41
- [ ] À observer : les seuils « à l'aise / à travailler » sont-ils justes avec les enfants ? (à noter dans les Notes de session)

### Phase 3 — Un jeu qui s'adapte à chaque enfant 🟠 ✅
Chaque mini-jeu a maintenant son propre niveau pour chaque enfant (`js/adaptive.js`).
- [x] Reproposer plus souvent (et un peu plus facile) ce qui est souvent raté : une fois sur deux, un jeu à travailler prend une place dans le choix et dans la Surprise ; après 2 missions ratées, le jeu redescend d'un cran — v42
- [x] Ne passer au palier suivant d'une compétence que lorsqu'elle est acquise : 2 réussites d'affilée presque sans erreur ; l'île et l'âge restent des plafonds — v42
- [x] Le compagnon encourage sur ce qui progresse (« Tu lis de mieux en mieux ! »), sur l'écran de victoire — v42
- [ ] À observer : la montée (2 réussites) est-elle trop rapide ou trop lente ? Les jeux à travailler reviennent-ils trop souvent ?

### Phase 4 — Plus de plaisir 🟢
- [x] Habiller son avatar : Sac → « 🎩 Mon look » — 10 chapeaux, 6 accessoires de visage, couleurs de tenue, capes de Zap ; achetés avec les pièces ou gagnés avec les missions — v43
- [ ] À observer : les prix (8 à 30 pièces) sont-ils bien réglés ? Faut-il plus d'objets à gagner ?
- [x] Offrir un objet à un personnage : il remercie (objet qui s'envole, cœurs, danse) ; 2 objets préférés par personnage, cœurs d'amitié, « meilleurs amis » à 5 cœurs, mission du jour « Offre 2 objets » — v47
- [x] Une petite histoire par île : un chapitre et une énigme en images à chaque nouvelle île, relisible dans « 📖 Mon histoire » — v40
- [x] Faire avancer l'histoire aussi à chaque mission : 3 épisodes par île (24 scènes) après la 2e, 4e et 7e mission, progression visible sur l'écran de victoire, à relire dans « Mon histoire » — v49
- [x] Musique d'ambiance douce, activable : une ambiance par île, inventée en direct, qui baisse quand la voix parle ; bouton son (🎵) ou espace parents — v48
- [x] Sons retravaillés : ambiance « marimba doux » (gamme pentatonique, plus de buzzer), moteur audio unique (limiteur, écho doux, variation, anti-rafale, réduction pendant la voix), sons de l'indice, de la nouvelle île et de la boîte, volume par joueur — v56
- [x] Formulaires : barre d'actions fixe en bas, « Garder tes changements ? », prénom obligatoire en douceur, plus de confirm(), recommencer et supprimer dans la zone sensible de l'espace parents — v59
- [x] Navigation : Réglages ouverts par l'avatar et le prénom (Son, Moi, Joueurs, Parents protégé), bouton Île nommé, une seule règle de taille pour la barre du bas — v61
- [x] Une pause qui tient : voile flouté sur tout le jeu, contournements fermés, l'île s'endort, une activité au choix (bouger, yoga, respirer, idée hors écran), journal des pauses pour les parents — v64
- [ ] À observer : ma fille accepte-t-elle mieux la pause ? Quelle activité choisit-elle ? La multiplication suffit-elle (sinon : un code secret) ?
- [ ] À observer : le volume des touchers et des fêtes est-il bien dosé ? Le « oups » est-il assez clair sans être triste ?
- [x] Décorations de saison : Halloween, Noël, anniversaire — île décorée, neige / feuilles / ballons, chapeaux de fête pour les compagnons, un cadeau par saison ; aperçu dans l'espace parents — v45
- [x] Mini-jeu « Assembler l'image » (« Le puzzle ») : 2×2 avec l'image en transparence, puis 3×3, puis 4×3 avec un modèle ; glisser du doigt ou toucher morceau puis case — v46
- [x] Les compagnons et leurs rôles : le compagnon donne des indices 💡 dans tous les mini-jeux et les énigmes (2 niveaux, jamais la réponse, sans pénalité) ; au niveau 10, l'équipe s'ouvre : rencontres sur les îles, 2 équipiers, une spécialité chacun (conteuse, tuteur, guide, défis, trésors, collection) — v52
- [ ] À observer : les enfants trouvent-ils le bouton 💡 ? En abusent-ils ? Les rencontres et les bulles des compagnons sont-elles trop nombreuses ? (espace parents : indices par jeu)
- [x] Collection de squishies (idée de la joueuse) : boîtes surprises (coffre du jour, énigmes, boutique 15 pièces, 3 par jour), 3 séries de 6 avec raretés et filet de sécurité, chambre à squishies 🧸 (collection, presser, étagère de 12 places), boîtes de rangement à consigne (tri par couleur, forme, taille selon l'âge), échange de 3 doubles au marché — v53
- [x] Saison 2 « Le Ciel des Rêves » (idée de la joueuse : le monde des boîtes) : deuxième archipel au niveau 32 (juste après le Lagon ; règle des niveaux : `conductor/niveaux.md`), carte à deux onglets et montgolfière, le Monde des Boîtes (Capucine, Kiki, Boulon, Lola, série de squishies Boîtes, Pop), 2 mini-jeux (les boîtes gigognes, combien de cubes ?), histoire « Les Rêves dans les boîtes » avec Grisou — v55
- [x] Niveaux équilibrés et simples à suivre (demande du propriétaire) : un niveau = 5 missions ; une île tous les 4, puis 6, puis 8 niveaux selon la saison ; une seule référence, `conductor/niveaux.md`, que le jeu et les specs suivent (`test/niveaux.test.js`) ; sous la carte, « encore N missions » et une barre qui part de la dernière île (v57)
- [x] Saison 2, île 2 : le Coffre aux Jouets Doux (idée de la joueuse : « un monde de jouets qui ressemblent à des squishies »), niveau 38 : Nougat, Cocotte, Gloups, Rainette, la série de squishies « Jouets doux », « Les paquets de jouets » (compter par paquets, début de la multiplication) et « L'étagère magique » (tableau à double entrée, coordonnées), chapitre « Les jouets qui ne jouent plus » (v58)
- [x] Saison 2, île 3 : le Royaume des Bonbons (proposition retenue par la joueuse), niveau 44 : Praline, Chouquette, Cacao, Berlingot, la série « Bonbons », « Le gâteau partagé » (parts égales, moitié, tiers, quart, ½ ⅓ ¼) et « La recette » (plus ou moins, balance, cuillères, verre doseur gradué), chapitre « La fête sans gâteau » (v60)
- [x] Saison 2, île 4 : l'Île de la Musique (proposition retenue par la joueuse), niveau 50 : Viola, Boumbo, Flûtine, Piccolo, la série « Instruments », « Le rythme magique » (courts, longs, silences, écrits en images) et « Grave ou aigu ? » (cloches, ranger, mélodie qui monte ou descend), chapitre « Le silence de l'île » (v62)
- [x] Saison 2, île 5 : le Jardin des Fées (proposition retenue par la joueuse), niveau 56 : Pétale, Pois, Azur, Miella, la série « Petites bêtes », « De la graine à la fleur » (cycles de vie de la plante, du papillon, de la poule) et « Les coccinelles » (doubles, aile à compléter, moitiés), chapitre « Le jardin endormi » ; carte du Ciel en serpentin (v63)
- [x] Saison 2, île 6 : le Monde des Licornes (idée de la joueuse), niveau 62 : la Reine Arc-en-ciel, Étincelle, Biscotte, Félix, Mira, la série « Licornes », « Les potions de couleurs » (mélanges, arc-en-ciel, initiales) et « Le miroir magique » (symétrie), chapitre « Les couleurs du ciel » et GRAND FINAL de la saison 2 : Grisou compagnon, ✨ Grisou arc-en-ciel dans les Trésors, « Le Ciel des Rêves ✅ » (v65)
- [x] Espace parents : la version du jeu et un bouton « Chercher une mise à jour » (utile sur iPad, où l'app reste ouverte en arrière-plan) ; le jeu redémarre seul et le dit sur l'écran titre (v66)
- [ ] Idées bonus après la saison 2 : la montgolfière remplacée par une licorne volante ; un grand décor arc-en-ciel à poser partout
- [ ] À observer : le rythme des boîtes (coffre, énigmes, boutique) est-il assez généreux ? Le rangement est-il joué pour lui-même, au-delà des 3 boîtes payées ? Les consignes à deux critères (8 ans et plus) sont-elles bien comprises ?

### Technique 🔧 (au fil de l'eau)
- [x] Étendre les tests (`test/games.test.js`) : les 18 mini-jeux joués jusqu'à la victoire à chaque palier (259 parties), la mémoire jouée « de mémoire » jusqu'au bout, une mauvaise réponse ne fait jamais gagner, bouton son et voix — v50
- [x] Modules ES natifs (étape B de l'ADR 0001) : un seul `<script type="module">`, imports explicites, `index.js` comme API publique, couches sans cycle grâce à un petit bus d'événements, aucune variable globale ; tests regroupés par esbuild et test des vrais modules — v54
- [ ] À vérifier sur les vrais appareils après la v54 : Safari iPhone ou iPad (installé sur l'écran d'accueil) et Chrome Android. Jouer une partie, couper le réseau et relancer (hors-ligne), sauvegarder puis restaurer.
- [ ] À observer : la v54 charge 129 petits fichiers. Si le premier chargement est lent sur téléphone, on pourra les regrouper (voir l'ADR 0002).
- [x] Ranger le code en feature slices : manifeste, API publiques, test de frontières, CSS découpé par slice — v51
- [ ] Passer aux modules ES natifs (étape B, track `refactor-esm-modules`) — v54
- [ ] Faire tourner les tests automatiquement à chaque PR (GitHub Actions)
- [ ] Tester sur de vrais appareils (iPhone, iPad, Android, ordinateur) à chaque grosse version
- [ ] Garder le design system à jour (https://claude.ai/artifact/C55xYvvT7iYZo6KcSphBbu)

---

## ✅ Fait

| Version | Ce qui a été livré |
|---|---|
| v1 | MVP : le Lagon, 3 personnages, 4 mini-jeux (mémoire, compter, intrus, puzzle), sac, marché |
| v2 | Sauvegarde, niveaux, difficulté progressive, butins, objet surprise, sons, confettis |
| v3 | Voix française, scène à décorer, « La suite magique », PWA hors-ligne, premier test automatique |
| v4 | Prénom et avatar, missions du jour et coffre, album de collection |
| v5 | « Répète après moi » (Simon), écran titre animé, dialogues qui parlent de la partie |
| v6 | Code découpé en fichiers, icônes, sauvegarde versionnée avec migration |
| v7 | 2e île : la Forêt |
| v8 | Carte des îles, la Montagne et le Château, difficulté liée à l'île |
| v9 | Carte dessinée, plusieurs joueurs, mode « chacun son tour », choix du mini-jeu |
| v10 | Mode course, âge par joueur |
| v11 | Jeu mixte : personnages garçons, 25 avatars, accords fille / garçon / neutre |
| v12–v14 | Interface épurée, boutons de 48 px minimum, essais limités, écran « Raté », animations, tous formats d'écran |
| v15–v16 | Opérations, lecture, petits mots (déterminants), grandeurs et volumes |
| v17–v20 | 5e île (la Jungle), correctif du cache, déterminants complets, comparer les nombres, la monnaie |
| v21–v22 | Choix de 2 ou 3 défis, variété forcée, jeux adaptés à l'âge (3-6 ans) |
| v23–v26 | Refonte graphique (design system), mini-jeux redessinés, 2 défis au choix |
| v27 | Difficulté centralisée et documentée, minuteur de fluence dès le palier 3 |
| v28 | Compagnons d'aventure dessinés (sirène, princesse, fée, pirate, chevalier, explorateur), tous les écrans |
| v29 | Animations de gain (objets vers le sac, pièces vers le compteur) |
| v30 | La Cité du Temps (l'heure, le calendrier) et le Volcan des Génies (calcul mental) |
| v31 | L'île vivante : paysages dessinés, décorations à placer du doigt, ciel selon l'heure |
| v32 | Le parcours entre les îles se voit sur la carte |
| v33 | Adaptation 3-4 ans, personnages selon le genre, anti-devinette, sons en jeu |
| v34–v35 | Les 28 personnages des îles dessinés en SVG, relus et corrigés |
| v36 | 8e île : le Pays Squishy et le mini-jeu « Formes et couleurs » |
| v37 | Zap le super-héros, compagnon et avatar dessinés |
| v38 | Mini-jeu « Les planètes », exact et adapté à l'âge |
| v39 | Sauvegarde et restauration (fichier, code de transfert), stockage protégé, invitation à installer, rappel de sauvegarde |
| v40 | L'Histoire du Lagon Magique : un chapitre et une énigme en images par île |
| v41 | Espace parents : accès adulte, progrès par compétence, temps de jeu, pause douce |
| v42 | Un jeu qui s'adapte : un niveau par mini-jeu et par enfant, ce qui est raté revient plus souvent, le compagnon encourage les progrès |
| v43 | Habiller son avatar : garde-robe « Mon look », 7 personnages dessinés comme avatars, capes de Zap |
| v44 | Icônes dessinées pour les barres du haut et du bas (identiques sur tous les appareils), barre du bas flottante aussi sur grand écran |
| v45 | Fêtes et saisons : Halloween, Noël, anniversaire (décor, chapeaux, cadeau), aperçu dans l'espace parents |
| v46 | Mini-jeu « Le puzzle » (assembler l'image) : 2×2, 3×3, 4×3, images dessinées des îles et des compagnons |
| v47 | Offrir un objet à un personnage : remerciements animés, objets préférés, amitié ; jeu en ligne sur GitHub Pages |
| v48 | Musique d'ambiance douce, une par île (Web Audio, sans fichier), coupée par défaut |
| v49 | L'histoire avance à chaque mission (24 épisodes) ; poissons de l'écran d'accueil qui nagent tête en avant |
| v50 | Tests : chaque mini-jeu joué jusqu'à la victoire à chaque palier ; mémoire : les essais suivent le nombre de paires |
| v51 | Code rangé en feature slices (aucun changement pour l'enfant) |
| v52 | Les compagnons et leurs rôles : indices 💡 dans tous les mini-jeux, équipe au niveau 10, 8 spécialités |
| v53 | Collection de squishies : boîtes surprises, 3 séries, chambre à squishies (étagère, presser), boîtes de rangement à consigne, échange des doubles |
| v54 | Code en modules ES natifs, couches sans cycle, aucune variable globale (aucun changement pour l'enfant) |
| v55 | Saison 2 « Le Ciel des Rêves » : deuxième archipel au niveau 32, le Monde des Boîtes, les boîtes gigognes, combien de cubes ?, Grisou |
| v56 | Sons retravaillés : ambiance « marimba doux » (gamme pentatonique, plus de buzzer), moteur audio unique, volume général par joueur |
| v57 | Niveaux équilibrés, une seule règle : une île tous les 4 niveaux (Lagon), 6 (Ciel, ouvert au niveau 32), puis 8 (saison 3) ; barre de la carte depuis la dernière île, « encore N missions » ; tableau `conductor/niveaux.md` vérifié par un test |
| v58 | Saison 2, île 2 : le Coffre aux Jouets Doux (niveau 38), les paquets de jouets, l'étagère magique, la série « Jouets doux » |
| v59 | Formulaires et boutons d'action : barre d'actions fixe en bas, « Garder tes changements ? », plus aucun confirm() |
| v60 | Saison 2, île 3 : le Royaume des Bonbons (niveau 44), le gâteau partagé, la recette, la série « Bonbons » |
| v61 | Navigation : Réglages ouverts par l'avatar et le prénom, barre du bas à 4 boutons avec le nom de l'île |
| v62 | Saison 2, île 4 : l'Île de la Musique (niveau 50), le rythme magique, grave ou aigu, la série « Instruments » |
| v63 | Saison 2, île 5 : le Jardin des Fées (niveau 56), de la graine à la fleur, les coccinelles, la série « Petites bêtes » ; carte du Ciel en serpentin |
| v64 | La pause qui tient : voile flouté, menu adulte, activité au choix, carte Pauses dans l'espace parents |
| v65 | Saison 2, île 6 : le Monde des Licornes (niveau 62), les potions de couleurs, le miroir magique ; grand final : Grisou compagnon, ✨ Grisou arc-en-ciel (Trésors), « Le Ciel des Rêves ✅ » |
| v66 | Espace parents : version du jeu et bouton « Chercher une mise à jour » ; version unique (`APP_VERSION`) écrite dans le cache par `npm run sync` ; service worker sans mélange d'anciens et de nouveaux fichiers |
| v66.1 | Cuisine étoilée (factory) : bun, tests en parallèle (18 s), oxlint et oxfmt, hooks, `AGENTS.md` ; prénoms nettoyés, hasard rejouable, enregistrement raté signalé à l'enfant et aux parents ; versions 66.x pour les livraisons sans track |
| v66.2 | Une seule fin de mission (`winSoon`, délais nommés) au lieu de 6 délais copiés-collés dans 33 mini-jeux |
| v66.3 | TypeScript vérifie le JavaScript du jeu (ADR 0003) |
| v66.4 | Lint complet : 7 règles de plus, 5 cycles d'imports cassés, sauvegarde illisible signalée |
| v66.5 | Handlers sans doublon (setHandler), compatibilité partout écrite |
| v66.6 | TypeScript strict sur la couche shared |
| v66.7 | TypeScript strict sur la couche entities |
| v66.8 | La place des décorations survit au redémarrage |
| v66.9 | TypeScript strict sur 8 slices de features, dessins des squishies dans leur fichier |
| v66.10 | TypeScript strict lot 2 de features (story → map) |
| v66.11 | TypeScript strict sur tout le jeu |
| v66.12 | un avatar importé ne peut plus injecter de HTML |
| v66.13 | une partie importée ne fait plus planter l'espace parents |
| v66.14 | en multijoueur, une paire ratée ou le temps écoulé passent la main |
| v66.15 | au rythme magique, Boumbo joue tout le rythme avant la victoire |
| v66.16 | dessins et paliers de la saison 2 dans leurs fichiers, max-lines 800 |
| v72 | le bilan de la semaine pour les parents |
| v73 | Squishies : des boîtes de rangement qui restent (idée de la joueuse) |
| v74 | erreurs expliquées : ajout des huit mini-jeux de la saison 3 |
| v78 | L'Île du Grand Concert (saison 3, île 5, grand final) : mini-jeux « Do, ré, mi » et « La mélodie », le xylophone d'or |

| v67 | Ouverture de la saison 3 « La Grande Expédition » (cachée jusqu'à la première île) |
| v68 | L'Île des Crayons (saison 3, île 1) : mini-jeux « Trace avec ton doigt » et « Mesure les crayons » |
| v69 | L'Île des Squishy Dumplings (saison 3, île 2) : mini-jeux « Les paniers de dix » et « La commande du chef » |
| v70 | L'Île des Coffres (saison 3, île 3) : mini-jeux « Le trésor raconté » et « Le code secret » |
| v71 | Le Monde des Chatouilles (saison 3, île 4) : mini-jeux « Le chemin de la plume » et « La phrase rigolote » |
| v75 | les souvenirs : révision espacée des questions ratées |
| v76 | Aller plus loin : classe du profil et défi étoile |
| v77 | une voix partout : tout texte s'écoute d'un toucher, les phrases ne se coupent plus |
| v78 | L'Île du Grand Concert : mini-jeux musicaux et xylophone d'or |
| v79 | une voix plus naturelle |
| v79.1 | test des saisons indépendant de la date |

---

## 💡 Boîte à idées (non triées)
- Coffre au trésor quotidien à ouvrir au lancement (en plus du coffre des missions)
- Le compagnon grandit ou gagne des accessoires avec la progression
- Nouveaux mondes : banquise, village des lutins, fond des océans
- Îles et mini-jeux écartés de la saison 3 le 22/11/2026, au profit des souhaits de la joueuse (les specs d'origine restent dans l'historique git) : Cité des Nuages (« Quel temps fait-il ? », « Le thermomètre »), Vallée des Dinosaures (« La frise du temps »), Fête Foraine (« La caisse du manège », « La roue de la chance »), Bibliothèque Magique (« Qui ? Où ? Quoi ? »), Station des Étoiles
- Une piste des nombres de 1 à 100 en ligne droite, où l'on dit le nombre de chaque case (la recherche montre un effet net sur le sens des nombres)
- Surligner chaque mot pendant que la voix le lit (peu coûteux, preuve faible)
- Un « livre des découvertes » qui garde les phrases à retenir des planètes et des autres jeux
- L'amitié avec les compagnons qui grandit (cœurs, souvenirs), comme avec les personnages des îles (hors périmètre de la v52)
- Espace parents : lire plus finement les statistiques (indices par jeu et par semaine, jeux réussis grâce à un indice) ; le bilan de la semaine (v67) dit déjà ce qui va bien et ce qui résiste, sans les indices
- Échanger des squishies entre frère et sœur (entre profils), hors périmètre de la v53
- Une mission du jour « Range une boîte de squishies » ou « Ouvre une boîte surprise »
- À observer (v57) : le rythme des îles (tous les 4 niveaux dans le Lagon, tous les 6 dans le Ciel) paraît-il équilibré ? Les cubes cachés du palier haut sont-ils compris ?
- À observer (v58) : les paquets de 10 (jusqu'à 50 jouets) se comptent-ils de 10 en 10, ou un par un ? Les coordonnées de l'étagère (« ligne rose, colonne étoile ») sont-elles comprises à l'oral seul ?
- À observer (v60) : le piège du palier 4 du gâteau (bon nombre de parts, mais inégales) est-il compris ? Le verre doseur sans tous les nombres (compter de 10 en 10) est-il trop difficile ?
- À observer (v62) : les jeux de musique sont-ils joués avec le son ? Le rythme caché (paliers 3-4) est-il trop dur à retenir ? Les cloches proches du palier 4 se distinguent-elles à l'oreille ?
- À observer (v63) : la chrysalide et le bouton de fleur sont-ils reconnus sur leurs dessins ? Compléter l'aile jusqu'à 10 points est-il trop long ?
- À observer (v65) : le grand final est-il trop long avant les cadeaux (3 phrases) ? Grisou est-il choisi comme compagnon ? Les initiales des potions aident-elles les enfants qui distinguent mal les couleurs ?
- À observer (v66) : sur l'iPad, le bouton « Chercher une mise à jour » trouve-t-il la nouvelle version juste après une fusion (délai de GitHub Pages, une dizaine de minutes) ?

---

## 📝 Notes de session
_(à remplir après chaque partie avec les enfants)_

| Date | Enfant | Ce qu'il a aimé | Ce qui a bloqué | Idée / demande |
|------|--------|-----------------|-----------------|----------------|
|      |        |                 |                 |                |
