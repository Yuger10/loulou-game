/* ---------- Les squishies à collectionner (v53) : le catalogue ----------
   Idée de la joueuse principale : « un système de squishies qu'on range
   dans des boîtes ». Comme les vrais (voir conductor/research-squishies.md) :
   des boîtes surprises, des séries à compléter, trois raretés (commun, rare,
   et ✨ pailleté).

   Ce fichier ne contient QUE des données : la logique (boîtes, tirage,
   échange, rangement) est dans js/features/squishies/. Une série est une
   simple entrée de SQUISHY_SERIES, et ses modèles des entrées de SQUISHIES :
   les futurs mondes (Boîtes, Licornes) ajouteront la leur sans toucher à la
   logique.

   Chaque modèle a trois attributs qui servent au tri des boîtes de
   rangement (couleur, forme, taille) :
     color   une couleur du mini-jeu Formes (SQ_COLORS : rose, bleu, jaune,
             vert, violet, orange) : la couleur dominante du corps
     shape   la forme du corps : 'rond', 'ovale' ou 'carre' (carré arrondi)
     size    'petit' ou 'grand' */
import { SQUISHIES_S3 } from './squishies-s3.js';

/**
 * Une série : `world` = elle n'apparaît qu'une fois cette île ouverte (saison 2).
 * @typedef {{ name: string, emoji: string, world?: string }} SquishySeries
 */
/**
 * Un modèle de squishy ; `how` (trésors seulement) dit comment l'obtenir.
 * @typedef {{
 *   series: string,
 *   name: string,
 *   say: string,
 *   rarity: string,
 *   color: string,
 *   shape: string,
 *   size: string,
 *   how?: string,
 * }} Squishy
 */
// `world` : la série n'apparaît qu'une fois cette île ouverte (saison 2)
/** @type {Record<string, SquishySeries>} */
const SQUISHY_SERIES = {
  capy: { name: 'Capybaras', emoji: '🦫' },
  desserts: { name: 'Desserts', emoji: '🍩' },
  animaux: { name: 'Animaux', emoji: '🐾' },
  boites: { name: 'Boîtes', emoji: '📦', world: 'boites' }, // le Monde des Boîtes (v55)
  jouets: { name: 'Jouets doux', emoji: '🧸', world: 'jouets' }, // le Coffre aux Jouets Doux
  bonbons: { name: 'Bonbons', emoji: '🍬', world: 'bonbons' }, // le Royaume des Bonbons
  instruments: { name: 'Instruments', emoji: '🎺', world: 'musique' }, // l'Île de la Musique
  petitesbetes: { name: 'Petites bêtes', emoji: '🐞', world: 'jardin' }, // le Jardin des Fées
  licornes: { name: 'Licornes', emoji: '🦄', world: 'licornes' }, // le Royaume Arc-en-ciel
  papeterie: { name: 'Papeterie', emoji: '✏️', world: 'crayons' }, // l'Île des Crayons (saison 3)
  dumplings: { name: 'Dumplings', emoji: '🥟', world: 'dumplings' }, // l'Île des Squishy Dumplings (saison 3)
  coffres: { name: 'Coffres', emoji: '🔐', world: 'coffres' }, // l'Île des Coffres (saison 3)
  guilis: { name: 'Guilis', emoji: '🪶', world: 'chatouilles' }, // le Monde des Chatouilles (saison 3)
  concert: { name: 'Concert', emoji: '🎼', world: 'concert' }, // l'Île du Grand Concert (saison 3)
};
const SQUISHY_SERIES_ORDER = [
  'capy',
  'desserts',
  'animaux',
  'boites',
  'jouets',
  'bonbons',
  'instruments',
  'petitesbetes',
  'licornes',
  'papeterie',
  'dumplings',
  'coffres',
  'guilis',
  'concert',
];

// les trois raretés, et leur chance au tirage (voir openSquishyBox)
/** @type {Record<string, { name: string, chance: number }>} */
const SQUISHY_RARITY = {
  commun: { name: 'commun', chance: 0.7 },
  rare: { name: 'rare', chance: 0.25 },
  brille: { name: 'pailleté', chance: 0.05 },
};

