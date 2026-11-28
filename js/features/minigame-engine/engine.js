/* ---------- Moteur des mini-jeux : essais, relance anti-devinette, minuteur, victoire ---------- */
import { CHARACTERS, charFace } from '../../entities/character/index.js';
import { buddyReact, buddySlot, COMPANIONS, companionSVG } from '../../entities/companion/index.js';
import { gameTypesForAge, livesFor, timerFor } from '../../entities/difficulty/index.js';
import { hello, level, state, trackGamePlayed } from '../../entities/game-state/index.js';
import { ITEMS } from '../../entities/item/index.js';
import { currentPlayerAge, party, race } from '../../entities/player/index.js';
import { currentWorld } from '../../entities/world/index.js';
import { emit, on, pickRandom } from '../../shared/lib/index.js';
import {
  closeModal,
  confetti,
  onModalChange,
  onModalClose,
  openModal,
  playSound,
  setHandler,
  shakeEl,
  showToast,
  speak,
  vibrate,
  wrongFeedback,
} from '../../shared/ui/index.js';
import {
  beginBonusChallenge,
  beginStarMission,
  bonusOnNewGame,
  endBonusChallenge,
  endStarMission,
  inBonusChallenge,
  lastGame,
  missionProgress,
  normalDiff,
  noteAnswerError,
  noteStarError,
  noteStarGood,
  pickPracticeGame,
  progressCheer,
  recordMission,
  resetMissionErrors,
  setLastGame,
} from '../adaptive/index.js';
import { maybeTeamOpening, teamCheerBy, teamWinExtras } from '../companion-team/index.js';
import { queueGain } from '../gains/index.js';
import {
  currentHintQuestion,
  explainClear,
  explainShow,
  hintNudge,
  hintPolicy,
  setHintCountable,
  strategyLine,
} from '../hints/index.js';
import { checkNewIsland, currentChar, markHelped, renderLagon } from '../island/index.js';
import { partyAfterWin, partyScore, passTurn } from '../party/index.js';
import {
  STAR_OFFER_TEXT,
  failTexts,
  starBadgeRemove,
  starMissionState,
  starOfferHTML,
  winBindStarOffer,
  winStar,
} from './star-ui.js';
import { forgetSpokenHint, speakWrongHint } from '../screen/index.js';
import { maybeStoryEpisode, noteStoryMission, storyProgressHTML } from '../story/index.js';
import { newlyUnlockedLookItems, WARDROBE } from '../wardrobe/index.js';
import { progressDots } from './progress.js';
import { winGiveLoot, winPraise } from './win-rewards.js';

/* Essais autorisés : à partir de l'île 2, les erreurs comptent.
   On évite ainsi de cliquer au hasard jusqu'à tomber juste.
   Le barème complet (par type de jeu et par palier) est centralisé et
   documenté dans js/entities/difficulty/difficulty.js (fonction `livesFor`) — voir aussi
   ANALYSE-DIFFICULTE.md pour le détail académique. */

let lives = Infinity,
  maxLives = Infinity;

/** @param {string} kind le type de mini-jeu */
function triesFor(kind) {
  // le palier habituel, même pendant un défi étoile : le défi change la
  // question, jamais le nombre d'essais (pas de punition)
  return livesFor(kind, normalDiff());
}

/** @param {string} kind le type de mini-jeu */
function setupLives(kind) {
  // mode manche (les souvenirs) : pas de cœurs, la question n'est posée qu'une fois
  maxLives = roundHandlers ? Infinity : triesFor(kind);
  lives = maxLives;
}

/* Mode « manche » (les souvenirs, js/features/review) : une feature plus haute
   pose une question d'un jeu et veut seulement savoir si la PREMIÈRE réponse
   est juste. Tant que des poignées sont posées : pas de cœurs, pas de
   minuteur, winSoon appelle `onRight`, et une erreur montre la bonne réponse
   puis appelle `onWrong` (ni relance, ni progrès comptés, ni question gardée).
   Les jeux, eux, ne changent pas : ils gagnent et perdent comme d'habitude.
   La réponse attend dans `pendingRoundTimer`, annulé si la fenêtre change ou
   se ferme : rien n'arrive plus tard par-dessus un autre écran. */
