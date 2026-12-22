#!/usr/bin/env node
// Records a web page in a headless Chrome while playing a storyboard, and writes a Snapmark project folder.
// The user's mouse, keyboard and screen are not used, so they can keep working.
//
//   node web-record.mjs board.json --out <new folder>     record.  board may also be a .mjs file (export default { … })
//   node web-record.mjs board.json --shot shot.png        only open the page, run "setup" and take a screenshot
//
// Needs Google Chrome, FFmpeg, and playwright-core installed in the current folder (npm i playwright-core).
// The storyboard format is in ../reference.md, "Web pages in the background".
import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const die = (message, code = 1) => { console.error(message); process.exit(code); };
const args = process.argv.slice(2);
const option = name => { const i = args.indexOf(name); return i < 0 ? null : args.splice(i, 2)[1] ?? die(`${name} needs a value`, 2); };
const out = option('--out'), shot = option('--shot'), file = args[0];
if (!file || args.length > 1 || !out === !shot) die('usage: web-record.mjs <board.json|board.mjs> --out <new folder> | --shot <file.png>', 2);
if (out && fs.existsSync(out) && fs.readdirSync(out).length) die(`${out} is not empty; pick a new folder`, 2);

let chromium;
try { ({ chromium } = createRequire(path.join(process.cwd(), 'package.json'))('playwright-core')); }
catch { die('playwright-core is not installed here. Run: npm i playwright-core', 2); }
if (out) try { execFileSync('ffmpeg', ['-version'], { stdio: 'ignore' }); } catch { die('FFmpeg is missing (brew install ffmpeg)', 2); }

const boardPath = path.resolve(file);
const board = /\.[cm]?js$/.test(file) ? (await import(pathToFileURL(boardPath))).default : JSON.parse(fs.readFileSync(boardPath, 'utf8'));
if (!board?.url || !Array.isArray(board.steps)) die('the storyboard needs "url" and "steps"', 2);
const ACTIONS = ['wait', 'waitFor', 'goto', 'move', 'click', 'drag', 'type', 'press', 'scroll', 'highlight', 'run'];
for (const action of [...(board.setup ?? []), ...board.steps.flatMap(s => s.actions ?? die('every step needs "actions"', 2))]) {
  const kinds = Object.keys(action).filter(k => ACTIONS.includes(k));
  if (kinds.length !== 1) die(`each action needs exactly one of ${ACTIONS.join(', ')}: ${JSON.stringify(action)}`, 2);
}

// Chrome with a real 2x window: Playwright's own deviceScaleFactor is ignored by the screencast
const [W, H] = board.viewport ?? [1280, 720], SCALE = 2;
const browser = await chromium.launch({
  channel: 'chrome', headless: true,
  args: [`--force-device-scale-factor=${SCALE}`, `--window-size=${W},${H}`, '--hide-scrollbars'],
});
let work;
const finish = async code => { await browser.close().catch(() => {}); if (work) fs.rmSync(work, { recursive: true, force: true }); process.exit(code); };
process.on('SIGINT', () => finish(130));

const context = await browser.newContext({
  viewport: null, locale: board.locale, colorScheme: board.colorScheme,
  storageState: board.storageState ? path.resolve(path.dirname(boardPath), board.storageState) : undefined,
});
const page = await context.newPage();
page.setDefaultTimeout(15000);
const cdp = await context.newCDPSession(page);
const { windowId } = await cdp.send('Browser.getWindowForTarget');
const chromeHeight = await page.evaluate(() => outerHeight - innerHeight);
await cdp.send('Browser.setWindowBounds', { windowId, bounds: { width: W, height: H + chromeHeight } });