// `say` : ce que dit la voix à l'ouverture (« Un capy fraise ! »)
/** @type {Record<string, Squishy>} */
const SQUISHIES = {
  // 🦫 Capybaras
  'capy-fraise': {
    series: 'capy',
    name: 'Capy fraise',
    say: 'un capy fraise',
    rarity: 'commun',
    color: 'rose',
    shape: 'carre',
    size: 'grand',
  },
  'capy-orange': {
    series: 'capy',
    name: 'Capy orange',
    say: 'un capy orange',
    rarity: 'commun',
    color: 'orange',
    shape: 'ovale',
    size: 'petit',
  },
  'capy-dodo': {
    series: 'capy',
    name: 'Capy dodo',
    say: 'un capy dodo',
    rarity: 'commun',
    color: 'bleu',
    shape: 'ovale',
    size: 'grand',
  },
  'capy-bain': {
    series: 'capy',
    name: 'Capy au bain',
    say: 'un capy au bain',
    rarity: 'commun',
    color: 'jaune',
    shape: 'rond',
    size: 'petit',
  },
  'capy-pyjama': {
    series: 'capy',
    name: 'Capy pyjama',
    say: 'un capy pyjama',
    rarity: 'rare',
    color: 'violet',
    shape: 'carre',
    size: 'grand',
  },
  'capy-dore': {
    series: 'capy',
    name: 'Capy doré',
    say: 'un capy doré',
    rarity: 'brille',
    color: 'jaune',
    shape: 'carre',
    size: 'grand',
  },
  // 🍩 Desserts
  donut: {
    series: 'desserts',
    name: 'Donut',
    say: 'un donut',
    rarity: 'commun',
    color: 'rose',
    shape: 'rond',
    size: 'grand',
  },
  mochi: {
    series: 'desserts',
    name: 'Mochi',
    say: 'un mochi',
    rarity: 'commun',
    color: 'vert',
    shape: 'rond',
    size: 'petit',
  },
  cupcake: {
    series: 'desserts',
    name: 'Cupcake',
    say: 'un cupcake',
    rarity: 'commun',
    color: 'bleu',
    shape: 'carre',
    size: 'grand',
  },
  glace: {
    series: 'desserts',
    name: 'Glace',
    say: 'une glace',
    rarity: 'commun',
    color: 'vert',
    shape: 'rond',
    size: 'petit',
  },
  macaron: {
    series: 'desserts',
    name: 'Macaron',
    say: 'un macaron',
    rarity: 'rare',
    color: 'violet',
    shape: 'ovale',
    size: 'petit',
  },
  'gateau-arc': {
    series: 'desserts',
    name: 'Gâteau arc-en-ciel',
    say: 'un gâteau arc-en-ciel',
    rarity: 'brille',
    color: 'rose',
    shape: 'carre',
    size: 'grand',
  },
  // 🐾 Animaux
  chat: {
    series: 'animaux',
    name: 'Chat',
    say: 'un chat',
    rarity: 'commun',
    color: 'orange',
    shape: 'rond',
    size: 'grand',
  },
  pingouin: {
    series: 'animaux',
    name: 'Pingouin',
    say: 'un pingouin',
    rarity: 'commun',
    color: 'bleu',
    shape: 'ovale',
    size: 'petit',
  },
  lapin: {
    series: 'animaux',
    name: 'Lapin',
    say: 'un lapin',
    rarity: 'commun',
    color: 'rose',
    shape: 'ovale',
    size: 'petit',
  },
  poussin: {
    series: 'animaux',
    name: 'Poussin',
    say: 'un poussin',
    rarity: 'commun',
    color: 'jaune',
    shape: 'rond',
    size: 'petit',
  },
  grenouille: {
    series: 'animaux',
    name: 'Grenouille',
    say: 'une grenouille',
    rarity: 'rare',
    color: 'vert',
    shape: 'ovale',
    size: 'grand',
  },
  'chat-holo': {
    series: 'animaux',
    name: 'Chat holographique',
    say: 'un chat holographique',
    rarity: 'brille',
    color: 'violet',
    shape: 'rond',
    size: 'grand',
  },
  // 📦 Boîtes (saison 2, le Monde des Boîtes, v55)
  'chat-boite': {
    series: 'boites',
    name: 'Chat dans la boîte',
    say: 'un chat dans la boîte',
    rarity: 'commun',
    color: 'orange',
    shape: 'carre',
    size: 'grand',
  },
  'robot-carton': {
    series: 'boites',
    name: 'Robot carton',
    say: 'un robot carton',
    rarity: 'commun',
    color: 'bleu',
    shape: 'carre',
    size: 'grand',
  },
  cadeau: {
    series: 'boites',
    name: 'Cadeau surprise',
    say: 'un cadeau surprise',
    rarity: 'commun',
    color: 'rose',
    shape: 'carre',
    size: 'petit',
  },
  colis: {
    series: 'boites',
    name: 'Petit colis',
    say: 'un petit colis',
    rarity: 'commun',
    color: 'jaune',
    shape: 'carre',
    size: 'petit',
  },
  pop: {
    series: 'boites',
    name: 'Pop',
    say: 'Pop, le diablotin à ressort',
    rarity: 'rare',
    color: 'vert',
    shape: 'rond',
    size: 'petit',
  },
  'boite-doree': {
    series: 'boites',
    name: 'Boîte dorée',
    say: 'une boîte dorée',
    rarity: 'brille',
    color: 'jaune',
    shape: 'carre',
    size: 'grand',
  },
  // 🧸 Jouets doux (saison 2, le Coffre aux Jouets Doux)
  'ourson-guimauve': {
    series: 'jouets',
    name: 'Ourson guimauve',
    say: 'un ourson guimauve',
    rarity: 'commun',
    color: 'rose',
    shape: 'rond',
    size: 'grand',
  },
  'lapin-mochi': {
    series: 'jouets',
    name: 'Lapin mochi',
    say: 'un lapin mochi',
    rarity: 'commun',
    color: 'violet',
    shape: 'ovale',
    size: 'petit',
  },
  'poulpe-mou': {
    series: 'jouets',
    name: 'Poulpe tout mou',
    say: 'un poulpe tout mou',
    rarity: 'commun',
    color: 'bleu',
    shape: 'rond',
    size: 'grand',
  },
  'grenouille-sauteuse': {
    series: 'jouets',
    name: 'Grenouille sauteuse',
    say: 'une grenouille sauteuse',
    rarity: 'commun',
    color: 'vert',
    shape: 'ovale',
    size: 'petit',
  },
  nougat: {
    series: 'jouets',
    name: 'Nougat',
    say: "Nougat, l'ourson du coffre",
    rarity: 'rare',
    color: 'orange',
    shape: 'carre',
    size: 'grand',
  },
  'ourson-arc': {
    series: 'jouets',
    name: 'Ourson arc-en-ciel',
    say: 'un ourson arc-en-ciel',
    rarity: 'brille',
    color: 'jaune',
    shape: 'rond',
    size: 'grand',
  },
  // 🍬 Bonbons (saison 2, le Royaume des Bonbons)
  'sucette-spirale': {
    series: 'bonbons',
    name: 'Sucette spirale',
    say: 'une sucette spirale',
    rarity: 'commun',
    color: 'rose',
    shape: 'rond',
    size: 'grand',
  },
  berlingot: {
    series: 'bonbons',
    name: 'Berlingot',
    say: 'un berlingot',
    rarity: 'commun',
    color: 'bleu',
    shape: 'carre',
    size: 'petit',
  },
  guimauve: {
    series: 'bonbons',
    name: 'Guimauve',
    say: 'une guimauve',
    rarity: 'commun',
    color: 'vert',
    shape: 'ovale',
    size: 'grand',
  },
  dragee: {
    series: 'bonbons',
    name: 'Dragée',
    say: 'une dragée',
    rarity: 'commun',
    color: 'violet',
    shape: 'ovale',
    size: 'petit',
  },
  praline: {
    series: 'bonbons',
    name: 'Praline',
    say: 'Praline, la reine pâtissière',
    rarity: 'rare',
    color: 'orange',
    shape: 'rond',
    size: 'grand',
  },
  'gateau-etages': {
    series: 'bonbons',
    name: 'Gâteau à étages doré',
    say: 'un gâteau à étages doré',
    rarity: 'brille',
    color: 'jaune',
    shape: 'carre',
    size: 'grand',
  },
  // 🎺 Instruments (saison 2, l'Île de la Musique)
  'tambour-mochi': {
    series: 'instruments',
    name: 'Tambour mochi',
    say: 'un tambour mochi',
    rarity: 'commun',
    color: 'orange',
    shape: 'rond',
    size: 'grand',
  },
  maracas: {
    series: 'instruments',
    name: 'Maracas',
    say: 'des maracas',
    rarity: 'commun',
    color: 'vert',
    shape: 'ovale',
    size: 'petit',
  },
  xylophone: {
    series: 'instruments',
    name: 'Xylophone',
    say: 'un xylophone',
    rarity: 'commun',
    color: 'violet',
    shape: 'carre',
    size: 'grand',
  },
  trompette: {
    series: 'instruments',
    name: 'Trompette',
    say: 'une trompette',
    rarity: 'commun',
    color: 'rose',
    shape: 'rond',
    size: 'petit',
  },
  boumbo: {
    series: 'instruments',
    name: 'Boumbo',
    say: 'Boumbo, le petit tambour',
    rarity: 'rare',
    color: 'bleu',
    shape: 'rond',
    size: 'grand',
  },
  'lyre-doree': {
    series: 'instruments',
    name: 'Lyre dorée',
    say: 'une lyre dorée',
    rarity: 'brille',
    color: 'jaune',
    shape: 'carre',
    size: 'grand',
  },
  // 🐞 Petites bêtes (saison 2, le Jardin des Fées)
  coccinelle: {
    series: 'petitesbetes',
    name: 'Coccinelle',
    say: 'une coccinelle',
    rarity: 'commun',
    color: 'rose',
    shape: 'rond',
    size: 'grand',
  },
  abeille: {
    series: 'petitesbetes',
    name: 'Abeille',
    say: 'une abeille',
    rarity: 'commun',
    color: 'jaune',
    shape: 'ovale',
    size: 'petit',
  },
  escargot: {
    series: 'petitesbetes',
    name: 'Escargot',
    say: 'un escargot',
    rarity: 'commun',
    color: 'violet',
    shape: 'rond',
    size: 'petit',
  },
  chenille: {
    series: 'petitesbetes',
    name: 'Chenille',
    say: 'une chenille',
    rarity: 'commun',
    color: 'vert',
    shape: 'ovale',
    size: 'grand',
  },
  pois: {
    series: 'petitesbetes',
    name: 'Pois',
    say: 'Pois, la coccinelle',
    rarity: 'rare',
    color: 'orange',
    shape: 'rond',
    size: 'grand',
  },
  'papillon-irise': {
    series: 'petitesbetes',
    name: 'Papillon irisé',
    say: 'un papillon irisé',
    rarity: 'brille',
    color: 'bleu',
    shape: 'ovale',
    size: 'grand',
  },
  // 🦄 Licornes (saison 2, le Royaume Arc-en-ciel)
  'licorne-nuage': {
    series: 'licornes',
    name: 'Licorne nuage',
    say: 'une licorne nuage',
    rarity: 'commun',
    color: 'bleu',
    shape: 'rond',
    size: 'grand',
  },
  'licorne-fraise': {
    series: 'licornes',
    name: 'Licorne fraise',
    say: 'une licorne fraise',
    rarity: 'commun',
    color: 'rose',
    shape: 'rond',
    size: 'petit',
  },
  'licorne-dodo': {
    series: 'licornes',
    name: 'Licorne dodo',
    say: 'une licorne dodo',
    rarity: 'commun',
    color: 'violet',
    shape: 'ovale',
    size: 'grand',
  },
  'bebe-licorne': {
    series: 'licornes',
    name: 'Bébé licorne',
    say: 'un bébé licorne',
    rarity: 'commun',
    color: 'jaune',
    shape: 'rond',
    size: 'petit',
  },
  biscotte: {
    series: 'licornes',
    name: 'Biscotte',
    say: 'Biscotte, le bébé licorne',
    rarity: 'rare',
    color: 'orange',
    shape: 'rond',
    size: 'grand',
  },
  'licorne-etoile': {
    series: 'licornes',
    name: 'Licorne étoile',
    say: 'une licorne étoile',
    rarity: 'brille',
    color: 'violet',
    shape: 'carre',
    size: 'grand',
  },
  ...SQUISHIES_S3,
};

