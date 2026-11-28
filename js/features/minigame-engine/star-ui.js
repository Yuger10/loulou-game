/* ---------- Affichage du défi étoile dans le moteur ---------- */
import {
  inStarMission,
  lastGame,
  noteStarOffered,
  openStarDoor,
  starActive,
  starOf,
  starOfferDue,
} from '../adaptive/index.js';
import { pickRandom } from '../../shared/lib/index.js';
import { closeModal, onModalOpen, playSound, setHandler, speak } from '../../shared/ui/index.js';

const STAR_OFFER_TEXT =
  "Ce jeu, tu le connais par cœur ! Tu veux essayer un défi étoile ? C'est un cran plus difficile.";
const STAR_REFUSED_TEXT = "D'accord ! Le défi étoile t'attendra.";
const STAR_FAIL_TEXT = "Le défi étoile était très difficile. C'était courageux d'essayer !";

function starBadgeDecorate() {
  if (!starActive()) return;
  const head = document.querySelector('#modal-body .game-head');
  if (!head || head.querySelector('.star-badge')) return;
  head.insertAdjacentHTML('beforeend', '<span class="star-badge" role="img" aria-label="Défi étoile">⭐</span>');
}

function starBadgeRemove() {
  document.querySelectorAll('#modal-body .star-badge').forEach((el) => el.remove());
}

onModalOpen(() => setTimeout(starBadgeDecorate, 0));

/** @returns {{ on: boolean, open: boolean }} */
function starMissionState() {
  return { on: inStarMission(), open: starActive() };
}

/** @param {string | null} key */
function starBackText(key) {
  return key && starOf(key).won >= 1
    ? 'On revient à ton jeu habituel. Ton étoile reste à toi !'
    : "On revient à ton jeu habituel. Bravo d'avoir essayé !";
}

/** @param {{ on: boolean, open: boolean }} star @param {string | null} key */
function winStarLine(star, key) {
  if (!star.on || !key) return null;
  if (!star.open) return starBackText(key);
  return starOf(key).won === 1 ? 'Défi étoile réussi ! Ce jeu gagne son étoile ⭐' : 'Défi étoile réussi ⭐';
}

/** @param {{ on: boolean, open: boolean }} star @param {string | null} key */
function winStar(star, key) {
  const starOffer = !star.on && !!key && starOfferDue(key);
  if (starOffer && key) noteStarOffered(key);
  return { starLine: winStarLine(star, key), starOffer };
}

function starOfferHTML() {
  return `<div class="speech team-extra star-offer">
        <span class="so-txt">${STAR_OFFER_TEXT}</span>
        <span class="so-btns"><button type="button" class="btn-small" id="btn-star-yes">⭐ Oui !</button><button type="button" class="btn-small ghost" id="btn-star-no">Pas maintenant</button></span>
      </div>`;
}

/** @param {string | null} key @param {{ playGame: (key: string) => void, renderLagon: () => void }} actions */
function winBindStarOffer(key, actions) {
  const yes = document.getElementById('btn-star-yes');
  const no = document.getElementById('btn-star-no');
  if (!key || !yes || !no) return;
  setHandler(yes, 'click', () => {
    playSound('tap');
    openStarDoor(key);
    closeModal();
    actions.renderLagon();
    actions.playGame(key);
  });
  setHandler(no, 'click', () => {
    playSound('tap');
    const box = document.querySelector('#modal-body .star-offer');
    if (box) box.textContent = STAR_REFUSED_TEXT;
    speak(STAR_REFUSED_TEXT);
  });
}

/** @param {{ on: boolean, open: boolean }} star @param {string} who */
function failTexts(star, who) {
  const msg = star.open
    ? STAR_FAIL_TEXT
    : pickRandom([
        `Ce n'est pas grave${who ? ' ' + who : ''} ! On réessaie ?`,
        `Presque ! Tu vas y arriver la prochaine fois.`,
        `Oups ! Regarde bien et réessaie 👀`,
      ]);
  return { msg, back: star.on ? starBackText(lastGame) : '' };
}

export { STAR_OFFER_TEXT, failTexts, starBadgeRemove, starMissionState, starOfferHTML, winBindStarOffer, winStar };
