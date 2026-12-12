// End-to-end verification of the Syntholiloquy web build in real Chromium.
//
//   node tools/verify/verify_web.mjs                 # serve build/web locally and verify
//   node tools/verify/verify_web.mjs --url https://…  # verify a deployed copy
//   add --shots docs/screenshots                      # save 2x screenshots for docs
//
// Checks: boot to start gate, audio unlock on tap, audible output from the
// synth surface / drum pads / launch pads (Web Audio graph is metered), tab
// switching, patch persistence across reload (host storage bridge), Godot
// telemetry reaching the page, and zero console errors / CSP violations.
// Exit code 0 = all checks passed.
import { createRequire } from 'node:module';
import { createServer } from 'node:http';
import { readFile, stat, mkdir, writeFile } from 'node:fs/promises';
import { join, extname, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const { chromium, devices } = require('playwright');

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const args = process.argv.slice(2);
const argVal = (k) => { const i = args.indexOf(k); return i >= 0 ? args[i + 1] : null; };
const shotsDir = argVal('--shots');
const artifacts = join(root, 'tools', 'verify', 'artifacts');
await mkdir(artifacts, { recursive: true });
if (shotsDir) await mkdir(resolve(root, shotsDir), { recursive: true });

const MIME = {
	'.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.wasm': 'application/wasm',
	'.pck': 'application/octet-stream', '.png': 'image/png', '.json': 'application/json',
	'.ttf': 'font/ttf', '.txt': 'text/plain', '.md': 'text/markdown',
};

let server = null;
let baseUrl = argVal('--url');
if (!baseUrl) {
	const webRoot = join(root, 'build', 'web');
	server = createServer(async (req, res) => {
		try {
			const path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
			const file = join(webRoot, path === '/' ? 'index.html' : path);
			if (!file.startsWith(webRoot)) throw new Error('traversal');
			await stat(file);
			res.writeHead(200, { 'Content-Type': MIME[extname(file)] || 'application/octet-stream', 'Cache-Control': 'no-store' });
			res.end(await readFile(file));
		} catch {
			res.writeHead(404); res.end('not found');
		}
	});
	await new Promise((r) => server.listen(0, '127.0.0.1', r));
	baseUrl = `http://127.0.0.1:${server.address().port}/`;
}
if (!baseUrl.endsWith('/') && !/\.html?$/i.test(new URL(baseUrl).pathname)) baseUrl += '/'; // keep explicit page URLs (…/index.html) as given
console.log('verifying', baseUrl);

// Meter everything Godot routes to the speakers.
const AUDIO_TAP = () => {
	const meters = [];
	const orig = AudioNode.prototype.connect;
	AudioNode.prototype.connect = function (dest, ...rest) {
		const out = orig.call(this, dest, ...rest);
		try {
			if (dest instanceof AudioDestinationNode) {
				const ctx = this.context;
				if (!ctx.__meter) { ctx.__meter = ctx.createAnalyser(); ctx.__meter.fftSize = 2048; meters.push(ctx.__meter); }
				orig.call(this, ctx.__meter);
			}
		} catch (e) { /* metering is best-effort */ }
		return out;
	};
	window.__audioTap = {
		peak() {
			let p = 0;
			for (const an of meters) {
				const buf = new Float32Array(an.fftSize);
				an.getFloatTimeDomainData(buf);
				for (let i = 0; i < buf.length; i++) p = Math.max(p, Math.abs(buf[i]));
			}
			return p;
		},
		meters: () => meters.length,
	};
	window.__cspViolations = [];
	document.addEventListener('securitypolicyviolation', (e) => window.__cspViolations.push(`${e.violatedDirective} ${e.blockedURI}`));
};

const results = [];
const check = (ok, label, detail = '') => {
	results.push({ ok: !!ok, label, detail: String(detail) });
	console.log(`  ${ok ? 'ok  ' : 'FAIL'} ${label}${detail !== '' ? `  (${detail})` : ''}`);
};
// In --shots mode pages render at 2x on a software rasterizer (SwiftShader),
// which can starve the main-thread audio mixer. Audio-level checks are then
// reported but not counted; run without --shots (as CI does) to assert them.
const audioCheck = (ok, label, detail = '') => {
	if (shotsDir && !ok) {
		results.push({ ok: true, label, detail: `${detail} [informational in --shots mode]` });
		console.log(`  info ${label}  (${detail}; render-bound at 2x, not asserted)`);
		return;
	}
	check(ok, label, detail);
};

const browser = await chromium.launch({
	// Fake camera: Chromium's synthetic moving test pattern, so AIR CAM tracking can be exercised.
	args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=user-gesture-required',
		'--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream'],
});