const REVIEW_SHOW_MS = 1500; // la bonne réponse reste montrée avant la suite
/** @typedef {{ onRight: () => void, onWrong: () => void }} RoundHandlers */
/** @type {RoundHandlers | null} */
let roundHandlers = null;
/** @type {ReturnType<typeof setTimeout> | null} */
let pendingRoundTimer = null;
function clearPendingRound() {
  if (pendingRoundTimer) {
    clearTimeout(pendingRoundTimer);
    pendingRoundTimer = null;
  }
}
/** @param {RoundHandlers | null} h null : retour au jeu normal */
function setRoundHandlers(h) {
  clearPendingRound();
  roundHandlers = h;
}
/**
 * La réponse de la manche est donnée : la suite vient après un délai.
 * @param {'onRight' | 'onWrong'} which
 * @param {number} delay
 */
function roundAnswerSoon(which, delay) {
  pendingRoundTimer = setTimeout(() => {
    pendingRoundTimer = null;
    // la mission a pu s'arrêter entre-temps (setRoundHandlers(null))
    if (roundHandlers) roundHandlers[which]();
  }, delay);
}
/**
 * Une erreur en mode manche : seule cette première réponse compte. Tout se
 * referme, la bonne réponse brille, une phrase la désigne (retour immédiat),
 * puis `onWrong`. Sans bouton touché, ou une réponse déjà donnée : rien.
 * @param {HTMLElement | null} el
 * @returns {false}
 */
function loseLifeRound(el) {
  if (!el || pendingRoundTimer) return false;
  buddyReact('oops', 1300);
  playSound('wrong');
  vibrate(90);
  loseLifeShake(el, {});
  document.querySelectorAll('#modal-body button:not(.btn-speak)').forEach((b) => {
    /** @type {HTMLButtonElement} */ (b).disabled = true;
  });
  const sol = gameSolution && gameSolution[0] ? document.querySelector(gameSolution[0]) : null;
  if (sol) sol.classList.add('hint-glow');
  speak("Regarde, c'était celle-ci.");
  roundAnswerSoon('onWrong', REVIEW_SHOW_MS);
  return false;
}

function livesBar() {
  if (maxLives === Infinity) return '';
  return `<div class="lives" id="lives-bar" aria-label="Essais restants">
    ${Array.from({ length: maxLives }, (_, i) => `<span class="life ${i < lives ? 'on' : 'off'}">${i < lives ? '❤️' : '🤍'}</span>`).join('')}
  </div>`;
}
function renderLives() {
  const bar = document.getElementById('lives-bar');
  if (!bar || maxLives === Infinity) return;
  [...bar.querySelectorAll('.life')].forEach((el, i) => {
    const alive = i < lives;
    if (!alive && el.classList.contains('on')) {
      el.classList.remove('on');
      el.classList.add('off', 'breaking');
      el.textContent = '💔';
      setTimeout(() => {
        el.textContent = '🤍';
        el.classList.remove('breaking');
      }, 600);
    }
  });
}

// La relance programmée par `onRetry` (ci-dessous) doit être annulée si
// la fenêtre se ferme ou change avant d'avoir eu lieu — sinon une
// question en retard pourrait réapparaître par-dessus un autre jeu déjà
// lancé (même principe que `clearActiveTimer` pour le minuteur).
/** @type {ReturnType<typeof setTimeout> | null} */
let pendingRetryTimeout = null;
function clearPendingRetry() {
  if (pendingRetryTimeout) {
    clearTimeout(pendingRetryTimeout);
    pendingRetryTimeout = null;
  }
}
/**
 * @param {() => void} fn
 * @param {number} [delay] EXPLAIN_MS quand une explication est affichée
 */
function scheduleRetry(fn, delay = 900) {
  clearPendingRetry();
  pendingRetryTimeout = setTimeout(() => {
    pendingRetryTimeout = null;
    forgetSpokenHint();
    fn();
  }, delay);
}

/* Les erreurs expliquées (track erreurs-expliquees) : quand un jeu a inscrit
   ses explications (registerExplain, js/features/hints) et passe la mauvaise
   réponse (`wrong`), une bulle dit pourquoi pendant EXPLAIN_MS, tous boutons
   fermés ; la suite (autre question, écran « Raté ! », ou fin du verrou si la
   question continue) attend ce délai. Le moteur possède ces minuteries et les
   annule si la fenêtre se ferme ou change : rien ne réapparaît par-dessus un
   autre écran. */
const EXPLAIN_MS = 4000;
/** @type {ReturnType<typeof setTimeout> | null} */
let pendingExplainEnd = null;
function clearExplainEnd() {
  if (pendingExplainEnd) {
    clearTimeout(pendingExplainEnd);
    pendingExplainEnd = null;
  }
}
// ce qui suit une explication sans relance : « Raté ! », ou la fin du verrou
/** @param {() => void} fn */
function afterExplain(fn) {
  clearExplainEnd();
  pendingExplainEnd = setTimeout(() => {
    pendingExplainEnd = null;
    fn();
  }, EXPLAIN_MS);
}

