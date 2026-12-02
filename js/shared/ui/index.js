/* Slice « shared-ui » (couche shared) : son API publique. Les autres slices
   n'importent que ce fichier (vérifié par test/slices.test.js). */
export { setHandler } from './handlers.js';
export { uiIcon } from './icons.js';
export {
  audioCtx,
  ensureAudioCtx,
  musicBusNode,
  playNote,
  playSound,
  setAudioPrefsSource,
  soundModeLabel,
} from './sound.js';
export { VOICE_SERVICE } from './voice-clips.js';
export {
  bindSpeakButtons,
  emojiWord,
  keepSpeech,
  newVoiceScene,
  speak,
  speechBubble,
  stopSpeech,
  voiceOfflineState,
} from './voice.js';
// l'écoute au doigt s'installe au chargement (un écouteur pour tout le jeu)
import './listen.js';
export { confetti, giggle, onWrongFeedback, shakeEl, showToast, vibrate, wrongFeedback } from './feedback.js';
export { closeModal, onModalChange, onModalClose, onModalOpen, openModal, requestCloseModal } from './modal.js';
export { askConfirm } from './confirm.js';
export { bindForm, formSheet } from './form.js';
export { onViewChange, registerView, setNavLabel, switchView } from './views.js';