// MARK: input. Positions are CSS pixels from the top left of the page's viewport
const now = () => Date.now() / 1000;
const missing = target => { throw new Error(`not visible: ${target}`); };
const sleep = ms => new Promise(r => setTimeout(r, ms));
let startedAt = null, cursor = [W / 2, H / 2];
const track = { samples: [], clicks: [], scale: SCALE };
const mark = list => { if (startedAt != null) list.push({ t: now() - startedAt, x: cursor[0] / W, y: cursor[1] / H }); };
const wait = async seconds => { const end = now() + seconds; do { mark(track.samples); await sleep(16); } while (now() < end); };
const ease = x => (x < 0.5 ? 4 * x ** 3 : 1 - (-2 * x + 2) ** 3 / 2);
const at = async target => {
  if (Array.isArray(target)) return target;
  const element = page.locator(target).first();
  await element.scrollIntoViewIfNeeded();
  const b = await element.boundingBox() ?? missing(target);
  return [b.x + b.width / 2, b.y + b.height / 2];
};
const move = async (target, seconds) => {
  const to = await at(target), from = cursor, start = now();
  const length = seconds ?? Math.min(1, 0.3 + Math.hypot(to[0] - from[0], to[1] - from[1]) / 1200);
  for (let k = 0; k < 1;) {
    k = Math.min(1, (now() - start) / length);
    cursor = from.map((v, i) => v + (to[i] - v) * ease(k));
    await page.mouse.move(...cursor);
    mark(track.samples);
    await sleep(12);
  }
};
const click = async (target, { button = 'left', seconds } = {}) => {
  await move(target, seconds);
  await wait(0.1);
  mark(track.clicks);
  await page.mouse.down({ button });
  await wait(0.06);
  await page.mouse.up({ button });
  await wait(0.15);
};
const drag = async (points, seconds = 0.8) => {
  await move(points[0]);
  mark(track.clicks);
  await page.mouse.down();
  for (const p of points.slice(1)) await move(p, seconds / (points.length - 1));
  await page.mouse.up();
  await wait(0.15);
};
const type = async text => { for (const c of text) { await page.keyboard.type(c); await wait(0.06); } };
const scroll = async (points, seconds = 0.8) => {
  const start = now();
  for (let done = 0, k = 0; k < 1;) {
    k = Math.min(1, (now() - start) / seconds);
    const step = points * ease(k) - done;
    await page.mouse.wheel(0, step);
    done += step;
    mark(track.samples);
    await sleep(16);
  }
  await wait(0.2);
};
/** An orange outline over an element or [x, y, width, height]; null hides it. Drawn on the page only for the video */
const highlight = async target => {
  let box = target;
  if (typeof target === 'string') { const element = page.locator(target).first(); await element.scrollIntoViewIfNeeded(); const b = await element.boundingBox() ?? missing(target); box = [b.x - 4, b.y - 4, b.width + 8, b.height + 8]; }
  await page.evaluate(b => {
    let el = document.getElementById('__snapmark_highlight');
    if (!el) {
      el = document.createElement('div');
      el.id = '__snapmark_highlight';
      el.style.cssText = 'position:fixed;z-index:2147483647;pointer-events:none;box-sizing:border-box;border:3px solid #ff7a4d;border-radius:8px;box-shadow:0 0 14px #ff7a4d88;opacity:0;transition:opacity .25s';
      document.documentElement.append(el);
    }
    if (b) ['left', 'top', 'width', 'height'].forEach((k, i) => { el.style[k] = `${b[i]}px`; });
    el.style.opacity = b ? 1 : 0;
  }, box);
};
const goto = url => page.goto(url, { waitUntil: 'load' });
const api = { page, wait, move, click, drag, type, scroll, highlight, press: key => page.keyboard.press(key) };
const perform = async a => {
  if (a.wait != null) return wait(a.wait);
  if (a.waitFor) return page.locator(a.waitFor).first().waitFor();
  if (a.goto) return goto(a.goto);
  if (a.move) return move(a.move, a.seconds);
  if (a.click) return click(a.click, a);
  if (a.drag) return drag(a.drag, a.seconds);
  if (a.type != null) return type(a.type);
  if (a.press) { await page.keyboard.press(a.press); return wait(0.2); }
  if (a.scroll) return scroll(a.scroll, a.seconds);
  if ('highlight' in a) return highlight(a.highlight);
  if (a.run) return a.run(api);
};
const play = async (actions, where) => {
  for (const [i, action] of actions.entries()) {
    try { await perform(action); } catch (error) {
      const picture = path.join(os.tmpdir(), 'snapmark-web-record-failed.png');
      await page.screenshot({ path: picture }).catch(() => {});
      console.error(`${where}, action ${i + 1} failed: ${JSON.stringify(action)}\n${error.message}\nThe page at that moment: ${picture}`);
      await finish(1);
    }
  }
};

await goto(board.url);
if (board.css) await page.addStyleTag({ content: board.css });
await play(board.setup ?? [], 'setup');
if (shot) {
  await page.waitForTimeout(500);
  await page.screenshot({ path: shot });
  console.log(`shot ${path.resolve(shot)} (${W}x${H} points, ${SCALE}x pixels)`);
  await finish(0);
}