/**
 * @typedef {object} LoseLifeOptions
 * @property {boolean} [disable] false : le bouton fautif reste cliquable
 * @property {() => void} [onRetry] une nouvelle question plutôt que la même (anti-devinette)
 * @property {unknown} [wrong] la mauvaise réponse touchée
 */
/**
 * Une erreur : le bouton fautif (ou rien, temps écoulé) et les options du jeu.
 * @param {EventTarget | null} target le bouton fautif (souvent `e.currentTarget` d'un handler)
 * @param {LoseLifeOptions} [opts]
 * @returns {boolean} true si la mission est ratée (plus d'essais)
 */
function loseLife(target, opts = {}) {
  const el = /** @type {HTMLElement | null} */ (target);
  if (roundHandlers) return loseLifeRound(el); // les souvenirs : la bonne réponse est montrée
  buddyReact('oops', 1300);
  hintNudge(true); // le bouton 💡 se propose (js/features/hints/hints.js)
  // multijoueur : la règle reste « une erreur = on passe la main »
  if (party.active) {
    wrongFeedback(el); // el vaut null pour une erreur sans bouton (temps écoulé, mémoire)
    return false;
  }
  noteAnswerError(); // pour l'espace parents
  // défi étoile : 2 erreurs d'affilée referment la porte, la mission continue sans badge
  if (noteStarError()) starBadgeRemove();
  // une réponse fausse a été touchée (pas un temps écoulé), hors défi bonus : la
  // révision espacée (js/features/review, plus haut : d'où l'événement) la garde
  if (el && !inBonusChallenge()) {
    const { kind, q } = currentHintQuestion();
    if (kind) emit('answer:wrong', { kind, q });
  }

  playSound('wrong');
  vibrate(90);
  // une seule phrase : l'explication, sinon l'encouragement générique. Pas
  // d'explication sans bouton touché (temps écoulé : rien de faux n'a été dit).
  const shown = el !== null && opts.wrong !== undefined && explainShow(opts.wrong);
  if (shown) clearActiveTimer(); // le minuteur repart avec la question suivante
  else speakWrongHint();
  if (el) loseLifeShake(el, opts);
  if (lives === Infinity) return loseLifeUnlimited(el, opts, shown);
  lives--;
  renderLives();
  flashModal('ko');
  if (lives <= 0) {
    // l'écran « Raté ! » attend la fin de l'explication, sinon elle serait coupée
    if (shown) afterExplain(onMissionFail);
    else setTimeout(onMissionFail, 520);
    return true;
  }
  showToast(lives === 1 ? '⚠️ Dernier essai !' : `${lives} essais restants`);
  // même logique à essais limités : une nouvelle question plutôt que
  // de réduire le choix restant jusqu'à la seule bonne réponse.
  if (opts.onRetry) scheduleRetry(opts.onRetry, shown ? EXPLAIN_MS : 900);
  else if (shown) afterExplain(explainClear); // la question continue : le verrou se lève
  return false;
}

/**
 * Le bouton fautif tremble et se referme (sauf `disable: false`).
 * @param {HTMLElement} el
 * @param {LoseLifeOptions} opts
 */
function loseLifeShake(el, opts) {
  shakeEl(el);
  el.classList.add('ko-flash');
  if (opts.disable !== false && 'disabled' in el) {
    el.disabled = true;
    el.classList.add('ko');
  }
  setTimeout(() => el.classList.remove('ko-flash'), 450);
}
/**
 * Une erreur à essais illimités : jamais ratée.
 * @param {HTMLElement | null} el
 * @param {LoseLifeOptions} opts
 * @param {boolean} shown une explication est affichée
 * @returns {false}
 */
function loseLifeUnlimited(el, opts, shown) {
  // Avec seulement 2-3 choix et des essais illimités, laisser le
  // bouton fautif se réactiver permettrait de deviner la bonne
  // réponse PAR ÉLIMINATION, sans aucune compréhension (observé en
  // situation réelle sur « Volumes » et « Quelle saison ? »). Quand
  // le jeu le permet (`opts.onRetry`), on propose une NOUVELLE
  // question à la place, jamais la même à éliminer petit à petit.
  if (opts.onRetry) {
    scheduleRetry(opts.onRetry, shown ? EXPLAIN_MS : 900);
    return false;
  }
  // île 1 : la mauvaise réponse se referme mais on peut continuer
  const reopen =
    el && 'disabled' in el && opts.disable !== false
      ? () => {
          el.disabled = false;
          el.classList.remove('ko');
        }
      : null;
  // avec une explication, le verrou dure EXPLAIN_MS : tout se rouvre à la fin
  if (shown)
    afterExplain(() => {
      explainClear();
      if (reopen) reopen();
    });
  else if (reopen) setTimeout(reopen, 700);
  return false;
}

