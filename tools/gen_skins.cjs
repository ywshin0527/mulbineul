// 스킨 미리보기 생성: dev 서버를 띄운 상태에서 NODE_PATH=$(npm root -g) node tools/gen_skins.cjs
// public/models/skins/<id>.png (돌격소총에 스킨을 입힌 모습) — 스킨 상자 연출·무기고에 쓴다.
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
	const src = fs.readFileSync('src/core/weapons.js', 'utf8');
	const ids = [...src.matchAll(/^\t(\w+): xmas\('/gm)].map(m => m[1]);
	fs.mkdirSync('public/models/skins', { recursive: true });
	const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--no-sandbox'] });
	const p = await b.newPage({ viewport: { width: 640, height: 360 } });
	const extra = (process.env.SKIN_MODELS ?? '').split(',').filter(Boolean), outDir = process.env.SKIN_OUT ?? 'public/models/skins';
	fs.mkdirSync(outDir, { recursive: true });
	for (const id of ids) for (const m of ['stg', ...extra]) {
		await p.goto(`http://localhost:5173/tools/thumb.html?m=${m}&s=${id}`);
		await p.waitForFunction(() => window.done, null, { timeout: 30000 });
		await p.screenshot({ path: m === 'stg' ? `public/models/skins/${id}.png` : `${outDir}/${id}_${m}.png`, omitBackground: true });
		console.log(id, m);
	}
	await b.close();
})();
