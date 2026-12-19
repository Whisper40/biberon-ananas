# biberon-ananas

Je souhaite que tu prennes fortement exemple sur l'application "recipe-ananas" dans ../recipe-ananas.

Ensuite je veux que tu crée une nouvelle application, avec le même système de mise à jour.
Utilise le même design aussi.

Cette nouvelle application est une application d'enregistrement d'évenements pour bébé.
Sur cette on doit pouvoir enregistrer un évenement de type "allaitement/biberon/tirage de lait/poids/taille".
Avant toute chose il faut pouvoir créer un enfant, définir son nom/sexe/date de naissance.

Allaitement : On doit pouvoir renseigner une date de début automatiquement défini par défaut à la date et heure ou on est actuellement.
Ensuite on doit pouvoir sélectionner le sein concerné, le gauche, le droit ou les deux.
Et ensuite il doit y avoir un minuteur qui nous permet de le lancer puis de l'arrêter quand on a terminé. Quand on clique sur arrêter une popup de confirmation d'arret doit s'afficher.
Et ensuite un boutton sauvegarder pour enregistrer cet évenement.

Biberon : On doit pouvoir renseigner une date de début automatiquement défini par défaut à la date et heure ou on est actuellement. On doit avoir un selecteur de quantité bu en mL (de 10 à 300 mL avec une option N/A si jamais on en sait pas)
Et ensuite un boutton sauvegarder pour enregistrer cet évenement.

Tirage du lait : On doit pouvoir renseigner une date de début automatiquement défini par défaut à la date et heure ou on est actuellement.
Ensuite on doit pouvoir sélectionner le sein concerné, le gauche, le droit ou les deux.
Et ensuite il doit y avoir un minuteur qui nous permet de le lancer puis de l'arrêter quand on a terminé. Quand on clique sur arrêter une popup de confirmation d'arret doit s'afficher.
Et ensuite un boutton sauvegarder pour enregistrer cet évenement.

Poids : On doit pouvoir définir le poids de l'enfant en Kg puis sauvegarder.

taille : On doit pouvoir définir la taille en cm puis sauvegarder.

Ensuite il doit y avoir un onglet "Journal" défini sur la date du jour actuel par défaut qui permet le suivi dans chaque catégorie définie qui récapitule la liste des évenements à la date d'enregistrement ou la date de début de l'action (allaitement/biberon).

## Précisions validées

- L'application doit gérer plusieurs enfants et permettre de choisir l'enfant actif.
- Le sexe de l'enfant est choisi parmi « Fille » et « Garçon ».
- Les événements enregistrés peuvent être modifiés et supprimés depuis le journal.
- Pour l'allaitement et le tirage, l'heure de début et la durée peuvent être corrigées manuellement. Le minuteur sert à mesurer la durée.
- Lorsqu'on arrête le minuteur, une confirmation d'arrêt s'affiche. Après confirmation, un bouton permet de valider l'événement ; sa validation ouvre le journal filtré sur la catégorie correspondante. La confirmation d'arrêt seule n'enregistre pas l'événement.
- Le journal présente les événements par ordre chronologique, propose un filtre par catégorie et permet de consulter aujourd'hui ainsi que les jours passés.
- Le poids est saisi au centième de kilogramme (ex. 3,50 kg) et la taille au centimètre entier (ex. 52 cm). La date et l'heure de ces mesures correspondent à leur saisie.
- Tirage guidé : Démarrer enchaîne automatiquement 2 min de préparation puis 15 min de tirage, sans intervention. Une annonce vocale (court chant d’oiseau de 2 s, un coup de feu puis trois petits cris « kui kui kui » d’oiseau touché (4 s en tout, même niveau sonore que le chant, coup de feu 3 dB plus bas), puis synthèse vocale du téléphone, au volume du réveil, réglé selon le bruit ambiant : voir « Volume selon le bruit ambiant ») et une vibration préviennent à la fin de la préparation et à la fin du tirage (pas d’annonce intermédiaire). À la fin, le minuteur s’arrête seul et la durée (tirage seul, hors préparation) et l’heure de début du tirage sont renseignées ; il reste à valider la séance. Quitter l’écran pendant la séance ne l’interrompt pas : le minuteur et les annonces continuent, un bandeau en haut de l’application affiche le temps restant et ramène au tirage. Seul le bouton Arrêter (avec confirmation) annule la séance et ses alertes.
- Volume selon le bruit ambiant : le micro mesure le bruit (environ 1 s, rien n’est enregistré) au lancement du tirage, puis juste avant chaque annonce, même écran verrouillé, grâce à un service de premier plan de type micro qui dure le temps de la séance (sa notification est celle du temps restant). Volume du réveil pendant l’annonce, jour / nuit (23 h - 7 h) : calme (moins de 40 dB) 20 % / 15 %, normal (40 à 55 dB) 35 % / 20 %, bruyant (55 à 70 dB) 50 % / 30 %, très bruyant (plus de 70 dB) 70 % / 40 %, arrondi au cran du téléphone et jamais muet. Sans micro : 35 % le jour, 20 % la nuit. Le volume du réveil est rétabli après chaque annonce. Le chant d’oiseau est mixé au niveau de la voix (-20 LUFS). La notification et la vibration partent après la mesure pour ne pas la fausser. Le niveau mesuré et le volume choisi s’affichent sous le minuteur ; « Tester le son des annonces » joue une annonce d’essai au volume du moment.
- Tirage de nuit : un tirage lancé entre 1 h et 6 h du matin dure 10 min (au lieu de 15). Le reste du temps, 15 min.
- Couche : type d’événement avec date et heure (modifiables) et une catégorie parmi « Pipi », « Caca » et « Pipi + Caca ».
- Diversification alimentaire : type d’événement « Repas » (date et heure modifiables) avec un ou plusieurs aliments, l’accueil de chaque aliment (« Aimé », « Mitigé », « Refusé »), la texture (« Lisse », « Écrasé », « Petits morceaux », « Morceaux »), la quantité mangée en grammes (N/A possible) et une éventuelle réaction avec sa description. Au moins un aliment est requis.
- Catalogue d’aliments construit à partir de la table Ciqual de l’ANSES (tool/ciqual : foods.txt et generate.py), classé par catégorie, avec les allergènes réglementaires signalés. On peut créer ses propres aliments ; ils sont inclus dans la sauvegarde.
- Onglet « Diversité » : nombre d’aliments goûtés sur le catalogue, allergènes introduits, progression par catégorie, recherche et filtres (tous, goûtés, à découvrir, allergènes, réactions). Chaque aliment affiche son nombre d’essais, la dernière date et le dernier accueil ; sa fiche montre l’historique et permet d’ajouter un repas avec cet aliment.