/* =====================================================================
   MINUTEUR DE RÉPONSE — fluence, à partir du palier 3 (voir
   js/entities/difficulty/difficulty.js pour la table des durées et le détail académique).
   Principes :
   - jamais pour un enfant de moins de 6 ans (currentPlayerAge) ;
   - jamais pour les jeux à plusieurs étapes (mémoire, Simon, puzzle) ;
   - le temps écoulé compte comme un essai perdu (même système de
     cœurs ❤️ que les autres erreurs), jamais comme un échec immédiat ;
   - toujours annulé dès qu'une nouvelle fenêtre s'ouvre ou se ferme
     (voir les appels à `clearActiveTimer()` dans openModal/closeModal,
     js/shared/ui.js) : aucun minuteur ne continue à tourner « dans le vide ».
   ===================================================================== */
/** @type {ReturnType<typeof setInterval> | null} */
let activeTimerInterval = null;

function clearActiveTimer() {
  if (activeTimerInterval) {
    clearInterval(activeTimerInterval);
    activeTimerInterval = null;
  }
}

// Insère la barre de minuteur juste après la consigne, et démarre le
// décompte. `kind` = type de jeu (sert à lire la durée adaptée dans
// TIMER_SECONDS) ; appelé par chaque jeu « une question = une réponse »
// juste après son propre openModal(...).
/** @param {string} kind le type de mini-jeu */
function startTimerIfNeeded(kind) {
  clearActiveTimer();
  if (roundHandlers) return; // les souvenirs : jamais de minuteur
  // en multijoueur (chacun son tour / course), on garde l'expérience
  // simple : pas de minuteur qui se superpose au passage de main.
  if (party.active) return;
  if (race.active) return;
  // le palier habituel : un défi étoile n'ajoute jamais de minuteur
  const dd = normalDiff();
  // jamais de pression temporelle avant le CP (programme de maternelle)
  const age = currentPlayerAge();
  if (age && age < 6) return;
  const seconds = timerFor(kind, dd);
  if (!seconds) return;

  const hint = document.querySelector('.puzzle-hint');
  if (!hint) return;
  const bar = document.createElement('div');
  bar.className = 'challenge-timer';
  bar.id = 'challenge-timer';
  bar.innerHTML = `<i id="challenge-timer-bar" style="width:100%"></i>`;
  hint.insertAdjacentElement('afterend', bar);

  let remaining = seconds;
  activeTimerInterval = setInterval(() => {
    remaining -= 1;
    const el = document.getElementById('challenge-timer-bar');
    const wrap = document.getElementById('challenge-timer');
    if (el) el.style.width = Math.max(0, (remaining / seconds) * 100) + '%';
    if (wrap) wrap.classList.toggle('urgent', remaining <= 5);
    if (remaining <= 0) {
      clearActiveTimer();
      onResponseTimeout(kind);
    }
  }, 1000);
}

// Temps écoulé : traité EXACTEMENT comme une mauvaise réponse (même
// cœurs ❤️, même message d'encouragement), sans jamais désigner un
// bouton fautif puisque l'enfant n'a rien cliqué de faux. Si la mission
// n'est pas ratée, on redonne simplement un nouveau temps complet sur
// la même question — aucune pénalité au-delà de l'essai perdu.
/** @param {string} kind le type de mini-jeu */
function onResponseTimeout(kind) {
  showToast('⏰ Temps écoulé ! On réessaie 👀');
  const failed = loseLife(null);
  if (!failed) startTimerIfNeeded(kind);
}

// petit flash coloré sur tout le deck
/** @param {'ok' | 'ko'} kind */
function flashModal(kind) {
  const m = document.getElementById('modal');
  if (!m) return;
  m.classList.remove('flash-ok', 'flash-ko');
  void m.offsetWidth;
  m.classList.add(kind === 'ok' ? 'flash-ok' : 'flash-ko');
  setTimeout(() => m.classList.remove('flash-ok', 'flash-ko'), 500);
}

