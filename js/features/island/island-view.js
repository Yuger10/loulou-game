/* ---------- Vue Île : changer d'île, nouvelle île, personnages, dialogues, boutique de décorations ---------- */
import { CHARACTERS, charFace, charsOf, charsOfForPlayer } from '../../entities/character/index.js';
import { hello, level, levelProgress, missionsUntil, save, state } from '../../entities/game-state/index.js';
import { ALL_ITEMS, countItem, CRAFTED, DECOS, decosOf, ITEMS } from '../../entities/item/index.js';
import { ac, onProfileRefresh, playerGender } from '../../entities/player/index.js';
import {
  ARCHIPELAGOS,
  archipelagoOf,
  archipelagoUnlocked,
  currentWorld,
  setCurrentWorld,
  shownArchipelagos,
  WORLD_ORDER,
  WORLDS,
  worldUnlocked,
} from '../../entities/world/index.js';
import { emit, on, pickRandom, random } from '../../shared/lib/index.js';
import {
  bindSpeakButtons,
  closeModal,
  confetti,
  keepSpeech,
  openModal,
  playSound,
  registerView,
  setHandler,
  setNavLabel,
  showToast,
  speak,
  speechBubble,
  stopSpeech,
  switchView,
  uiIcon,
  vibrate,
} from '../../shared/ui/index.js';
import { checkAlbumComplete } from '../bag/index.js';
import { flyEmoji, gainCenter, gainLand, spendCoins } from '../gains/index.js';
import { favoritesOf, friendHearts, friendPoints, openGiftPicker } from '../gifts/index.js';
import { renderRaceTrack } from '../party/index.js';
import { ensureQuests, renderQuests } from '../quests/index.js';
import { bindQuit, gameHeader } from '../screen/index.js';
import { openSeasonPrologue, openStoryChapter, season3Done, STORY, storySolved } from '../story/index.js';
import { addCoins } from '../wallet/index.js';
import { openGoldenXylophone } from '../xylophone/index.js';
import { renderLiveIsland } from './island.js';
import { tickleBind, tickleButtonHTML } from './tickle.js';

// ce que dit l'arrivée sur une île
/** @param {typeof WORLDS[string]} w */
const arrivalLine = (w) => `${w.name} ! ${w.subtitle}.`;
// les îles dont l'intro a déjà été dite depuis le lancement (en mémoire : rien dans la sauvegarde)
/** @type {Set<string>} */
const islandIntroSaid = new Set();
// La vue Île s'ouvre : l'arrivée dite au départ du bateau n'est pas coupée,
// puis l'intro de l'île est dite, une seule fois par île et par session.
function sayIslandOpening() {
  const w = WORLDS[currentWorld];
  keepSpeech(arrivalLine(w));
  if (islandIntroSaid.has(currentWorld)) return;
  islandIntroSaid.add(currentWorld);
  speak(w.intro);
}

/** @param {string} id l'île @param {boolean} [silent] sans son ni annonce */
function setWorld(id, silent) {
  const w = WORLDS[id];
  if (!worldUnlocked(id)) {
    playSound('wrong');
    const miss = missionsUntil(w.level);
    speak(`${w.name} s'ouvrira au niveau ${w.level}. Encore ${miss} mission${miss > 1 ? 's' : ''} !`, {
      interrupt: true,
      demand: true,
    });
    showToast(`🔒 ${w.name} : niveau ${w.level}`, '');
    return false;
  }
  const changed = currentWorld !== id;
  setCurrentWorld(id);
  document.body.dataset.world = id;
  renderLagon();
  if (changed && !silent) {
    playSound('good');
    speak(arrivalLine(w));
    emit('world:changed', id); // un compagnon à rencontrer sur cette île ? (js/features/companion-team)
  }
  return true;
}

// l'écran « Nouvelle île ! » : y aller tout de suite, ou plus tard
/** @param {string} id @param {string} who le prénom à saluer (ou rien) */
function openIslandUnlock(id, who) {
  const w = WORLDS[id];
  speak(
    `Nouvelle île débloquée${who ? ', ' + who : ''} ! ${w.name} : ${w.subtitle}. Attention, les défis y sont plus difficiles !`,
  );
  openModal(`
      <div class="reward-box">
        <span class="big-emoji">${w.emoji}</span>
        <h2>Nouvelle île !</h2>
        <div class="speech"><strong>${w.name}</strong> — ${w.subtitle}<br>
          Tu peux y aller depuis la carte 🗺️</div>
        <div class="speech" style="background:#FFF9E8;">
          ⚔️ Les défis sont plus difficiles ici : ${'⭐'.repeat(w.diff)}<br>
          🎁 ${charsOf(id).length} nouveaux amis et de nouveaux objets à découvrir
        </div>
      </div>
      <button class="btn-primary" id="btn-go">Y aller ! ${w.emoji}</button>
      <button class="btn-ghost" id="btn-stay">Plus tard</button>
    `);
  setHandler(document.getElementById('btn-go'), 'click', () => {
    playSound('tap');
    closeModal();
    setWorld(id);
  });
  setHandler(document.getElementById('btn-stay'), 'click', () => {
    playSound('tap');
    closeModal();
    renderLagon();
  });
}

