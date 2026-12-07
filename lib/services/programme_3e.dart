/// Le programme de 3e (année 2026-2027, brevet de juin 2027), en grands sujets,
/// pour l'écran « Programme de 3e ».
///
/// Sources : document « Ce que votre enfant va apprendre en 3e » (education.gouv.fr,
/// année 2026/2027), programmes du cycle 4 (BO n°30 du 26 juillet 2018 et suivants),
/// page « Les programmes du collège » (education.gouv.fr, novembre 2026), et la base
/// déjà embarquée dans assets/programme/ (recherches du 5/12/2026).
///
/// ⚠️ Rien ici n'est envoyé à l'IA en entier (ça coûterait cher) : quand Nanon
/// touche un bouton, seuls le titre du chapitre et ses notions partent dans la question.
library;

class Chapitre {
  final String titre;
  final String resume; // une phrase : de quoi ça parle
  final List<String> notions; // ce qu'il faut savoir / savoir faire
  const Chapitre(this.titre, this.resume, this.notions);
}

class Matiere {
  final String id, nom, emoji;
  final String intro; // l'esprit de la matière en 3e
  final String brevet; // comment elle compte au brevet ('' si pas d'épreuve écrite)
  final List<Chapitre> chapitres;
  const Matiere({
    required this.id,
    required this.nom,
    required this.emoji,
    required this.intro,
    this.brevet = '',
    required this.chapitres,
  });
}