// bonne étape : pastille verte + petite étoile qui monte
/** @param {EventTarget | null} [target] l'élément réussi (souvent `e.currentTarget` d'un handler) */
function stepOk(target) {
  const el = /** @type {HTMLElement | null | undefined} */ (target);
  playSound('good');
  noteStarGood(); // défi étoile : les erreurs ne sont plus « d'affilée »
  if (hintPolicy.onGood) hintPolicy.onGood();
  buddyReact('wow', 900);
  if (!el) return;
  el.classList.add('ok-flash');
  setTimeout(() => el.classList.remove('ok-flash'), 600);
  const spark = document.createElement('span');
  spark.className = 'step-spark';
  spark.textContent = pickRandom(['✨', '⭐', '💫', '👍']);
  if (el.appendChild) el.appendChild(spark);
  setTimeout(() => spark.remove(), 800);
}

/* Jamais deux fois la même question d'affilée : après une erreur expliquée,
   la bonne réponse vient d'être montrée, la revoir serait une devinette.
   `draw` tire une question, `keyOf` donne sa clé (ce qui fixe la réponse),
   `rule.last` est la clé de la question précédente. Après 8 tirages identiques,
   `rule.fallback` change une valeur de la dernière question tirée. */
/**
 * @template Q
 * @param {() => Q} draw
 * @param {(q: Q) => string} keyOf
 * @param {{ last: string, fallback: (q: Q) => Q }} rule
 * @returns {Q}
 */
function drawOther(draw, keyOf, rule) {
  const { last, fallback } = rule;
  let q = draw();
  for (let k = 0; k < 8 && keyOf(q) === last; k++) q = draw();
  return keyOf(q) === last ? fallback(q) : q;
}

/* Pour les tests automatiques : chaque mini-jeu note ce qu'il faut toucher
   pour réussir — des sélecteurs CSS, dans l'ordre (test/games.test.js joue
   ainsi chaque jeu jusqu'à la victoire). Rien n'est montré à l'enfant. */
/** @type {string[] | null} */
// oxlint-disable-next-line no-unused-vars -- lu par les tests, par son nom (ev('gameSolution'))
let gameSolution = null;
/** @param {string[]} steps les sélecteurs à toucher, dans l'ordre */
function setSolution(steps) {
  gameSolution = steps;
}
/**
 * @param {string} base sélecteur de l'élément
 * @param {string} attr nom de l'attribut, sans `data-`
 * @param {string | number} v valeur attendue
 */
function solSel(base, attr, v) {
  return `${base}[data-${attr}=${JSON.stringify(String(v))}]`;
}
// Phrase à retenir (vraie et vérifiée) qu'un jeu peut faire afficher et dire
// sur l'écran de victoire, ex. le quiz des planètes. Utilisée une seule fois.
/** @type {string | null} */
let missionFact = null;
/** @param {string} f */
function setMissionFact(f) {
  missionFact = f;
}
// Registre des mini-jeux : chaque jeu s'inscrit avec registerGame(clé, rendu)
// (js/features/minigames/<jeu>/). Le moteur ne connaît pas la liste des jeux.
// Résolu au moment de l'appel : tous les jeux sont inscrits avant le premier.
/** @typedef {() => void} GameRenderer affiche le mini-jeu (sa première question) */
/** @type {Record<string, GameRenderer>} */
const GAME_RENDERERS = {};
/**
 * @param {string} key le type de mini-jeu
 * @param {GameRenderer} render
 */
function registerGame(key, render) {
  GAME_RENDERERS[key] = render;
}
// les indices (js/features/hints) ne comptent que ceux des mini-jeux inscrits
setHintCountable((key) => !!GAME_RENDERERS[key]);
/** @param {string} key */
function gameRenderer(key) {
  return GAME_RENDERERS[key] || GAME_RENDERERS.memory;
}

// lancer un jeu à la demande d'une feature : l'île (« Surprise »), Zap (défi)
on('game:start', () => startMinigame());
on('game:bonus', (/** @type {string} */ key) => startBonusChallenge(key));
/** @param {string} key */
function startBonusChallenge(key) {
  beginBonusChallenge(key);
  playGame(key);
}

