import { createRenderer } from './engine/render.js';
import { Input } from './game/input.js';
import { createHud } from './game/hud.js';
import { Game } from './game/game.js';
import { createUi } from './game/ui.js';
import { CHAPTERS, ENDING } from './core/story.js';
import { WEAPON_ORDER, WEAPONS } from './core/weapons.js';
import { loadSave, writeSave, applyResult, defaultSave } from './core/progress.js';
import * as sfx from './engine/audio.js';
import { preloadWeaponModels } from './engine/viewmodel.js';
import { isTouchDevice, createTouchControls } from './game/touch.js';

const canvas = document.getElementById('game');
const rd = createRenderer(canvas);
const input = new Input(canvas);
const hud = createHud();
const game = new Game(rd, input, hud);
let save = loadSave(localStorage);
let lastCfg = null, lastChapter = null;

const applySettings = () => { game.settings = save.settings; sfx.setVolume(save.settings.volume); };
applySettings();

const ui = createUi({
	save: () => save,
	setSave: (s, quiet) => { save = s; writeSave(localStorage, save); applySettings(); },
	markIntro: () => { save.seenIntro = true; writeSave(localStorage, save); },
	resetSave: () => { save = defaultSave(); writeSave(localStorage, save); applySettings(); },
	startMatch,
});

function startMatch(cfg) {
	sfx.resumeAudio();
	const unlocked = WEAPON_ORDER.filter(id => WEAPONS[id].unlockChapter <= save.chapter);
	lastCfg = { ...cfg, skin: save.skin, unlocked };
	lastChapter = cfg.chapterIndex ?? null;
	ui.hideAll();
	game.startMatch(lastCfg);
	input.enabled = true; input.lock();
}

game.onMatchEnd = (r) => {
	input.enabled = false;
	const before = save.chapter;
	save = applyResult(save, r); writeSave(localStorage, save);
	game.menuScene('vault');
	const cleared = r.won && r.chapterIndex !== undefined && r.chapterIndex === before;
	const finish = () => ui.result(r, cleared && save.chapter < CHAPTERS.length);
	if (cleared) {
		const lines = [...CHAPTERS[r.chapterIndex].outro, ...(r.chapterIndex === CHAPTERS.length - 1 ? ENDING : [])];
		ui.playCine(lines, finish);
	} else finish();
};

input.onLockChange = (locked) => {
	if (!locked && ['live', 'countdown', 'roundEnd'].includes(game.state)) { game.paused = true; ui.show('pause'); }
};
let touch = null;
if (isTouchDevice()) {
	document.body.classList.add('is-touch');
	touch = createTouchControls(input, { onPause: () => input.unlock() });
	const show = hud.showHud; hud.showHud = (v) => { show(v); touch.show(v); };
}
const resume = () => { sfx.resumeAudio(); ui.hideAll(); game.paused = false; input.enabled = true; input.lock(); };
document.getElementById('p-resume').onclick = resume;
document.getElementById('p-quit').onclick = () => { game.stopMatch(); game.paused = false; input.enabled = false; toMenu(); };
document.getElementById('r-menu').onclick = toMenu;
document.getElementById('r-retry').onclick = () => { if (lastCfg) startMatch(lastCfg); };
document.getElementById('r-next').onclick = () => { if (lastChapter !== null) ui.startChapter(save.chapter); };
document.addEventListener('pointerdown', () => sfx.resumeAudio(), { once: true });

await preloadWeaponModels();
const toMenu = () => { game.menuScene(['skyline', 'foundry', 'vault'][Math.floor(Math.random() * 3)]); ui.show('menu'); };
toMenu();
let last = performance.now();
function frame(now) {
	const dt = Math.min(0.05, (now - last) / 1000); last = now;
	game.update(dt);
	requestAnimationFrame(frame);
}
requestAnimationFrame(frame);

window.__rz = { game, input, save: () => save, ui, startMatch };
