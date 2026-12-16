// Films index.html to an MP4 (1920x1080, 30 fps) with Playwright and ffmpeg.
//   NODE_PATH=$(npm root -g) node record.mjs --frames=/path/to/site-frames [out.mp4] [--stills=2,9.5,...]
// The site frames come from record-site.mjs (the real DIRACO page, approved through the AUTHENTIC API).
import { createRequire } from 'node:module';
import { spawn } from 'node:child_process';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
const { chromium } = createRequire(import.meta.url)('playwright');

const args = process.argv.slice(2);
const opt = (name) => args.find((a) => a.startsWith(`--${name}=`))?.slice(name.length + 3);
const frames = opt('frames');
const stills = opt('stills');
const out = args.find((a) => !a.startsWith('--')) ?? 'dot-code-sign-in.mp4';
if (!frames) { console.error('--frames=<dir> is required'); process.exit(2); }
const FPS = 30;
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
await page.goto(`${pathToFileURL(resolve('index.html')).href}?record&frames=${encodeURIComponent(pathToFileURL(resolve(frames)).href)}`);
await page.evaluate(() => document.fonts.ready);
const canvas = page.locator('#c');
if (stills) {
  for (const t of stills.split(',').map(Number)) {
    await page.evaluate((t) => window.renderAt(t), t);
    await canvas.screenshot({ path: `still-${t}.png` });
  }
} else {
  const duration = await page.evaluate(() => window.DURATION);
  const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-i', '-',
    '-c:v', 'libx264', '-preset', 'slow', '-pix_fmt', 'yuv420p', '-crf', '17', '-movflags', '+faststart', out],
    { stdio: ['pipe', 'inherit', 'inherit'] });
  for (let i = 0; i < duration * FPS; i++) {
    await page.evaluate((t) => window.renderAt(t), i / FPS);
    const png = await canvas.screenshot({ type: 'png' });
    if (!ff.stdin.write(png)) await new Promise((r) => ff.stdin.once('drain', r));
  }
  ff.stdin.end();
  await new Promise((r) => ff.on('close', r));
  console.log('wrote', out);
}
await browser.close();