// Lance un type de jeu précis, en comptant le coup pour ce joueur
// (utilisé pour proposer en priorité les jeux les moins essayés).
/** @param {string} key le type de mini-jeu */
function playGame(key) {
  // un jeu normal lancé par-dessus une mission « souvenirs » sans la fermer
  // (aucun onModalClose) : il retrouve ses cœurs, son minuteur et sa victoire
  setRoundHandlers(null);
  // pause douce réglée par les parents : plus de nouveau défi aujourd'hui
  // (l'espace parents répond true et montre l'écran de pause)
  if (emit('game:before', key).some(Boolean)) return;
  bonusOnNewGame();
  beginStarMission(key); // porte ouverte : cette partie est une mission étoile
  if (hintPolicy.onMission) hintPolicy.onMission(key);
  resetMissionErrors();
  trackGamePlayed(key);
  setLastGame(key);
  gameSolution = null;
  gameRenderer(key)();
}

function startMinigame() {
  // ne propose que des défis adaptés à l'âge du joueur, et évite de
  // tomber deux fois de suite sur le même jeu
  const allowed = gameTypesForAge(currentPlayerAge());
  const pool = allowed.filter((t) => t !== lastGame);
  const practice = pickPracticeGame(allowed);
  const type = practice || pickRandom(pool.length ? pool : allowed);
  playGame(type);
}

/* Mission ratée : on encourage, on ne punit pas — mais pas de récompense. */
function onMissionFail() {
  const star = starMissionState();
  recordMission(false);
  emit('game:after', { win: false }); // fin naturelle : la pause peut venir ensuite (js/features/rest)
  endBonusChallenge();
  endStarMission();
  missionFact = null;
  forgetSpokenHint();
  lives = 0;
  const c = (currentChar && CHARACTERS[currentChar]) || CHARACTERS.sirene;
  const who = hello();
  playSound('wrong');
  vibrate([120, 60, 120]);
  const { msg, back } = failTexts(star, who);
  speak(`${msg}${back ? ' ' + back : ''}`);

  openModal(`
    <div class="reward-box fail-box">
      ${buddySlot('oops', 'buddy-big fail-emoji')}
      <h2>${star.open ? 'Bien essayé !' : 'Raté !'}</h2>
      <div class="speech">${msg}</div>
      ${back ? `<div class="speech star-line">${back}</div>` : ''}
      <div class="speech" style="background:#FFF1EC;">
        ${charFace(currentChar || '')} <strong>${c.name}</strong> t'attend pour un nouvel essai !
      </div>
    </div>
    <button class="btn-primary" id="btn-retry">🔁 Réessayer</button>
    <button class="btn-ghost" id="btn-later">Plus tard</button>
  `);
  const m = document.getElementById('modal');
  if (m) {
    m.classList.add('shake-hard');
    setTimeout(() => m.classList.remove('shake-hard'), 500);
  }
  setHandler(document.getElementById('btn-retry'), 'click', () => {
    playSound('tap');
    startMinigame();
  });
  setHandler(document.getElementById('btn-later'), 'click', () => {
    playSound('tap');
    closeModal();
    renderLagon();
  });
}

/* Fin de mission : le délai entre la bonne réponse (étincelle, son) et
   l'écran de victoire. Un seul endroit (anti-pattern 4 de l'audit) : chaque
   mini-jeu appelle winSoon(), ou winSoon(WIN_DELAY_LONG) s'il finit sur une
   animation. test/gardes.test.js refuse un setTimeout(onMissionWin, …) ailleurs. */
const WIN_DELAY = 400;
const WIN_DELAY_LONG = 700;
function winSoon(delay = WIN_DELAY) {
  if (roundHandlers) {
    // mode manche : la première réponse seulement (un second toucher ne compte pas)
    if (!pendingRoundTimer) roundAnswerSoon('onRight', delay);
    return;
  }
  setTimeout(onMissionWin, delay);
}

