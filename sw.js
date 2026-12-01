const CACHE = 'lagon-v79.1';
const VOICE_CACHE = 'lagon-voix';
const FILES = [
  './','./index.html','./manifest.json','./icon.svg','./icon-192.png','./icon-512.png',
  './icon-180.png','./js/shared/styles/base.css','./js/features/island/island-view.css','./js/entities/world/world-themes.css','./js/features/map/map.css','./js/features/minigames/simon/simon.css',
  './js/features/minigames/sequence/sequence.css','./js/features/profile/welcome.css','./js/features/quests/quests.css','./js/features/bag/bag.css','./js/features/market/market.css','./js/shared/ui/views.css',
  './js/shared/ui/modal.css','./js/features/minigame-engine/engine.css','./js/shared/ui/feedback.css','./js/features/party/party.css','./js/features/party/race.css','./js/shared/styles/interface-v12.css',
  './js/shared/styles/pointer-v13.css','./js/features/minigame-engine/deck-v13.css','./js/features/minigame-engine/outcome-v14.css','./js/shared/styles/responsive-v14.css','./js/features/minigames/math/math.css','./js/features/minigames/reading/reading.css',
  './js/features/minigames/grammar/grammar.css','./js/features/minigames/volume/volume.css','./js/features/minigames/compare/compare.css','./js/features/minigames/money/money.css','./js/shared/styles/design-system-v21.css','./js/features/minigame-engine/board-v21.css',
  './js/features/minigame-engine/timer.css','./js/entities/companion/companions.css','./js/shared/styles/devices.css','./js/features/gains/gains.css','./js/features/minigames/clock/clock.css','./js/features/minigames/calendar/calendar.css',
  './js/features/story/story.css','./js/features/minigames/calc/calc.css','./js/features/minigames/shapes/shapes.css','./js/features/minigames/planets/planets.css','./js/features/backup/backup.css','./js/features/parents/parents.css',
  './js/features/update/update.css','./js/features/adaptive/adaptive.css','./js/features/wardrobe/wardrobe.css','./js/shared/ui/icons.css','./js/features/seasons/seasons.css','./js/features/minigames/jigsaw/jigsaw.css',
  './js/features/gifts/gifts.css','./js/features/story/episodes.css','./js/features/hints/hints.css','./js/features/companion-team/team.css','./js/features/squishies/squishies.css','./js/features/minigames/nesting/nesting.css',
  './js/features/minigames/cubes/cubes.css','./js/features/minigames/packs/packs.css','./js/features/minigames/shelf/shelf.css','./js/features/minigames/share/share.css','./js/features/minigames/recipe/recipe.css','./js/features/minigames/rhythm/rhythm.css',
  './js/features/minigames/pitch/pitch.css','./js/features/minigames/lifecycle/lifecycle.css','./js/features/minigames/ladybugs/ladybugs.css','./js/features/minigames/potions/potions.css','./js/features/minigames/mirror/mirror.css','./js/features/review/review.css',
  './js/features/minigames/trace/trace.css','./js/features/minigames/length/length.css','./js/features/minigames/tens/tens.css','./js/features/minigames/order/order.css','./js/features/minigames/problems/problems.css','./js/features/minigames/code/code.css',
  './js/features/minigames/coding/coding.css','./js/features/minigames/sentence/sentence.css','./js/features/xylophone/xylophone.css','./js/features/minigames/notes/notes.css','./js/features/minigames/melody/melody.css','./js/features/island/island.css',
  './js/entities/character/characters.css','./js/features/settings/settings.css','./js/features/rest/rest.css','./js/shared/ui/nav.css','./js/shared/ui/form.css','./js/shared/styles/voice.css',
  './js/shared/lib/random.js','./js/shared/lib/events.js','./js/shared/lib/version.js','./js/shared/lib/text.js','./js/shared/lib/spoken.js','./js/shared/lib/storage.js',
  './js/shared/lib/index.js','./js/shared/ui/handlers.js','./js/shared/ui/icons.js','./js/shared/ui/sound.js','./js/shared/ui/voice-clips.js','./js/shared/ui/voice-choice.js',
  './js/shared/ui/voice-cache.js','./js/shared/ui/voice-player.js','./js/shared/ui/voice.js','./js/shared/ui/listen.js','./js/shared/ui/feedback.js','./js/shared/ui/modal.js',
  './js/shared/ui/confirm.js','./js/shared/ui/form.js','./js/shared/ui/views.js','./js/shared/ui/index.js','./js/entities/words/words.js','./js/entities/words/index.js',
  './js/entities/squishy/squishies-s3.js','./js/entities/squishy/squishies.js','./js/entities/squishy/index.js','./js/entities/review/review.js','./js/entities/review/index.js','./js/entities/game-state/state.js',
  './js/entities/game-state/index.js','./js/entities/item/items.js','./js/entities/item/index.js','./js/entities/character/characters-concert.js','./js/entities/character/characters-s3.js','./js/entities/character/characters.js',
  './js/entities/character/characters-art-s2.js','./js/entities/character/characters-art-s3-concert.js','./js/entities/character/characters-art-s3.js','./js/entities/character/characters-art.js','./js/entities/character/index.js','./js/entities/world/worlds-s3.js',
  './js/entities/world/worlds.js','./js/entities/world/availability.js','./js/entities/world/index.js','./js/entities/difficulty/difficulty.js','./js/entities/difficulty/difficulty-s2.js','./js/entities/difficulty/difficulty-s3.js',
  './js/entities/difficulty/difficulty-s3-concert.js','./js/entities/difficulty/game-types.js','./js/entities/difficulty/age.js','./js/entities/difficulty/index.js','./js/entities/companion/companions.js','./js/entities/companion/index.js',
  './js/entities/player/avatars.js','./js/entities/player/profiles.js','./js/entities/player/party-state.js','./js/entities/player/index.js','./js/entities/season/season.js','./js/entities/season/index.js',
  './js/features/wallet/wallet.js','./js/features/wallet/index.js','./js/features/gains/gains.js','./js/features/gains/index.js','./js/features/screen/screen.js','./js/features/screen/index.js',
  './js/features/hints/hints.js','./js/features/hints/index.js','./js/features/xylophone/xylophone.js','./js/features/xylophone/xylo-gold.js','./js/features/xylophone/index.js','./js/features/adaptive/session.js',
  './js/features/adaptive/skill-status.js','./js/features/adaptive/day.js','./js/features/adaptive/stars.js','./js/features/adaptive/star-doors.js','./js/features/adaptive/skills.js','./js/features/adaptive/game-diff.js',
  './js/features/adaptive/adaptive.js','./js/features/adaptive/index.js','./js/features/music/music.js','./js/features/music/index.js','./js/features/party/turn-bar.js','./js/features/party/party.js',
  './js/features/party/race.js','./js/features/party/index.js','./js/features/squishies/squishies.js','./js/features/squishies/squishy-crate-rules.js','./js/features/squishies/squishy-art-s3.js','./js/features/squishies/squishy-art.js',
  './js/features/squishies/squishy-crate-view.js','./js/features/squishies/squishy-crate-box.js','./js/features/squishies/squishy-crates.js','./js/features/squishies/squishy-room.js','./js/features/squishies/index.js','./js/features/story/grisou.js',
  './js/features/story/finale.js','./js/features/story/story-s3.js','./js/features/story/zap-map.js','./js/features/story/finale3.js','./js/features/story/story.js','./js/features/story/episodes.js',
  './js/features/story/index.js','./js/features/wardrobe/wardrobe.js','./js/features/wardrobe/index.js','./js/features/bag/bag.js','./js/features/bag/index.js','./js/features/quests/quests.js',
  './js/features/quests/index.js','./js/features/seasons/seasons.js','./js/features/seasons/index.js','./js/features/profile/profile.js','./js/features/profile/topbar.js','./js/features/profile/index.js',
  './js/features/gifts/gifts.js','./js/features/gifts/index.js','./js/features/island/tickle.js','./js/features/island/island-view.js','./js/features/island/island-s3.js','./js/features/island/island.js',
  './js/features/island/index.js','./js/features/companion-team/team.js','./js/features/companion-team/specialties.js','./js/features/companion-team/index.js','./js/features/map/next-step.js','./js/features/map/map.js',
  './js/features/map/index.js','./js/features/minigame-engine/answer-errors.js','./js/features/minigame-engine/engine.js','./js/features/minigame-engine/progress.js','./js/features/minigame-engine/star-ui.js','./js/features/minigame-engine/win-rewards.js',
  './js/features/minigame-engine/index.js','./js/features/review/review.js','./js/features/review/index.js','./js/features/minigames/memory/memory.js','./js/features/minigames/memory/index.js','./js/features/minigames/count/count.js',
  './js/features/minigames/count/index.js','./js/features/minigames/intruder/intruder.js','./js/features/minigames/intruder/index.js','./js/features/minigames/simon/simon.js','./js/features/minigames/simon/index.js','./js/features/minigames/sequence/sequence.js',
  './js/features/minigames/sequence/index.js','./js/features/minigames/puzzle/puzzle.js','./js/features/minigames/puzzle/index.js','./js/features/minigames/math/math.js','./js/features/minigames/math/index.js','./js/features/minigames/reading/reading.js',
  './js/features/minigames/reading/index.js','./js/features/minigames/grammar/grammar.js','./js/features/minigames/grammar/index.js','./js/features/minigames/volume/volume.js','./js/features/minigames/volume/index.js','./js/features/minigames/compare/compare.js',
  './js/features/minigames/compare/index.js','./js/features/minigames/money/money.js','./js/features/minigames/money/index.js','./js/features/minigames/clock/clock.js','./js/features/minigames/clock/index.js','./js/features/minigames/calendar/calendar.js',
  './js/features/minigames/calendar/index.js','./js/features/minigames/calc/explain.js','./js/features/minigames/calc/calc.js','./js/features/minigames/calc/index.js','./js/features/minigames/shapes/shapes.js','./js/features/minigames/shapes/index.js',
  './js/features/minigames/planets/planets.js','./js/features/minigames/planets/index.js','./js/features/minigames/jigsaw/jigsaw.js','./js/features/minigames/jigsaw/index.js','./js/features/minigames/nesting/nesting.js','./js/features/minigames/nesting/index.js',
  './js/features/minigames/cubes/cubes.js','./js/features/minigames/cubes/index.js','./js/features/minigames/packs/packs.js','./js/features/minigames/packs/index.js','./js/features/minigames/shelf/shelf.js','./js/features/minigames/shelf/index.js',
  './js/features/minigames/share/share.js','./js/features/minigames/share/index.js','./js/features/minigames/recipe/recipe.js','./js/features/minigames/recipe/index.js','./js/features/minigames/rhythm/rhythm.js','./js/features/minigames/rhythm/index.js',
  './js/features/minigames/pitch/pitch.js','./js/features/minigames/pitch/index.js','./js/features/minigames/lifecycle/lifecycle.js','./js/features/minigames/lifecycle/index.js','./js/features/minigames/ladybugs/ladybugs.js','./js/features/minigames/ladybugs/index.js',
  './js/features/minigames/potions/potions.js','./js/features/minigames/potions/index.js','./js/features/minigames/mirror/mirror.js','./js/features/minigames/mirror/index.js','./js/features/minigames/trace/trace-glyphs.js','./js/features/minigames/trace/trace-judge.js',
  './js/features/minigames/trace/trace-draw.js','./js/features/minigames/trace/trace-input.js','./js/features/minigames/trace/trace.js','./js/features/minigames/trace/index.js','./js/features/minigames/length/length-build.js','./js/features/minigames/length/length-draw.js',
  './js/features/minigames/length/length.js','./js/features/minigames/length/index.js','./js/features/minigames/tens/tens-build.js','./js/features/minigames/tens/tens-draw.js','./js/features/minigames/tens/tens-hints.js','./js/features/minigames/tens/tens.js',
  './js/features/minigames/tens/index.js','./js/features/minigames/order/order-build.js','./js/features/minigames/order/order-draw.js','./js/features/minigames/order/order.js','./js/features/minigames/order/index.js','./js/features/minigames/problems/problems-bank.js',
  './js/features/minigames/problems/problems-draw.js','./js/features/minigames/problems/problems-coach.js','./js/features/minigames/problems/problems-schema.js','./js/features/minigames/problems/problems-auto.js','./js/features/minigames/problems/problems-hints.js','./js/features/minigames/problems/problems-play.js',
  './js/features/minigames/problems/problems-example.js','./js/features/minigames/problems/problems-solution.js','./js/features/minigames/problems/problems.js','./js/features/minigames/problems/index.js','./js/features/minigames/code/code-make.js','./js/features/minigames/code/code-draw.js',
  './js/features/minigames/code/code-hints.js','./js/features/minigames/code/code.js','./js/features/minigames/code/index.js','./js/features/minigames/coding/coding-grid.js','./js/features/minigames/coding/coding-draw.js','./js/features/minigames/coding/coding-hints.js',
  './js/features/minigames/coding/coding.js','./js/features/minigames/coding/index.js','./js/features/minigames/sentence/sentence-bank.js','./js/features/minigames/sentence/sentence.js','./js/features/minigames/sentence/index.js','./js/features/minigames/notes/notes.js',
  './js/features/minigames/notes/index.js','./js/features/minigames/melody/melody-tunes.js','./js/features/minigames/melody/melody.js','./js/features/minigames/melody/index.js','./js/features/market/market.js','./js/features/market/index.js',
  './js/features/backup/backup.js','./js/features/backup/index.js','./js/features/players/profiles-ui.js','./js/features/players/index.js','./js/features/update/update.js','./js/features/update/index.js',
  './js/features/parents/bilan-tips.js','./js/features/parents/bilan.js','./js/features/parents/parents.js','./js/features/parents/storage-alert.js','./js/features/parents/voice-card.js','./js/features/parents/index.js',
  './js/features/rest/rest.js','./js/features/rest/index.js','./js/features/settings/settings.js','./js/features/settings/index.js','./js/app/init.js','./js/app/main.js'
];
self.addEventListener('install', e=>{
  // cache:'reload' : les fichiers viennent du site, jamais du cache HTTP du navigateur
  // (sinon une nouvelle version pourrait garder d'anciens fichiers)
  e.waitUntil(caches.open(CACHE).then(c=>c.addAll(FILES.map(f=> new Request(f, { cache:'reload' })))).then(()=>self.skipWaiting()));
});
self.addEventListener('message', e=>{
  if(e.data==='skipWaiting') self.skipWaiting();
});
self.addEventListener('activate', e=>{
  e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k!==CACHE&&k!==VOICE_CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim()));
});
self.addEventListener('fetch', e=>{
  if(e.request.method!=='GET') return;
  /* voix: début (écrit par test/tools/sync.js) */
  const vu = new URL(e.request.url);
  if(vu.origin===self.location.origin && /\/voix\/[0-9a-f]{12}\.mp3$/.test(vu.pathname)){ e.respondWith(caches.open(VOICE_CACHE).then(c=>c.match(e.request).then(hit=> hit || fetch(e.request).then(res=>{ if(res.status===200) c.put(e.request, res.clone()).catch(()=>{}); return res; })))); return; }
  /* voix: fin */
  // fichiers du jeu : on demande toujours au site s'ils ont changé (no-cache), pour
  // ne jamais mélanger anciens et nouveaux modules juste après une mise à jour.
  // Les pages (navigate) et les polices de Google gardent la requête d'origine.
  const ours = e.request.mode !== 'navigate' && new URL(e.request.url).origin === self.location.origin;
  e.respondWith(
    fetch(ours ? new Request(e.request, { cache:'no-cache' }) : e.request).then(res=>{
      const copy = res.clone();
      caches.open(CACHE).then(c=>c.put(e.request, copy)).catch(()=>{});
      return res;
    }).catch(()=>caches.match(e.request))
  );
});
