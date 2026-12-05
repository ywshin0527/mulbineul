// 무기고용 썸네일 생성: dev 서버(npm run dev, 5173)를 띄운 상태에서 실행
// NODE_PATH=$(npm root -g) node tools/gen_thumbs.cjs
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
	const meta = JSON.parse(fs.readFileSync('public/models/models.json', 'utf8'));
	fs.mkdirSync('public/models/thumbs', { recursive: true });
	const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--no-sandbox'] });
	const p = await b.newPage({ viewport: { width: 640, height: 360 } });
	for (const n of (process.env.ONLY ? process.env.ONLY.split(',') : Object.keys(meta))) {
		await p.goto(`http://localhost:5173/tools/thumb.html?m=${n}`);
		await p.waitForFunction(() => window.done, null, { timeout: 30000 });
		await p.screenshot({ path: `public/models/thumbs/${n}.png`, omitBackground: true });
		console.log(n);
	}
	await b.close();
})();