function onMissionWin() {
  const star = starMissionState(); // avant recordMission, qui compte le défi étoile réussi
  recordMission(true); // avant le mode course, qui s'arrête plus bas
  emit('game:after', { win: true }); // fin naturelle : la pause peut venir ensuite (js/features/rest)
  forgetSpokenHint();
  partyScore();
  // course : on avance d'une case ; si la ligne d'arrivée est franchie, l'écran de victoire s'affiche
  if (partyAfterWin()) return;
  const c = (currentChar && CHARACTERS[currentChar]) || CHARACTERS.sirene;
  markHelped(currentChar); // ❤️ sur l'île
  const prevLevel = level();
  state.missions += 1;
  const solo = !party.active;
  if (solo) noteStoryMission(currentWorld); // l'histoire avance (js/features/story/episodes.js)
  const { key, bonus, boost } = winGiveLoot(c);
  const levelUp = level() > prevLevel;

  playSound('win');
  vibrate([60, 40, 120]);
  confetti();
  const praise = winPraise();
  // ce que l'enfant a fait pour réussir (phrase `right` du jeu), en solo seulement
  const how = solo ? strategyLine() : null;
  const fact = missionFact;
  missionFact = null;
  // garde-robe : un objet se gagne à certains nombres de missions (js/features/wardrobe/wardrobe.js)
  const lookWon = newlyUnlockedLookItems().map((k) => WARDROBE[k].name);
  const cheer = progressCheer(missionProgress);
  // l'équipe des compagnons (js/features/companion-team) : Léo dit la phrase de
  // progrès ; Zap fête le défi bonus ; Tom rapporte le trésor du jour
  const cheerBy = cheer ? teamCheerBy() : null;
  const extras = teamWinExtras();
  const starKey = lastGame;
  const shown = winStar(star, starKey); // avant la fin du défi de Zap (règle « Offre due »)
  endBonusChallenge();
  endStarMission();
  /** @type {MissionWin} */
  const w = {
    c,
    it: ITEMS[key],
    bonus,
    boost,
    levelUp,
    praise,
    how,
    fact,
    lookWon,
    cheer,
    cheerBy,
    extras,
    solo,
    ...shown,
  };
  setTimeout(() => speak(winSpeech(w)), 300);

  openModal(winMarkup(w));
  // l'objet gagné s'envolera jusqu'au sac quand la fenêtre se fermera
  queueGain({ items: [w.it.emoji, bonus ? ITEMS[bonus].emoji : null] });
  winBindButtons();
  winBindStarOffer(starKey, { playGame, renderLagon });
}

/**
 * Ce que l'écran de victoire montre et dit.
 * @typedef {{ c: typeof CHARACTERS[string], it: typeof ITEMS[string], bonus: string | null, boost: number,
 *   levelUp: boolean, praise: string, how: string | null, fact: string | null, lookWon: string[], cheer: string | null,
 *   cheerBy: string | null, extras: ReturnType<typeof teamWinExtras>, solo: boolean,
 *   starLine: string | null, starOffer: boolean }} MissionWin
 */

/**
 * Le cadeau du personnage aidé, parfois un objet rare en plus, doublé au défi bonus.
 * @param {typeof CHARACTERS[string]} c
 */
/* Les éloges de l'écran de victoire nomment ce que l'enfant a FAIT (chercher,
   réfléchir, travailler), jamais ce qu'elle EST (forte, championne, maligne) :
   après un échec, l'éloge de la personne décourage plus que celui de l'effort
   (track erreurs-expliquees, D12). test/explications-strategies.test.js garde la liste. */
/**
 * @param {string} who « ␣prénom » si le prénom est connu, sinon une chaîne vide
 * @returns {string[]}
 */
/** @param {MissionWin} w */
function winSpeech(w) {
  const { levelUp, praise, how, cheer, cheerBy, extras, lookWon, fact, c, it, bonus } = w;
  // le défi étoile se dit en dernier : la phrase de la mission, ou l'offre
  // (sans le ⭐ final, que la voix lirait « étoile » une fois de trop)
  const starEnd = `${w.starLine ? ' ' + w.starLine.replace(/ ⭐$/, '') : ''}${w.starOffer ? ' ' + STAR_OFFER_TEXT : ''}`;
  return `${levelUp ? `Niveau ${level()} ! ` : ''}${praise} ${how ? how + ' ' : ''}${cheer ? (cheerBy ? COMPANIONS[cheerBy].name + ' : ' : '') + cheer + ' ' : ''}${extras.map((x) => `${COMPANIONS[x.by].name} : ${x.text} `).join('')}${lookWon.length ? `Tu gagnes ${lookWon.join(' et ')} pour ton avatar ! ` : ''}${fact ? fact + ' ' : ''}${c.name} t'offre ${it.name}${bonus ? `, et une surprise : ${ITEMS[bonus].name}` : ''}.${starEnd}`;
}