// Les trésors : des squishies UNIQUES, jamais dans les boîtes ni à l'échange.
// Ils ont leur case « Trésors » dans la chambre (js/features/squishies).
/** @type {Record<string, Squishy>} */
const SQUISHY_TREASURES = {
  'grisou-arc': {
    series: 'tresors',
    name: 'Grisou arc-en-ciel',
    say: 'Grisou arc-en-ciel',
    rarity: 'brille',
    color: 'violet',
    shape: 'rond',
    size: 'grand',
    how: 'Termine la saison 2, au Royaume Arc-en-ciel',
  },
};

// La série gagnée en résolvant l'énigme d'une île (une seule fois par île)
/** @type {Record<string, string>} */
const SQUISHY_ISLAND_SERIES = {
  lagon: 'animaux',
  foret: 'animaux',
  montagne: 'animaux',
  chateau: 'desserts',
  volcan: 'desserts',
  squishy: 'desserts',
  jungle: 'capy',
  cite: 'capy',
  boites: 'boites',
  jouets: 'jouets',
  bonbons: 'bonbons',
  musique: 'instruments',
  jardin: 'petitesbetes',
  licornes: 'licornes',
  crayons: 'papeterie',
  dumplings: 'dumplings',
  coffres: 'coffres',
  chatouilles: 'guilis',
  concert: 'concert',
};

