/* ---------- Suivi d'une mauvaise réponse en solo ---------- */
import { inBonusChallenge, noteAnswerError, noteStarError } from '../adaptive/index.js';
import { currentHintQuestion } from '../hints/index.js';
import { emit } from '../../shared/lib/index.js';
import { starBadgeRemove } from './star-ui.js';

/**
 * @param {HTMLElement | null} el réponse touchée, ou null si le temps a expiré
 */
function recordSoloMistake(el) {
  noteAnswerError(); // pour l'espace parents
  // Deux erreurs d'affilée ferment le défi étoile sans interrompre la mission.
  if (noteStarError()) starBadgeRemove();
  // Le temps écoulé ne représente aucune réponse à conserver comme souvenir.
  if (!el || inBonusChallenge()) return;
  const { kind, q } = currentHintQuestion();
  if (kind) emit('answer:wrong', { kind, q });
}

export { recordSoloMistake };