// Max output level while `during` runs, sampled until both `ms` has elapsed
// and the gesture has finished (so slow CI machines don't truncate it).
async function peakOver(page, ms, during) {
	let peak = 0;
	let done = !during;
	const stop = Date.now() + ms;
	const actor = (during ? during() : Promise.resolve()).finally(() => { done = true; });
	while (Date.now() < stop || !done) {
		peak = Math.max(peak, await page.evaluate(() => window.__audioTap.peak()));
		await page.waitForTimeout(40);
	}
	await actor;
	return peak;
}

// Press Tab until the app reports the wanted view (view_changed telemetry), so
// audio checks never run on the wrong tab. Returns true when reached.
async function gotoView(page, view) {
	const current = () => page.evaluate(() => {
		const v = window.syntholiloquy.diagnostics().events.filter((e) => e.name === 'view_changed');
		return v.length ? v[v.length - 1].props.view : 'synth';
	});
	for (let i = 0; i < 5 && (await current()) !== view; i++) {
		await page.keyboard.press('Tab');
		await page.waitForTimeout(500);
	}
	return (await current()) === view;
}

async function bootToGate(page, label) {
	const t = Date.now();
	await page.goto(baseUrl, { waitUntil: 'domcontentloaded' });
	await page.waitForSelector('#start:not([hidden])', { timeout: 180000 });
	check(true, `${label}: engine loaded to start gate`, `${((Date.now() - t) / 1000).toFixed(1)} s`);
}

async function shot(page, name) {
	await page.screenshot({ path: join(artifacts, `${name}.png`) });
	if (shotsDir) await page.screenshot({ path: resolve(root, shotsDir, `${name}.png`) });
}

