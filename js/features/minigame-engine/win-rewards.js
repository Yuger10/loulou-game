/* ---------- Récompenses et éloges de victoire ---------- */
import { hello, save, state } from '../../entities/game-state/index.js';
import { addItem } from '../../entities/item/index.js';
import { availableItems } from '../../entities/world/index.js';
import { pickRandom, random } from '../../shared/lib/index.js';
import { bonusChallenge, inBonusChallenge } from '../adaptive/index.js';
import { markSeen, renderBadge } from '../bag/index.js';
import { currentChar } from '../island/index.js';
import { questProgress } from '../quests/index.js';

/** @param {typeof import('../../entities/character/index.js').CHARACTERS[string]} c */
function winGiveLoot(c) {
  const key = pickRandom(c.loot);
  const bonus = random() < 0.2 ? pickRandom(availableItems()) : null;
  const boost = inBonusChallenge() ? 2 : 1;
  if (boost > 1 && bonusChallenge) bonusChallenge.won = true;
  addItem(key, boost);
  markSeen(key);
  if (bonus) {
    addItem(bonus, 1);
    markSeen(bonus);
  }
  state.newItems += bonus ? 2 : 1;
  save();
  renderBadge();
  questProgress('win', null, 1);
  questProgress('char', currentChar, 1);
  questProgress('collect', key, 1);
  if (bonus) questProgress('collect', bonus, 1);
  return { key, bonus, boost };
}

/** @param {string} who @returns {string[]} */
function winPraises(who) {
  return [
    `Bravo${who}, bien joué !`,
    `Super${who}, tu as bien cherché !`,
    `Génial, c'est réussi !`,
    `Waouh${who}, tu as bien réfléchi !`,
    `Incroyable, tu as tout trouvé !`,
    `Tu as bien travaillé ! 💪`,
  ].map((p) => p.replace(/ ([!?])/g, '\u00a0$1'));
}

function winPraise() {
  const who = hello();
  return pickRandom(winPraises(who ? ' ' + who : ''));
}

export { winGiveLoot, winPraise };