// signale et ouvre une île fraîchement débloquée
function checkNewIsland() {
  const newly = WORLD_ORDER.filter((id) => worldUnlocked(id) && !(state.visited || []).includes(id));
  if (!newly.length) return false;
  const id = newly[newly.length - 1];
  state.visited = (state.visited || []).concat(newly);
  save();
  if (id === 'lagon') return false;
  playSound('island');
  confetti();
  vibrate([70, 50, 70, 50, 180]);
  const who = hello();
  const showUnlockModal = () => openIslandUnlock(id, who);
  // le fil de l'histoire (js/features/story/story.js) précède l'écran habituel : une
  // nouvelle île est d'abord racontée, avec son énigme à résoudre.
  const chapter = () => {
    if (STORY[id] && !storySolved(id)) openStoryChapter(id, showUnlockModal);
    else showUnlockModal();
  };
  // la première île d'un archipel encore jamais montré (le Ciel des Rêves,
  // v55) : son écran d'ouverture, puis le prologue de la saison, puis le chapitre
  const s = archipelagoOf(id),
    op = SEASON_OPENINGS[s];
  if (op && !state[op.seen]) openSeasonOpening(s, () => openSeasonPrologue(s, chapter));
  else chapter();
  return true;
}

/* L'ouverture d'une saison (le Ciel des Rêves, v55) : un écran spécial, une
   seule fois par profil, au passage à son niveau d'ouverture (ou au premier
   lancement d'une partie qui l'a déjà). La carte montre ensuite l'archipel.
   Une ligne par saison à partir de la 2 : la saison 2 garde ses textes, sa
   classe et son bouton. */
/**
 * L'écran d'ouverture d'une saison : `seen` = le drapeau de la sauvegarde,
 * `say` = la phrase dite (après le prénom, s'il y en a un), `go` = l'id du bouton.
 * @typedef {{ seen: 'skyIntroSeen' | 'expeditionIntroSeen', cls: string, go: string, art: string, title: string, text: string, say: string, button: string }} SeasonOpening
 */
/** @type {Record<number, SeasonOpening>} */
const SEASON_OPENINGS = {
  2: {
    seen: 'skyIntroSeen',
    cls: 'sky-open',
    go: 'sky-go',
    art: `<div class="sky-open-art" aria-hidden="true">
        <span class="so-cloud c1">☁️</span><span class="so-balloon">🎈</span><span class="so-cloud c2">☁️</span>
      </div>`,
    title: "Un nouveau monde s'ouvre dans le ciel ! ☁️",
    text: "une deuxième carte, avec ses îles et son histoire. Tu passes d'un monde à l'autre avec les onglets de la carte.",
    say: "un nouveau monde s'ouvre dans le ciel !",
    button: 'Découvrir le Ciel ☁️',
  },
  3: {
    seen: 'expeditionIntroSeen',
    cls: 'expedition-open',
    go: 'expedition-go',
    art: `<div class="expedition-open-art" aria-hidden="true"><span class="eo-map">🗺️</span><span class="eo-plane">✈️</span><span class="eo-compass">🧭</span></div>`,
    title: 'Une nouvelle expédition commence ! ✈️',
    text: "une troisième carte, avec ses îles et son histoire. Tu passes d'une carte à l'autre avec les onglets.",
    say: 'une nouvelle expédition commence !',
    button: 'Partir en expédition ✈️',
  },
};
/** @param {number} s la saison @param {() => void} onDone la suite (le prologue de la saison) */
function openSeasonOpening(s, onDone) {
  const a = ARCHIPELAGOS[s],
    op = SEASON_OPENINGS[s];
  // les saisons plus basses sont notées vues aussi : une partie qui en saute
  // deux ne voit qu'une ouverture (leur prologue reste dans le journal)
  Object.keys(SEASON_OPENINGS).forEach((t) => {
    if (Number(t) <= s) state[SEASON_OPENINGS[Number(t)].seen] = true;
  });
  save();
  emit('map:archipelago', s);
  const who = hello();
  playSound('win');
  confetti();
  vibrate([60, 40, 60, 40, 160]);
  speak(`${who ? `${who}, ${op.say}` : op.say[0].toUpperCase() + op.say.slice(1)} ${a.name}.`);
  openModal(`
    <div class="reward-box ${op.cls}">
      ${op.art}
      <h2>${op.title}</h2>
      <div class="speech"><strong>${a.name}</strong> : ${op.text}</div>
    </div>
    <button class="btn-primary" id="${op.go}">${op.button}</button>
  `);
  setHandler(document.getElementById(op.go), 'click', () => {
    playSound('tap');
    onDone();
  });
}
/* Au lancement : une partie qui a déjà le niveau d'une saison la découvre une
   fois. Si plusieurs ouvertures sont dues, seule la plus haute s'affiche. Avec
   une île nouvelle, checkNewIsland montre tout (ouverture, prologue, chapitre) ;
   sans île nouvelle, la saison 2 ne montre rien (comme avant), les suivantes
   montrent leur ouverture et leur prologue seuls. */