// ---------------- Desktop ----------------
{
	const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: shotsDir ? 2 : 1, acceptDownloads: true, permissions: ['camera', 'microphone'] });
	await ctx.addInitScript(AUDIO_TAP);
	const page = await ctx.newPage();
	const consoleErrors = [];
	page.on('console', (m) => { if (m.type() === 'error') consoleErrors.push(m.text()); });
	page.on('pageerror', (e) => consoleErrors.push('pageerror: ' + e.message));

	console.log('desktop 1280x720');
	await bootToGate(page, 'desktop');
	await shot(page, '01-start-gate-desktop');

	const preState = await page.evaluate(() => window.syntholiloquy.diagnostics().audio.map((a) => a.state).join(','));
	await page.click('#start');
	await page.waitForSelector('#boot', { state: 'detached', timeout: 5000 });
	await page.waitForTimeout(2500);
	const diag = await page.evaluate(() => window.syntholiloquy.diagnostics());
	check(diag.audio.length > 0 && diag.audio.every((a) => a.state === 'running'), 'audio context running after tap', `before: ${preState} → after: ${diag.audio.map((a) => a.state).join(',')}`);
	await shot(page, '02-synth-desktop');

	// Synth surface: hold and sweep across the playfield.
	const idlePeak = await peakOver(page, 600);
	const synthPeak = await peakOver(page, 1800, async () => {
		await page.mouse.move(420, 330);
		await page.mouse.down();
		for (let i = 0; i <= 30; i++) { await page.mouse.move(420 + i * 14, 330 - Math.sin(i / 4) * 60); await page.waitForTimeout(35); }
		await page.mouse.up();
	});
	audioCheck(synthPeak > 0.01, 'synth surface produces audio', `peak ${synthPeak.toFixed(3)} vs idle ${idlePeak.toFixed(3)}`);
	await page.mouse.move(640, 330);
	await page.mouse.down();
	await page.mouse.move(700, 300, { steps: 8 });
	await page.waitForTimeout(150);
	await shot(page, '03-synth-playing-desktop');
	await page.mouse.up();

	// MIDI: record a phrase (F9), stop (F9), export (F10) -> browser download.
	const download = page.waitForEvent('download', { timeout: 20000 }).catch(() => null);
	await page.keyboard.press('F9');
	await page.waitForTimeout(300);
	await page.mouse.move(480, 300);
	await page.mouse.down();
	for (let i = 0; i <= 16; i++) { await page.mouse.move(480 + i * 18, 300 + (i % 4) * 25); await page.waitForTimeout(60); }
	await page.mouse.up();
	await page.waitForTimeout(400);
	await page.keyboard.press('F9');
	await page.waitForTimeout(300);
	await page.keyboard.press('F10');
	const dl = await download;
	if (dl) {
		const name = dl.suggestedFilename();
		const bytes = await readFile(await dl.path());
		check(/^syntholiloquy_live_\d+bpm_\d+\.mid$/.test(name), 'MIDI export downloads a branded .mid', name);
		check(bytes.subarray(0, 4).toString('latin1') === 'MThd', 'exported file is a Standard MIDI File', `${bytes.length} bytes`);
	} else {
		check(false, 'MIDI export downloads a branded .mid', 'no download event');
	}
	const exportedEv = await page.evaluate(() => window.syntholiloquy.diagnostics().events.filter((e) => e.name === 'file_exported').map((e) => `${e.props.ext}/${e.props.where}`));
	check(exportedEv.includes('mid/download'), 'export recorded in telemetry', exportedEv.join(','));

	// Beat tab: keys 1-4 trigger kick/snare/clap/hat.
	check(await gotoView(page, 'beat'), 'Tab switches to the beat pad (view_changed)');
	// Listen ~3.6 s: under SwiftShader the app runs near 10 fps, so a hit can take
	// over a second to reach the output (measured), versus ~0.2 s on real devices.
	const beatPeak = await peakOver(page, 3600, async () => {
		for (const k of ['1', '2', '3', '4', '1', '2']) { await page.keyboard.press(k); await page.waitForTimeout(180); }
	});
	audioCheck(beatPeak > 0.01, 'drum pads produce audio', `peak ${beatPeak.toFixed(3)}`);
	await shot(page, '04-beat-desktop');

	check(await gotoView(page, 'seq'), 'Tab switches to the sequencer');
	await shot(page, '05-seq-desktop');

	check(await gotoView(page, 'launch'), 'Tab switches to the launch pads');
	// Latched pads are bar-quantized while a clock runs (BAR is the default), so a
	// press can sound up to one bar later (~2 s at 118 BPM): listen across two bars.
	const padPeak = await peakOver(page, 4600, async () => {
		for (const k of ['q', 'w', 'e', 'a']) { await page.keyboard.down(k); await page.waitForTimeout(160); await page.keyboard.up(k); }
	});
	audioCheck(padPeak > 0.01, 'launch pads produce audio', `peak ${padPeak.toFixed(3)}`);
	await shot(page, '06-launch-desktop');
	await gotoView(page, 'synth');

	// AIR CAM (theremin hand tracking) on Chromium's fake camera. Button positions
	// are for the 1280x720 desktop layout (1.2.0 top bar: … HARP THEREMIN [AIR CAM]
	// XY PAD … MIC MIDI IN UI). AIR CAM only shows while THEREMIN is on, and the
	// right-anchored bar then pushes THEREMIN left. If the bar changes, this check
	// fails on the telemetry assertion; re-measure from a 1x screenshot.
	await page.mouse.click(815, 31);
	await page.waitForTimeout(700);
	const airPeak = await peakOver(page, 3600, async () => {
		await page.mouse.click(853, 31);
	});
	const airEv = await page.evaluate(() => window.syntholiloquy.diagnostics().events.filter((e) => e.name === 'air_cam').map((e) => `${e.props.state}/${e.props.source}`));
	check(airEv.includes('live/web'), 'AIR CAM goes live on a camera (telemetry)', airEv.join(','));
	audioCheck(airPeak > 0.01, 'AIR CAM hand tracking plays the theremin', `peak ${airPeak.toFixed(3)}`);
	await shot(page, '07-aircam-desktop');
	await page.mouse.click(853, 31); // AIR CAM off
	await page.waitForTimeout(300);
	await page.mouse.click(782, 31); // THEREMIN off (it shifts left once AIR CAM shows)
	await page.waitForTimeout(300);

	// MIC SYNC on Chromium's fake microphone (a periodic beep): the browser path
	// opens getUserMedia + an AnalyserNode and reports through telemetry.
	await page.mouse.click(1159, 31); // MIC (1.2.0 bar, THEREMIN off)
	let micEv = [];
	for (let waited = 0; waited < 10000 && !micEv.includes('listening/web'); waited += 500) {
		await page.waitForTimeout(500);
		micEv = await page.evaluate(() => window.syntholiloquy.diagnostics().events.filter((e) => e.name === 'mic_sync').map((e) => `${e.props.state}/${e.props.source}`));
	}
	check(micEv.includes('listening/web'), 'MIC SYNC opens the microphone (telemetry)', micEv.join(',') || 'no mic_sync events');
	await shot(page, '08-mic-sync-desktop');
	await page.mouse.click(1159, 31); // MIC off
	await page.waitForTimeout(400);
	const micOff = await page.evaluate(() => window.syntholiloquy.diagnostics().events.filter((e) => e.name === 'mic_sync').map((e) => e.props.state));
	check(micOff[micOff.length - 1] === 'off', 'MIC SYNC turns off and releases the microphone', micOff.join(','));

	// AI bridge: the JS API (and its upstream alias), a postMessage round trip
	// answered to this origin, and a note triggered through it reaching audio.
	// Godot 4.5 drops JavaScriptBridge callback return values, so each call
	// leaves its result in .lastResult, which is what external scripts read.
	const api = await page.evaluate(() => {
		const a = window.SyntholiloquyLLM;
		if (!a) return { ok: false };
		const call = (m, ...args) => { a[m](...args); return a.lastResult; };
		const ready = a.ready === true;
		const schema = call('getSchema');
		const state = call('getState');
		return { ok: true, ready, name: schema && schema.name, alias: window.NeonWaveLLM === a, cmds: (schema && schema.commands || []).length, stateKeys: state ? Object.keys(state).length : 0 };
	});
	check(api.ok && api.ready && api.name === 'SyntholiloquyLLM' && api.alias && api.cmds > 5, 'AI bridge: window.SyntholiloquyLLM returns results (+ NeonWaveLLM alias)', JSON.stringify(api));
	check(api.stateKeys > 3, 'AI bridge: getState() returns the live state', `${api.stateKeys} keys`);
	const rt = await page.evaluate(() => new Promise((res) => {
		const t = setTimeout(() => res({ timeout: true }), 4000);
		window.addEventListener('message', function onMsg(ev) {
			if (!ev.data || ev.data.source !== 'SyntholiloquyLLM_Response' || ev.data.id !== 'verify-1') return;
			window.removeEventListener('message', onMsg); clearTimeout(t);
			res({ ok: ev.data.ok, origin: ev.origin, hasState: !!(ev.data.result && typeof ev.data.result === 'object') });
		});
		window.postMessage({ source: 'SyntholiloquyLLM', id: 'verify-1', command: { action: 'getState' } }, location.origin);
	}));
	check(rt.ok && rt.hasState && rt.origin === new URL(page.url()).origin, 'AI bridge: postMessage getState round trip', JSON.stringify(rt));
	const bridgePeak = await peakOver(page, 1800, async () => {
		await page.evaluate(() => window.SyntholiloquyLLM.executeCommand({ action: 'triggerChord', notes: ['A3', 'C4', 'E4'], duration_ms: 900, velocity: 0.9 }));
	});
	audioCheck(bridgePeak > 0.01, 'AI bridge: triggerChord reaches audio', `peak ${bridgePeak.toFixed(3)}`);

	// ASK AI end to end: the real UI (AI BRIDGE → idea chip) → Godot HTTPRequest
	// (fetch) → the live Syntholiloquy AI Space → model → validated commands
	// applied to the synth. Skip with --no-ai (offline runs).
	if (!args.includes('--no-ai')) {
		const stateNow = () => page.evaluate(() => { const a = window.SyntholiloquyLLM; a.getState(); return JSON.stringify(a.lastResult); });
		const before = await stateNow();
		await page.mouse.click(433, 609); // AI BRIDGE (bank row; re-measure if the layout changes)
		await page.waitForTimeout(900);
		await page.mouse.click(128, 130); // TRY: DARK TECHNO BASS
		let aiEv = null;
		for (let i = 0; i < 120 && !aiEv; i++) {
			await page.waitForTimeout(500);
			aiEv = await page.evaluate(() => window.syntholiloquy.diagnostics().events.filter((e) => e.name === 'ai_request').pop() || null);
		}
		await shot(page, '09-ask-ai');
		check(aiEv && aiEv.props.ok && aiEv.props.n_commands > 0, 'ASK AI: live service returns a patch', aiEv ? JSON.stringify(aiEv.props) : 'no ai_request event in 60 s');
		const after = await stateNow();
		check(after !== before, 'ASK AI: the patch changes the synth state', after !== before ? 'state changed' : 'state unchanged');
		await page.mouse.click(1210, 47); // CLOSE
		await page.waitForTimeout(400);
	}

	// MOOD with a mouse and a hardware keyboard: the field takes the keys
	// directly (no text sheet) and Enter morphs the patch.
	{
		const state = () => page.evaluate(() => { const a = window.SyntholiloquyLLM; a.getState(); return JSON.stringify(a.lastResult); });
		const before = await state();
		await page.mouse.click(500, 691); // MOOD field (bottom row, 1280x720)
		await page.waitForTimeout(400);
		const sheetOpen = await page.evaluate(() => !document.getElementById('text-entry').hidden);
		await page.keyboard.type('dark noir', { delay: 30 });
		await page.keyboard.press('Enter');
		await page.waitForTimeout(1800);
		check(!sheetOpen && (await state()) !== before, 'MOOD: mouse + keyboard typing morphs (no text sheet)', sheetOpen ? 'sheet opened' : 'ok');
	}

	// Telemetry: Godot's AppTelemetry should have reported through the host.
	const ev = await page.evaluate(() => window.syntholiloquy.diagnostics().events);
	const names = new Set(ev.map((e) => e.name));
	check(names.has('session_start') && names.has('engine_started') && names.has('start_tap'), 'telemetry reaches page host', [...names].join(','));
	const ss = ev.find((e) => e.name === 'session_start');
	check(ss && ss.props.platform === 'Web' && ss.props.renderer === 'gl_compatibility', 'session_start describes web/gl_compatibility', ss ? `${ss.props.platform}/${ss.props.renderer}/${ss.props.engine}` : 'missing');

	// Persistence: reload fires pagehide → auto-save → localStorage.
	await page.reload({ waitUntil: 'domcontentloaded' });
	const keys = await page.evaluate(() => window.syntholiloquy.storageKeys());
	check(keys.includes('neon_wave_synth_patch_v1'), 'patch auto-saved to host storage on pagehide', keys.join(','));
	const savedBytes = await page.evaluate(() => (localStorage.getItem('syntholiloquy:v1:neon_wave_synth_patch_v1') || '').length);
	check(savedBytes > 1000, 'saved patch has content', `${savedBytes} bytes`);
	await page.waitForSelector('#start:not([hidden])', { timeout: 180000 });
	await page.click('#start');
	await page.waitForTimeout(2000);

	const csp = await page.evaluate(() => window.__cspViolations);
	check(csp.length === 0, 'no CSP violations', csp.join(' | '));
	const realErrors = consoleErrors.filter((t) => !/favicon|Failed to load resource.*404/.test(t));
	check(realErrors.length === 0, 'no console errors', realErrors.slice(0, 5).join(' | '));
	const sw = await page.evaluate(async () => !!(navigator.serviceWorker && await navigator.serviceWorker.getRegistration()));
	check(sw, 'PWA service worker registered');
	await ctx.close();
}