/** @param {MissionWin} w */
function winMarkup(w) {
  const { levelUp, praise, how, cheer, cheerBy, extras, lookWon, fact, c, it, bonus, boost, solo } = w;
  return `
    <div class="reward-box win-box">
      <span class="win-rays" aria-hidden="true"></span>
      ${buddySlot('cheer', 'buddy-big win-emoji')}
      <span class="win-stamp">${levelUp ? '🌟' : '✅'}</span>
      <h2>${levelUp ? `Niveau ${level()} !` : praise}</h2>
      ${how ? `<div class="speech win-how"><span aria-hidden="true">🧠</span> <span class="win-how-text">${how}</span></div>` : ''}
      ${lookWon.length ? `<div class="speech look-won"><span aria-hidden="true">🎁</span> Nouveau pour ton avatar : <strong>${lookWon.join(', ')}</strong> (sac → Mon look)</div>` : ''}
      ${cheer ? `<div class="speech progress-cheer">${cheerBy ? `<span class="cheer-face" aria-hidden="true">${companionSVG(cheerBy, 'cheer')}</span><b>${COMPANIONS[cheerBy].name}</b>` : '<span aria-hidden="true">📈</span>'} ${cheer}</div>` : ''}
      ${extras.map((x) => `<div class="speech team-extra" data-by="${x.by}"><span class="cheer-face" aria-hidden="true">${companionSVG(x.by, 'cheer')}</span><span><b>${COMPANIONS[x.by].name}</b> ${x.text}</span></div>`).join('')}
      ${fact ? `<div class="speech fun-fact"><span aria-hidden="true">💡</span> ${fact}</div>` : ''}
      ${w.starLine ? `<div class="speech star-line">${w.starLine}</div>` : ''}
      <div class="speech reward-item" style="display:flex; align-items:center; justify-content:center; gap:10px;">
        <span class="reward-emoji" data-gain-item style="font-size:2rem;">${it.emoji}</span>
        <span>${c.name} t'offre : <strong>${it.name}</strong>${boost > 1 ? ` <b class="boost">× ${boost}</b>` : ''}</span>
      </div>
      ${solo ? storyProgressHTML(currentWorld) : ''}
      ${
        bonus
          ? `<div class="speech" style="display:flex; align-items:center; justify-content:center; gap:10px; background:#FFF9E8;">
        <span data-gain-item style="font-size:2rem;">${ITEMS[bonus].emoji}</span>
        <span>Surprise ! <strong>${ITEMS[bonus].name}</strong> en plus ✨</span>
      </div>`
          : ''
      }
      ${w.starOffer ? starOfferHTML() : ''}
    </div>
    <button class="btn-primary" id="btn-yay">${party.active ? 'Au joueur suivant 👉' : 'Super !'}</button>
    ${party.active ? '' : '<button class="btn-ghost" id="btn-again">Encore une mission 🎮</button>'}
  `;
}

function winBindButtons() {
  setHandler(document.getElementById('btn-yay'), 'click', () => {
    playSound('tap');
    closeModal();
    renderLagon();
    // multijoueur : la main passe au joueur suivant après une réussite
    if (party.active) {
      passTurn('next');
      return;
    }
    // nouvelle île débloquée ? sinon l'équipe qui s'ouvre (niveau 10), sinon
    // peut-être un épisode de l'histoire
    setTimeout(() => {
      if (!checkNewIsland() && !maybeTeamOpening()) maybeStoryEpisode();
    }, 250);
  });
  const againBtn = document.getElementById('btn-again');
  if (againBtn)
    setHandler(againBtn, 'click', () => {
      playSound('tap');
      renderLagon();
      startMinigame();
    });
}

// tout nouveau contenu (ou la fermeture) invalide un éventuel minuteur de
// défi en cours — jamais de décompte qui tourne « dans le vide » — et une
// relance de question programmée après une erreur (anti-devinette) : sans
// ça, l'ancienne question pourrait réapparaître par-dessus un autre jeu.
onModalChange(() => {
  clearActiveTimer();
  clearPendingRetry();
  clearPendingRound(); // la réponse d'une manche qui attendait (les souvenirs)
  clearExplainEnd();
});
// La fenêtre se ferme (croix, Échap, clic à côté, « Plus tard ») : une mission
// étoile quittée en route s'arrête là. Sans ça, son badge ⭐ réapparaîtrait sur
// la prochaine fenêtre à en-tête (choix des jeux, espace parents) et le palier
// lu resterait celui du défi. La porte reste ouverte : le jeu rejoué est un défi.
onModalClose(() => {
  forgetSpokenHint();
  endStarMission();
});

export {
  clearActiveTimer,
  drawOther,
  EXPLAIN_MS,
  flashModal,
  livesBar,
  loseLife,
  onMissionWin,
  playGame,
  progressDots,
  registerGame,
  REVIEW_SHOW_MS,
  setMissionFact,
  setRoundHandlers,
  setSolution,
  setupLives,
  solSel,
  startMinigame,
  startTimerIfNeeded,
  stepOk,
  WIN_DELAY_LONG,
  winSoon,
};