/** @returns {boolean} vrai si une ouverture de saison s'est affichée */
function maybeSeasonOpening() {
  const due = shownArchipelagos().filter((s) => {
    const op = SEASON_OPENINGS[s];
    return op && !state[op.seen] && archipelagoUnlocked(s);
  });
  if (!due.length) return false;
  if (checkNewIsland()) return true;
  const s = Math.max(...due);
  if (s < 3) return false;
  openSeasonOpening(s, () => openSeasonPrologue(s));
  return true;
}

function renderLevelPill() {
  const lp = document.getElementById('level-pill');
  if (lp)
    lp.innerHTML = `⭐ Niv. ${level()} <span class="level-bar"><i style="width:${levelProgress() * 100}%"></i></span>`;
}

// carte : fiche de l'île courante avec le bouton pour y aller
// le bouton Île de la barre du bas affiche le nom de l'île courante (Forêt,
// Volcan…) : on sait toujours où il mène. L'icône reste celle, dessinée, de
// la v44 (identique sur tous les appareils, contrairement aux emoji).
function refreshIslandNav() {
  const w = WORLDS[currentWorld] || WORLDS.lagon;
  setNavLabel('ile', { icon: uiIcon('ile'), label: w.short || w.name, iconKey: 'ile' });
}

function renderIslandCard() {
  refreshIslandNav();
  const el = document.getElementById('island-card');
  if (!el) return;
  const w = WORLDS[currentWorld];
  el.innerHTML = `
    <div class="ic-head"><span class="ic-emoji">${w.emoji}</span>
      <div><div class="ic-name">${w.name}</div><div class="ic-sub">${w.subtitle} · ${'⭐'.repeat(w.diff)}</div></div>
    </div>
    <div class="ic-chars">${charsOfForPlayer(currentWorld, playerGender())
      .map(([cid]) => charFace(cid))
      .join('')}</div>
    <button class="btn-primary" id="ic-go">🏝️ Débarquer sur l'île</button>`;
  const b = document.getElementById('ic-go');
  if (b)
    setHandler(b, 'click', () => {
      playSound('tap');
      switchView('ile');
    });
}

function renderLagon() {
  // si le monde courant n'est plus accessible, on revient au lagon
  if (!worldUnlocked(currentWorld)) setCurrentWorld('lagon');
  refreshIslandNav();
  document.body.dataset.world = currentWorld;
  const w = WORLDS[currentWorld];
  const intro = document.getElementById('lagon-intro-text');
  if (intro) intro.textContent = w.intro;
  const ttl = document.getElementById('world-title');
  if (ttl) ttl.innerHTML = `${w.emoji} ${w.name}`;
  renderLevelPill();
  // les personnages vivent maintenant dans le paysage de l'île (js/features/island/island.js)
  /** @type {HTMLElement} */ (document.getElementById('islands')).innerHTML = ''; // fait partie de la vue Île (index.html)
  renderQuests();
  renderScene();
  renderRaceTrack();
  emit('lagon:rendered'); // l'équipe : ses têtes, Sam le guide et le défi de Zap (js/features/companion-team)
}
// l'île se redessine à la demande des features (histoire, fêtes, quêtes…)
on('ui:lagon', () => renderLagon());

/* ---------- Décorations ---------- */
// l'île vivante : paysage, personnages et décorations (js/features/island/island.js)
function renderScene() {
  renderLiveIsland(document.getElementById('scene'));
}