// MARK: record. Chrome sends a frame only when the page changes; the times fill the gaps
work = fs.mkdtempSync(path.join(os.tmpdir(), 'snapmark-web-'));
const frames = [], writes = [];
const frameFile = i => path.join(work, `${String(i).padStart(6, '0')}.jpg`);
cdp.on('Page.screencastFrame', f => {
  writes.push(fs.promises.writeFile(frameFile(frames.length), Buffer.from(f.data, 'base64')));
  frames.push(f.metadata.timestamp);
  cdp.send('Page.screencastFrameAck', { sessionId: f.sessionId }).catch(() => {});
});
await page.mouse.move(...cursor);
await cdp.send('Page.startScreencast', { format: 'jpeg', quality: 94, maxWidth: W * SCALE, maxHeight: H * SCALE });
for (let i = 0; !frames.length; i++) { if (i > 250) { console.error('Chrome sent no frames'); await finish(1); } await sleep(20); }
startedAt = frames[0];

const steps = [];
for (const [i, step] of board.steps.entries()) {
  const start = steps.at(-1)?.end ?? 0;
  await play(step.actions, `step ${i + 1}`);
  await wait(0.4);
  const center = step.zoom && step.zoomOn ? (await at(step.zoomOn)).map((v, k) => v / [W, H][k]) : null;
  steps.push({ ...step, start, end: now() - startedAt, center });
}
const end = steps.at(-1).end;
await cdp.send('Page.stopScreencast');
await Promise.all(writes);
await browser.close();

fs.mkdirSync(out, { recursive: true });
let list = 'ffconcat version 1.0\n';
frames.forEach((t, i) => { list += `file '${frameFile(i)}'\nduration ${Math.max((frames[i + 1] ?? startedAt + end) - t, 0.001).toFixed(4)}\n`; });
fs.writeFileSync(path.join(work, 'list.txt'), `${list}file '${frameFile(frames.length - 1)}'\n`);
execFileSync('ffmpeg', ['-v', 'error', '-f', 'concat', '-safe', '0', '-i', path.join(work, 'list.txt'), '-vf', 'fps=30,format=yuv420p',
  '-c:v', 'h264_videotoolbox', '-b:v', '30M', '-t', String(end), path.join(out, 'recording.mov')], { stdio: ['ignore', 'inherit', 'inherit'] });
fs.rmSync(work, { recursive: true, force: true });
fs.writeFileSync(path.join(out, 'cursor.json'), JSON.stringify(track));

// MARK: the edit. One clip, caption and zoom per step
const id = () => randomUUID().toUpperCase(), assetID = id();
const clips = [], texts = [], zooms = [];
let time = 0;
for (const s of steps) {
  const speed = s.speed ?? 1, length = (s.end - s.start) / speed;
  clips.push({ id: id(), assetID, start: s.start, end: s.end, speed, volume: 1, fadeIn: 0, fadeOut: 0 });
  if (s.caption) texts.push({ id: id(), text: s.caption, at: time + 0.1, duration: Math.max(length - 0.2, 0.8), size: 0.042, color: { r: 1, g: 1, b: 1, a: 1 }, position: [0.5, 0.91], boxed: true, boxOpacity: 0.95 });
  if (s.zoom) zooms.push({ id: id(), assetID, start: s.start, end: s.end, scale: s.zoom, followsCursor: !s.center, center: s.center ?? [0.5, 0.5], isAuto: false });
  time += length;
}
if (board.outro) texts.push({ id: id(), text: board.outro, at: Math.max(0, time - 2), duration: 2, size: 0.075, color: { r: 1, g: 1, b: 1, a: 1 }, position: [0.5, 0.5], boxed: true });
fs.writeFileSync(path.join(out, 'project.json'), JSON.stringify({
  assets: [{ id: assetID, kind: 'video', path: 'recording.mov', name: 'web', duration: 0, width: 0, height: 0, hasAudio: false, isRecording: true, cursorOverlay: true }],
  clips, audioClips: [], texts, blurs: [], zooms,
  look: board.look === 'plain' ? { background: { none: {} }, padding: 0, cornerRadius: 0, shadow: 0 } : { background: { gradient: { _0: 1 } }, padding: 0.05, cornerRadius: 0.02, shadow: 0.5 },
  aspect: board.aspect ?? 'landscape16x9', volume: 1, muted: false,
  cursor: { visible: true, size: 1.4, smoothing: 0.3 },
  clickEffect: { enabled: true, color: { r: 1, g: 0.47, b: 0.36, a: 1 }, size: 0.03 },
}, null, 1));
console.log(`project ${path.resolve(out)} (${time.toFixed(1)} s, ${steps.length} steps, ${frames.length} frames)`);