// ---------------- Phone (landscape + portrait) ----------------
for (const [label, landscape] of [['phone-landscape', true], ['phone-portrait', false]]) {
	const dev = devices['Pixel 7'];
	const vp = landscape ? { width: dev.viewport.height, height: dev.viewport.width } : dev.viewport;
	const ctx = await browser.newContext({ ...dev, viewport: vp, screen: vp });
	await ctx.addInitScript(AUDIO_TAP);
	const page = await ctx.newPage();
	console.log(label, `${vp.width}x${vp.height}`);
	await bootToGate(page, label);
	await shot(page, `07-start-gate-${label}`);
	await page.tap('#start');
	await page.waitForTimeout(2500);
	await shot(page, `08-synth-${label}`);
	if (!landscape) {
		check(await page.isVisible('#rotate-hint'), `${label}: rotate-to-landscape hint shown`);
	}
	// A real finger: press, slide, release (Playwright's tap() is zero-length,
	// which this theremin-style surface treats as a non-note).
	const cdp = await ctx.newCDPSession(page);
	const x = Math.round(vp.width * 0.40), y = Math.round(vp.height * 0.45);
	const press = async (screenshotName) => {
		await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y, id: 1 }] });
		for (let i = 0; i < 24; i++) {
			await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: x + i * 5, y: y - i * 2, id: 1 }] });
			await page.waitForTimeout(45);
		}
		if (screenshotName) await shot(page, screenshotName);
		await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
	};
	const p = await peakOver(page, 1600, () => press(null));
	audioCheck(p > 0.01, `${label}: held touch produces audio`, `peak ${p.toFixed(3)}`);
	await page.waitForTimeout(600);
	await press(`09-touch-playing-${label}`);
	if (landscape) {
		// Typing on a phone: a touch on MOOD opens the page's text sheet, a real
		// input above the on-screen keyboard. Plain and composed (Gboard-style)
		// text reach the engine; Enter is MORPH.
		const state = () => page.evaluate(() => { const a = window.SyntholiloquyLLM; a.getState(); return JSON.stringify(a.lastResult); });
		const before = await state();
		await page.touchscreen.tap(Math.round(vp.width * 0.35), vp.height - 16); // MOOD field, bottom row
		await page.waitForTimeout(800);
		const sheet = await page.evaluate(() => ({
			open: !document.getElementById('text-entry').hidden,
			focused: document.activeElement && document.activeElement.id === 'te-input',
			title: document.getElementById('te-title').textContent,
		}));
		check(sheet.open && sheet.focused && sheet.title === 'MOOD', `${label}: touch on MOOD opens the text sheet with the keyboard on its input`, JSON.stringify(sheet));
		await page.keyboard.type('dreamy ', { delay: 30 });
		await cdp.send('Input.imeSetComposition', { text: 'ra', selectionStart: 2, selectionEnd: 2 });
		await cdp.send('Input.imeSetComposition', { text: 'rai', selectionStart: 3, selectionEnd: 3 });
		await cdp.send('Input.insertText', { text: 'rain' });
		await page.waitForTimeout(300);
		await shot(page, `10-text-entry-${label}`);
		await page.keyboard.press('Enter');
		await page.waitForTimeout(1800);
		const commit = await page.evaluate(() => window.syntholiloquy.diagnostics().events
			.filter((e) => e.name === 'text_entry' && e.props.action === 'commit').pop());
		const closed = await page.evaluate(() => document.getElementById('text-entry').hidden);
		check(closed && commit && commit.props.backend === 'web' && commit.props.field === 'mood' && commit.props.chars === 11,
			`${label}: typed and composed text reaches MOOD`, commit ? JSON.stringify(commit.props) : 'no commit event');
		check((await state()) !== before, `${label}: Enter on the sheet morphs the patch`);
	}
	await ctx.close();
}

await browser.close();
if (server) server.close();
const failed = results.filter((r) => !r.ok);
await writeFile(join(artifacts, 'report.json'), JSON.stringify({ url: baseUrl, at: new Date().toISOString(), results }, null, 2));
console.log(`\n${results.length - failed.length} passed, ${failed.length} failed`);
process.exit(failed.length ? 1 : 0);