// acheter une décoration : les pièces partent, la décoration vole jusqu'à l'île
/** @param {HTMLElement} btn */
function buyDeco(btn) {
  // le sélecteur [data-deco] garantit l'attribut
  const k = /** @type {string} */ (btn.dataset.deco);
  const d = DECOS[k];
  if (state.coins < d.price || state.decos.includes(k)) return;
  // chaque bouton d'achat est dans sa ligne .market-row (juste au-dessus)
  const rowEmoji = /** @type {HTMLElement} */ (btn.closest('.market-row')).querySelector('.emoji');
  const fromPt = gainCenter(rowEmoji);
  addCoins(-d.price);
  {
    spendCoins(d.price, rowEmoji);
    const scene = document.getElementById('scene');
    flyEmoji(
      d.emoji,
      { from: fromPt, to: gainCenter(scene) },
      {
        delay: 480,
        size: '2.6rem',
        endScale: 0.9,
        onLand: () => {
          playSound('pop');
          gainLand(scene, true);
        },
      },
    );
  }
  state.decos.push(k);
  save();
  setTimeout(checkAlbumComplete, 900);
  playSound('win');
  confetti();
  speak(`Super ! ${d.name} est dans ${WORLDS[currentWorld].name} !`);
  showToast(`${d.emoji} ${d.name} ajouté !`, '');
  renderScene();
  openDecoShop();
}

function openDecoShop() {
  const w = WORLDS[currentWorld];
  openModal(`
    ${gameHeader(`🎨 Décorer ${w.name}`, `Tu as 🪙 ${state.coins} pièces`)}
    <div id="deco-list">
      ${decosOf(currentWorld)
        .map(([k, d]) => {
          const owned = state.decos.includes(k);
          const can = state.coins >= d.price;
          return `<div class="market-row deco-row ${owned ? 'owned' : ''}">
          <span class="emoji">${d.emoji}</span>
          <div class="info"><div class="name">${d.name}</div><div class="sub">${owned ? 'Déjà dans ton lagon ✅' : `🪙 ${d.price} pièces`}</div></div>
          ${owned ? '' : `<button class="btn-small" data-deco="${k}"${can ? '' : ` aria-disabled="true" data-say-why="Il te faut ${d.price} pièce${d.price > 1 ? 's' : ''}."`}>Acheter</button>`}
        </div>`;
        })
        .join('')}
    </div>
  `);
  bindQuit();
  document.querySelectorAll('[data-deco]').forEach((btn) => {
    setHandler(btn, 'click', () => buyDeco(btn));
  });
}

/* ---------- Personnages / dialogue ---------- */
/** @type {string | null} */
let currentChar = null;
/** @param {string | null} id */
function setCurrentChar(id) {
  currentChar = id;
}

// recette presque complète : il ne manque qu'un seul objet
/** @returns {string | null} */
function almostCraftedLine() {
  for (const [key, cr] of Object.entries(CRAFTED)) {
    if (countItem(key) > 0) continue;
    const need = Object.entries(cr.recipe);
    const missing = need.filter(([ik, qty]) => countItem(ik) < qty);
    if (missing.length === 1 && countItem(missing[0][0]) === missing[0][1] - 1)
      return `Il ne te manque qu'un ${ALL_ITEMS[missing[0][0]].name.toLowerCase()} ${ALL_ITEMS[missing[0][0]].emoji} pour fabriquer ${cr.name} ${cr.emoji} !`;
  }
  return null;
}

/* Phrases qui dépendent de la partie en cours */
/** @param {string} charId @returns {string | null} */
function contextualLine(charId) {
  const c = CHARACTERS[charId];
  const who = hello();
  /** @type {string[]} */
  const lines = [];
  const q = ensureQuests();
  const quest = q.list.find((i) => i.n < i.goal && i.type === 'char' && i.target === charId);
  if (quest) lines.push(`Ta mission du jour, c'est de jouer avec moi ! Encore ${quest.goal - quest.n} fois.`);
  // un objet dont elle a beaucoup
  const rich = Object.keys(ITEMS).filter((k) => countItem(k) >= 3);
  if (rich.length) {
    const k = pickRandom(rich);
    lines.push(
      `Oh, tu as déjà ${countItem(k)} ${ITEMS[k].name.toLowerCase()}s ${ITEMS[k].emoji} ! Tu pourrais en vendre au marché.`,
    );
  }
  const almost = almostCraftedLine();
  if (almost) lines.push(almost);
  if (state.decos.length === 0 && state.coins >= 8)
    lines.push(`Avec tes ${state.coins} pièces, tu pourrais décorer ${WORLDS[currentWorld].name} 🌴 !`);
  if (!Object.values(state.look || {}).some(Boolean) && state.coins >= 8)
    lines.push(`Avec tes pièces, tu peux habiller ton avatar : regarde dans ton sac, « Mon look » 🎩 !`);
  {
    const fv = favoritesOf(charId).map((k) => ITEMS[k]);
    if (fv.length) lines.push(`Mes cadeaux préférés ? ${fv.map((i) => i.name + ' ' + i.emoji).join(' et ')} ! 💖`);
  }
  if (state.decos.length >= 3)
    lines.push(`C'est magnifique ici${who ? ', ' + who : ''} ! ${state.decos.length} décorations déjà ✨`);
  if (level() >= 3)
    lines.push(
      `Niveau ${level()} déjà ! Tu es un${ac('', 'e')} vrai${ac('', 'e')} ${ac('explorateur', 'exploratrice')}.`,
    );
  if (level() === 2 && levelProgress() >= 0.6)
    lines.push(`Encore quelques missions et la forêt enchantée s'ouvrira 🌲 !`);
  if (countItem(c.loot[0]) === 0 && countItem(c.loot[1]) === 0)
    lines.push(`Je peux t'offrir ${ITEMS[c.loot[0]].emoji} ou ${ITEMS[c.loot[1]].emoji}, tu n'en as pas encore !`);
  // 60 % de chance d'utiliser une phrase contextuelle si dispo
  return lines.length && random() < 0.6 ? pickRandom(lines) : null;
}

