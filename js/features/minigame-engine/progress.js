/** @param {number} done étapes réussies @param {number} total */
function progressDots(done, total) {
  return `<div class="game-progress">${Array.from({ length: total }, (_, i) => `<i class="${i < done ? 'on' : ''}"></i>`).join('')}</div>`;
}

export { progressDots };