const programme3e = <Matiere>[
  // ---------------------------------------------------------------- MATHS
  Matiere(
    id: 'maths',
    nom: 'Maths',
    emoji: '📐',
    intro: 'Calculer avec méthode, raisonner et démontrer, résoudre des problèmes du quotidien. '
        'En 3e, on applique encore le programme du cycle 4 (le nouveau programme n\'arrive en 3e qu\'en 2028).',
    brevet: 'Épreuve de 2 h sur 20 : partie 1 « automatismes » (20 min, sans calculatrice), '
        'partie 2 « raisonnement et problèmes » (1 h 40, avec calculatrice). Lundi 28 juin 2027.',
    chapitres: [
      Chapitre('Nombres, fractions et puissances', 'Calculer juste avec tous les nombres du collège.', [
        'Nombres relatifs et priorités opératoires',
        'Fractions : simplifier au maximum, calculer',
        'Puissances de 10 (y compris négatives), notation scientifique',
        'Racines carrées (ex. √81 = 9)',
      ]),
      Chapitre('Arithmétique', 'Diviseurs, multiples et nombres premiers.', [
        'Critères de divisibilité par 2, 3, 5, 9, 10',
        'Nombres premiers, décomposition en facteurs premiers',
        'Fraction irréductible',
        'Problèmes de partage, engrenages…',
      ]),
      Chapitre('Calcul littéral', 'Calculer avec des lettres pour prouver et modéliser.', [
        'Développer (simple et double distributivité)',
        'Factoriser, identité a² − b² = (a − b)(a + b)',
        'Identités remarquables, ex. (a + b)² = a² + 2ab + b²',
        'Prouver une propriété avec des lettres',
      ]),
      Chapitre('Équations', 'Trouver l\'inconnue et mettre un problème en équation.', [
        'Équation du premier degré',
        'Équation produit nul',
        'Équation x² = a',
        'Mettre un problème en équation',
      ]),
      Chapitre('Fonctions', 'Décrire une situation par une fonction.', [
        'Image, antécédent, notations f(x) et x ↦ f(x)',
        'Tableau de valeurs, courbe, programme de calcul',
        'Fonctions linéaires et affines, leurs droites',
        'Lire un graphique',
      ]),
      Chapitre('Proportionnalité et pourcentages', 'Comparer des offres, appliquer des évolutions.', [
        'Quatrième proportionnelle, ratio',
        'Pourcentages : −20 % = ×0,8 ; +5 % = ×1,05',
        'Choisir l\'offre commerciale la plus intéressante',
        'Échelles, vitesses, grandeurs composées',
      ]),
      Chapitre('Statistiques et probabilités', 'Lire des données et calculer des chances.', [
        'Moyenne, médiane, étendue',
        'Histogramme, diagrammes',
        'Probabilités avec deux tirages (tableau à double entrée)',
        'Ex. deux dés : probabilité de faire deux 6 = 1/36',
      ]),
      Chapitre('Pythagore, Thalès et triangles semblables', 'Calculer des longueurs et démontrer.', [
        'Théorème de Pythagore et sa réciproque',
        'Théorème de Thalès et sa réciproque (triangles emboîtés, papillon)',
        'Triangles semblables',
        'Ex. mesurer un arbre grâce à son ombre',
      ]),
      Chapitre('Trigonométrie', 'Cosinus, sinus et tangente dans le triangle rectangle.', [
        'SOH CAH TOA',
        'Calculer une longueur',
        'Calculer un angle',
      ]),
      Chapitre('Transformations et agrandissements', 'Bouger, tourner, agrandir une figure.', [
        'Symétries, translation, rotation, homothétie',
        'Rosaces et frises',
        'Agrandir/réduire de k : aires × k², volumes × k³',
      ]),
      Chapitre('Espace, volumes et repérage', 'Solides, sphère et coordonnées sur le globe.', [
        'Volumes : prisme, cylindre, pyramide, cône, boule',
        'Sections de solides',
        'Latitude et longitude (ex. situer Paris et Sydney)',
        'Conversions d\'unités (1 L = 1 dm³)',
      ]),
      Chapitre('Algorithmique (Scratch)', 'Écrire et corriger un programme.', [
        'Variables, boucles, conditions',
        'Événements, blocs personnalisés',
        'Lire un script et dire ce qu\'il fait',
      ]),
    ],
  ),

  // ---------------------------------------------------------------- FRANÇAIS
  Matiere(
    id: 'francais',
    nom: 'Français',
    emoji: '📖',
    intro: 'Lire au moins 6 œuvres complètes, de l\'Antiquité à nos jours, et écrire des textes clairs et justes. '
        'Quatre grandes entrées structurent l\'année.',
    brevet: 'Épreuve de 3 h sur 100 points : travail sur un texte (grammaire + compréhension), '
        'dictée, puis rédaction (imagination ou réflexion). Jeudi 24 juin 2027.',
    chapitres: [
      Chapitre('Se raconter, se représenter', 'L\'écriture de soi : autobiographie et autoportrait.', [
        'Autobiographie, roman autobiographique, mémoires',
        'Journaux intimes, correspondances',
        'Pourquoi et comment on se raconte',
        'Autoportraits en peinture ou en photo',
      ]),
      Chapitre('Dénoncer les travers de la société', 'La satire : faire rire pour critiquer.', [
        'Poésie satirique, fable, conte philosophique, pamphlet',
        'Ironie, exagération, caricature',
        'Dessins de presse, BD',
      ]),
      Chapitre('Visions poétiques du monde', 'La poésie, du romantisme à nos jours.', [
        'Prose poétique et poèmes',
        'Images, sonorités, rythme',
        'Liens avec la peinture de paysage',
      ]),
      Chapitre('Agir dans la cité : individu et pouvoir', 'Des œuvres du XXe siècle face à l\'Histoire.', [
        'Guerres mondiales, totalitarismes, résistance',
        'Engagement et témoignage',
        'Tragédie et littérature engagée',
      ]),
      Chapitre('Progrès et rêves scientifiques', 'Science-fiction et récits d\'anticipation.', [
        'Romans et nouvelles de science-fiction',
        'La figure du savant',
        'Imaginer les futurs possibles',
      ]),
      Chapitre('Grammaire : la phrase complexe', 'Analyser les propositions.', [
        'Juxtaposition, coordination, subordination',
        'Subordonnées relatives, conjonctives, interrogatives indirectes',
        'Nature et fonction des subordonnées',
        'Fonctions : sujet, COD, COI, attribut, compléments circonstanciels',
      ]),
      Chapitre('Conjugaison et valeurs des temps', 'Tous les modes et ce qu\'ils expriment.', [
        'Indicatif, conditionnel, subjonctif, impératif',
        'Valeurs du présent, imparfait, passé simple',
        'Concordance avec « si »',
        'Voix active et passive, ses effets',
      ]),
      Chapitre('Orthographe et accords', 'Écrire sans fautes, même dans les cas difficiles.', [
        'Accord sujet-verbe (sujet éloigné, inversé…)',
        'Accord du participe passé (être, avoir + COD avant)',
        'Homophones grammaticaux',
        'Savoir expliquer ses accords',
      ]),
      Chapitre('Vocabulaire, figures de style et registres', 'Les outils pour analyser un texte.', [
        'Champ lexical, connotation, niveaux de langue',
        'Métaphore, comparaison, personnification, hyperbole…',
        'Registres : comique, lyrique, satirique, tragique…',
        'Discours direct, indirect, indirect libre',
      ]),
      Chapitre('Rédaction', 'Les deux sujets du brevet.', [
        'Sujet d\'imagination : respecter la consigne et le texte de départ',
        'Sujet de réflexion : thèse, arguments, exemples',
        'Organiser ses idées, connecteurs logiques',
        'Se relire',
      ]),
    ],
  ),

  // ---------------------------------------------------------------- HISTOIRE
  Matiere(
    id: 'histoire',
    nom: 'Histoire',
    emoji: '🏛️',
    intro: 'Le XXe siècle : les deux guerres mondiales, le monde depuis 1945 et la France depuis la Libération.',
    brevet: 'Épreuve d\'histoire-géo-EMC de 2 h (vendredi 25 juin 2027) : analyse de documents, '
        'développement construit (20 lignes minimum), repères, puis EMC.',
    chapitres: [
      Chapitre('Civils et militaires dans la Première Guerre mondiale', '1914-1918 : une guerre totale.', [
        'Violence de masse, Verdun, tranchées',
        'Mobilisation des civils, génocide des Arméniens',
        'Révolution russe de 1917',
      ]),
      Chapitre('Démocraties fragilisées et totalitarismes', 'L\'entre-deux-guerres.', [
        'Crise de 1929',
        'Régimes totalitaires : URSS de Staline, Allemagne nazie',
        'Le Front populaire en France',
      ]),
      Chapitre('La Deuxième Guerre mondiale, une guerre d\'anéantissement', '1939-1945.', [
        'Guerre mondiale et violences de masse',
        'Génocide des Juifs et des Tsiganes',
        'Bombe atomique, bilan',
      ]),
      Chapitre('La France défaite et occupée', '1940-1945 : Vichy, collaboration, Résistance.', [
        'Défaite de 1940, régime de Vichy',
        'Collaboration',
        'Résistance intérieure et France libre (de Gaulle)',
        'Libération',
      ]),
      Chapitre('Indépendances et nouveaux États', 'La décolonisation.', [
        'Indépendance de l\'Inde',
        'Guerre d\'Algérie',
        'Construction de nouveaux États',
      ]),
      Chapitre('Un monde bipolaire : la guerre froide', '1947-1991.', [
        'États-Unis contre URSS',
        'Berlin, crise de Cuba',
        'Fin de la guerre froide, chute du mur (1989)',
      ]),
      Chapitre('Le projet européen', 'De la CECA à l\'Union européenne.', [
        'Étapes de la construction européenne',
        'Élargissements',
        'Ce que fait l\'UE',
      ]),
      Chapitre('Enjeux et conflits depuis 1989', 'Un monde plus instable.', [
        'Nouveaux conflits',
        'Terrorisme (11 septembre 2001)',
        'Puissances et tensions actuelles',
      ]),
      Chapitre('1944-1947 : refonder la République', 'La reconstruction démocratique.', [
        'Programme du CNR',
        'Droit de vote des femmes (1944)',
        'Sécurité sociale, IVe République',
      ]),
      Chapitre('La Ve République', 'De de Gaulle à la cohabitation.', [
        'Constitution de 1958',
        'République gaullienne',
        'Alternance (1981) et cohabitations',
      ]),
      Chapitre('Femmes et hommes de 1950 à 1980', 'Une société qui change.', [
        'Place des femmes, lois Neuwirth et Veil',
        'Jeunesse, consommation',
        'Immigration et travail',
      ]),
    ],
  ),

  // ---------------------------------------------------------------- GÉOGRAPHIE
  Matiere(
    id: 'geo',
    nom: 'Géographie',
    emoji: '🗺️',
    intro: 'La France d\'aujourd\'hui : ses villes, ses espaces productifs et ruraux, son aménagement, '
        'sa place dans l\'Union européenne et dans le monde.',
    brevet: 'Dans l\'épreuve d\'histoire-géo-EMC : documents, croquis ou carte à compléter, repères à localiser.',
    chapitres: [
      Chapitre('Les aires urbaines', 'Une nouvelle géographie de la France mondialisée.', [
        'Centre, banlieue, périurbain',
        'Métropoles, mobilités domicile-travail',
        'Étalement urbain',
      ]),
      Chapitre('Les espaces productifs', 'Industrie, agriculture, services, tourisme.', [
        'Espaces industriels et leurs évolutions',
        'Espaces agricoles',
        'Espaces de services et d\'affaires',
      ]),
      Chapitre('Les espaces de faible densité', 'Campagnes, montagnes et leurs atouts.', [
        'Espaces ruraux, montagnes',
        'Atouts et difficultés',
        'Tourisme peu urbanisé',
      ]),
      Chapitre('Aménager le territoire', 'Réduire les inégalités entre territoires.', [
        'Qui aménage : État, régions, communes, UE',
        'Transports, numérique, services publics',
        'Ex. un aménagement près de chez toi',
      ]),
      Chapitre('Les territoires ultramarins', 'La France d\'outre-mer.', [
        'Atouts : espaces maritimes, biodiversité',
        'Contraintes : éloignement, risques',
      ]),
      Chapitre('L\'Union européenne', 'Un territoire de référence et d\'appartenance.', [
        'États membres, frontières, espace Schengen, euro',
        'Contrastes entre régions',
      ]),
      Chapitre('La France et l\'Europe dans le monde', 'Puissance et influence.', [
        'Puissance économique, culturelle, diplomatique',
        'Francophonie, ZEE',
        'Place dans la mondialisation',
      ]),
    ],
  ),

  // ---------------------------------------------------------------- EMC
  Matiere(
    id: 'emc',
    nom: 'EMC',
    emoji: '⚖️',
    intro: 'Enseignement moral et civique, nouveau programme en 3e depuis 2026 : « Faire vivre la démocratie ».',
    brevet: 'Sous-épreuve d\'EMC sur 20 points, dans l\'épreuve d\'histoire-géo (exercice à partir de documents).',
    chapitres: [
      Chapitre('Les règles du jeu démocratique', 'Comment fonctionne la République.', [
        'Constitution de la Ve République',
        'Séparation des pouvoirs, fabrication d\'une loi',
        'Laïcité de l\'État',
        'Institutions européennes, citoyenneté européenne',
      ]),
      Chapitre('L\'opinion publique', 'S\'informer sans se faire manipuler.', [
        'Opinion publique et débat',
        'Information, désinformation, complotisme',
        'Réseaux sociaux : avantages et pièges',
      ]),
      Chapitre('L\'engagement', 'Agir comme citoyen.', [
        'Élections et référendum',
        'Engagement politique, associatif, syndical',
        'Transition écologique, responsabilité',
        'Ex. suivre les élections du printemps 2027',
      ]),
    ],
  ),

  // ---------------------------------------------------------------- PHYSIQUE-CHIMIE
  Matiere(
    id: 'pc',
    nom: 'Physique-chimie',
    emoji: '⚗️',
    intro: 'La matière, les mouvements, l\'énergie et les signaux. Programme de cycle 4 : le brevet peut porter sur la 5e et la 4e aussi.',
    brevet: 'Épreuve de sciences de 1 h (lundi 28 juin 2027) sur deux disciplines parmi physique-chimie, SVT et technologie. '
        'Les deux sont annoncées environ deux mois avant.',
    chapitres: [
      Chapitre('Atomes, ions et molécules', 'De quoi est faite la matière.', [
        'Atome : noyau et électrons',
        'Ions, formules chimiques',
        'Origine de la matière dans l\'Univers',
      ]),
      Chapitre('Acides, bases et pH', 'Les produits du quotidien.', [
        'Mesurer le pH : acide, neutre, basique',
        'Réaction d\'un acide avec un métal',
        'Tests d\'identification (ions, gaz)',
        'Sécurité',
      ]),
      Chapitre('Transformations chimiques', 'Réactifs, produits, conservation.', [
        'Équation de réaction',
        'Conservation de la masse',
        'Corps purs et mélanges, masse volumique',
      ]),
      Chapitre('Mouvement et forces', 'Décrire un mouvement et ses causes.', [
        'Vitesse : v = d / t',
        'Représenter une force (flèche)',
        'Poids et masse : P = m × g',
        'Interaction gravitationnelle',
      ]),
      Chapitre('Énergie', 'Formes, conversions et conservation.', [
        'Énergie cinétique : Ec = ½ m v²',
        'Énergie de position, conversions',
        'Chaîne énergétique',
      ]),
      Chapitre('Électricité', 'Tension, courant et consommation.', [
        'Loi d\'Ohm : U = R × I',
        'Puissance : P = U × I',
        'Énergie : E = P × t (kWh sur la facture)',
      ]),
      Chapitre('Signaux lumineux et sonores', 'Observer et communiquer.', [
        'Vitesse du son et de la lumière',
        'Fréquence, sons audibles',
        'Signaux pour communiquer',
      ]),
    ],
  ),

  // ---------------------------------------------------------------- SVT
  Matiere(
    id: 'svt',
    nom: 'SVT',
    emoji: '🧬',
    intro: 'Le vivant, le corps humain et la planète : génétique, évolution, santé, climat.',
    brevet: 'Peut faire partie de l\'épreuve de sciences (1 h, deux disciplines sur trois, annoncées environ deux mois avant).',
    chapitres: [
      Chapitre('Génétique : ADN et gènes', 'Pourquoi nous sommes tous différents.', [
        'Chromosomes, gènes, allèles',
        'ADN et diversité des individus',
        'Division cellulaire, reproduction sexuée',
      ]),
      Chapitre('Évolution des espèces', 'Les arguments de l\'évolution.', [
        'Fossiles, parentés',
        'Sélection naturelle',
        'Biodiversité',
      ]),
      Chapitre('Digestion et nutrition', 'Ce que deviennent les aliments.', [
        'Tube digestif, enzymes',
        'Absorption des nutriments',
        'Microbiote',
      ]),
      Chapitre('Défenses de l\'organisme', 'Le système immunitaire.', [
        'Micro-organismes, infection',
        'Réactions immunitaires',
        'Vaccins, antibiotiques',
      ]),
      Chapitre('Système nerveux', 'Comment le corps réagit.', [
        'Message nerveux, cerveau',
        'Effets de certaines substances',
        'Sommeil et santé',
      ]),
      Chapitre('Climat, biodiversité et activités humaines', 'Agir pour la planète.', [
        'Effet de serre, changement climatique',
        'Impact des activités humaines',
        'Gestes responsables',
      ]),
      Chapitre('La Terre, planète active', 'Séismes, volcans, ressources.', [
        'Tectonique des plaques',
        'Risques naturels',
        'Ressources et environnement',
      ]),
    ],
  ),

  // ---------------------------------------------------------------- TECHNOLOGIE
  Matiere(
    id: 'techno',
    nom: 'Technologie',
    emoji: '⚙️',
    intro: 'Comprendre et concevoir des objets techniques. Nouveau programme (2024), appliqué en 3e pour la première fois en 2026-2027.',
    brevet: 'Peut faire partie de l\'épreuve de sciences (1 h, deux disciplines sur trois).',
    chapitres: [
      Chapitre('Objets et usages', 'Choisir un objet intelligemment.', [
        'Performances, coût, indice de réparabilité',
        'Évolution des objets',
        'Impact environnemental',
      ]),
      Chapitre('Chaîne d\'énergie, chaîne d\'information', 'Ce qui se passe à l\'intérieur.', [
        'Schéma du trajet de l\'énergie',
        'Capteurs, traitement, actionneurs',
        'Dépanner un objet',
      ]),
      Chapitre('Données et réseaux', 'Comment circule l\'information.', [
        'Numériser, stocker, transmettre',
        'Réseaux, adresses, Internet',
      ]),
      Chapitre('Programmer', 'Des blocs au code.', [
        'Algorithme',
        'Programme par blocs puis lignes de code',
        'Tester et corriger',
      ]),
      Chapitre('Concevoir et réaliser', 'Répondre à un besoin.', [
        'Cahier des charges',
        'Prototype, simulation, tests',
      ]),
    ],
  ),

  // ---------------------------------------------------------------- LANGUES
  Matiere(
    id: 'langues',
    nom: 'Langues vivantes',
    emoji: '🌍',
    intro: 'LV1 et LV2 : un lexique plus précis pour nuancer, raconter, expliquer et argumenter. '
        'Objectif de fin de 3e : niveau A2 à B1 selon la langue.',
    chapitres: [
      Chapitre('Langages', 'Les langues, les médias, les arts.', [
        'Expressions et nuances',
        'Médias et réseaux',
      ]),
      Chapitre('École et société', 'La vie des jeunes ailleurs.', [
        'Système scolaire, vie quotidienne',
        'Enjeux de société',
      ]),
      Chapitre('Voyages et migrations', 'Partir, arriver, s\'installer.', [
        'Récits de voyage',
        'Migrations d\'hier et d\'aujourd\'hui',
      ]),
      Chapitre('Rencontres avec d\'autres cultures', 'S\'ouvrir au monde.', [
        'Traditions, fêtes, personnalités',
        'Préjugés et dialogue',
      ]),
      Chapitre('Outils pour argumenter', 'La grammaire qui sert.', [
        'Connecteurs, donner son avis',
        'Temps du passé, futur, conditionnel',
        'Comparer, nuancer',
      ]),
    ],
  ),

  // ---------------------------------------------------------------- ARTS
  Matiere(
    id: 'arts',
    nom: 'Arts & histoire des arts',
    emoji: '🎨',
    intro: 'Arts plastiques, éducation musicale et histoire des arts : développer son style et relier les œuvres à leur époque. '
        'Utile aussi pour l\'oral du brevet.',
    chapitres: [
      Chapitre('Art contemporain et art engagé', 'L\'art qui fait réfléchir.', [
        'Enjeux : engagement, nouvelles technologies',
        'Relier une œuvre à son contexte',
      ]),
      Chapitre('Les arts entre liberté et propagande (1910-1945)', 'En lien avec l\'histoire.', [
        'Art et guerres mondiales',
        'Avant-gardes, art dégénéré, propagande',
      ]),
      Chapitre('Musique : comparer des styles', 'Écouter et commenter.', [
        'Styles, instruments, époques',
        'Projet musical : créer ou interpréter',
      ]),
      Chapitre('Présenter une œuvre', 'Décrire, analyser, interpréter.', [
        'Décrire avec le bon vocabulaire',
        'Analyser, puis donner son avis argumenté',
      ]),
    ],
  ),

  // ---------------------------------------------------------------- MÉTHODES
  Matiere(
    id: 'methodes',
    nom: 'Méthodes & brevet',
    emoji: '🎯',
    intro: 'Les savoir-faire qui servent partout : rédiger, analyser un document, présenter à l\'oral.',
    brevet: 'Note finale = 40 % contrôle continu + 60 % épreuves finales. Il faut 10/20. '
        'Écrits les 24, 25 et 28 juin 2027 ; oral au collège.',
    chapitres: [
      Chapitre('Rédiger un développement construit', 'Au moins 20 lignes bien organisées.', [
        'Introduction, parties, conclusion',
        'Une idée générale + un exemple précis par partie',
        'Connecteurs logiques',
      ]),
      Chapitre('Analyser un document', 'Le confronter à ses connaissances.', [
        'Nature, auteur, date, contexte',
        'Prélever, expliquer, critiquer',
      ]),
      Chapitre('L\'oral du brevet', 'Présenter un projet de façon claire et vivante.', [
        'Exposé puis entretien',
        'Structurer, regarder le jury',
        'Préparer les questions',
      ]),
      Chapitre('S\'organiser pour réviser', 'Un plan jusqu\'en juin.', [
        'Planning, fiches, sujets blancs',
        'Mémoriser efficacement',
        'Gérer le stress',
      ]),
    ],
  ),
];