// Le trésor de Zap, gardé par Stella une fois le grand final de la saison 3 joué
/** @param {string} charId @returns {string} le bouton du xylophone d'or, pour Stella seulement */
function goldenXyloButtonHTML(charId) {
  if (charId !== 'stella' || !season3Done()) return '';
  return '<button class="btn-craft" id="btn-xylo">🎼 Le xylophone d\'or</button>';
}
function goldenXyloBind() {
  setHandler(document.getElementById('btn-xylo'), 'click', () => {
    playSound('tap');
    closeModal();
    openGoldenXylophone();
  });
}

/** @param {string} charId */
function openDialogue(charId) {
  const c = CHARACTERS[charId];
  currentChar = charId;
  const who = hello();
  const greet = who && random() < 0.5 ? `Coucou ${who} ! ` : '';
  const text = greet + (contextualLine(charId) || pickRandom(c.texts));
  openModal(`
    <div class="char-header">
      <span class="emoji">${charFace(charId)}</span>
      <h2>${c.name} ${c.title}${friendPoints(charId) ? friendHearts(charId) : ''}</h2>
    </div>
    ${speechBubble(text)}
    ${c.noGames ? '' : '<button class="btn-primary" id="btn-play">Choisir un jeu 🎮</button>'}
    ${tickleButtonHTML(charId)}
    ${'<button class="btn-craft gift-open" id="btn-gift">🎁 Offrir un objet</button>'}
    ${c.noGames ? '' : '<button class="btn-ghost" id="btn-random">🎲 Surprise</button>'}
    ${goldenXyloButtonHTML(charId)}
    <button class="btn-ghost" id="btn-close">Pas maintenant</button>
  `);
  bindSpeakButtons();
  speak(`${c.name} ${c.title} : ${text}`);
  tickleBind(charId);
  const playBtn = document.getElementById('btn-play');
  if (playBtn)
    setHandler(playBtn, 'click', () => {
      playSound('tap');
      emit('nav:game-picker', charId);
    });
  const pickBtn = document.getElementById('btn-random');
  if (pickBtn)
    setHandler(pickBtn, 'click', () => {
      playSound('tap');
      emit('game:start');
    });
  const giftBtn = document.getElementById('btn-gift');
  if (giftBtn)
    setHandler(giftBtn, 'click', () => {
      playSound('tap');
      openGiftPicker(charId);
    });
  goldenXyloBind();
  setHandler(document.getElementById('btn-close'), 'click', () => {
    stopSpeech();
    closeModal();
  });
}

registerView('ile', ({ silent }) => {
  // avant le dessin de l'île : l'offre de Zap (js/features/companion-team) se dit après l'intro
  if (!silent && worldUnlocked(currentWorld)) sayIslandOpening();
  renderLagon();
});

// changement de joueur : son île (en dernier : elle s'appuie sur le reste)
onProfileRefresh(() => renderLagon());

// demandés par island.js (personnages et bouton 🛍️ de l'île) et gifts.js
on('nav:dialogue', openDialogue);
on('nav:deco-shop', openDecoShop);

export {
  checkNewIsland,
  maybeSeasonOpening,
  currentChar,
  openDecoShop,
  openDialogue,
  renderIslandCard,
  renderLagon,
  renderLevelPill,
  setCurrentChar,
  setWorld,
};