/** @param {string} series */
function squishiesOf(series) {
  return Object.keys(SQUISHIES).filter((id) => SQUISHIES[id].series === series);
}

/**
 * Les pointes d'une étoile de squishy (5 branches, pointe en haut), dans un dessin
 * de 100 de large centré en (50, 54) : la liste `x,y` d'un `<polygon points>`.
 * @param {number} outer rayon des pointes
 * @param {number} inner rayon des creux
 */
function sqStarPoints(outer, inner) {
  return Array.from({ length: 10 }, (_, i) => {
    const r = i % 2 ? inner : outer,
      a = ((-90 + i * 36) * Math.PI) / 180;
    return `${(50 + r * Math.cos(a)).toFixed(1)},${(54 + r * Math.sin(a)).toFixed(1)}`;
  }).join(' ');
}

/** Une couleur : remplissage, contour, et l'adjectif accordé (m. sg., m. pl., f. sg., f. pl.).
 * @type {Record<string, { fill: string, edge: string, adj: string[] }>} */
const SQ_COLORS = {
  rose: { fill: '#FF9CC8', edge: '#C9497F', adj: ['rose', 'roses', 'rose', 'roses'] },
  bleu: { fill: '#6FB8F5', edge: '#2F7CC0', adj: ['bleu', 'bleus', 'bleue', 'bleues'] },
  jaune: { fill: '#FFD95A', edge: '#B8901A', adj: ['jaune', 'jaunes', 'jaune', 'jaunes'] },
  vert: { fill: '#6ED38C', edge: '#2F9551', adj: ['vert', 'verts', 'verte', 'vertes'] },
  violet: { fill: '#BFA3EC', edge: '#7B5CC0', adj: ['violet', 'violets', 'violette', 'violettes'] },
  orange: { fill: '#FFAE5C', edge: '#C8661A', adj: ['orange', 'orange', 'orange', 'orange'] },
};

export {
  SQ_COLORS,
  sqStarPoints,
  SQUISHIES,
  squishiesOf,
  SQUISHY_ISLAND_SERIES,
  SQUISHY_RARITY,
  SQUISHY_SERIES,
  SQUISHY_SERIES_ORDER,
  SQUISHY_TREASURES,
};
