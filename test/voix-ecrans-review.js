/* ---------- Écrans de la révision espacée dans la garde de la voix ---------- */
const day = 'dayKey(new Date())';
const item = `{ k: 'math:2+3', p: { g: 'math', a: 2, b: 3, op: '+' }, t: 1,
  due: ${day}, box: 1, fails: 0, added: ${day} }`;

const REVIEW_SCENARIOS = [
  {
    name: 'proposition des souvenirs',
    covers: ['js/features/review/review.js#maybeOfferReview'],
    open: (ev) => ev(`state.review = { items: [${item}], offered: null }; maybeOfferReview()`),
    auto: [/J'ai un souvenir pour toi\. On joue ensemble\?/],
  },
  {
    name: 'fin des souvenirs',
    covers: ['js/features/review/review.js#reviewEnd'],
    open: async (ev, d) => {
      ev(`state.review = { items: [${item}], offered: null }; maybeOfferReview()`);
      d.getElementById('review-yes').click();
      await new Promise((resolve) => setTimeout(resolve, 30));
      const solution = ev('gameSolution[0]');
      d.querySelector(solution).click();
      await new Promise((resolve) => setTimeout(resolve, 30));
    },
    auto: [
      /J'ai un souvenir pour toi\. On joue ensemble\?/,
      /^Combien ça fait, 2 plus 3\?$/,
      /^5(?: étoile)?$/,
      /Bravo, ta mémoire a bien travaillé!/,
    ],
  },
];

module.exports = { REVIEW_SCENARIOS };
