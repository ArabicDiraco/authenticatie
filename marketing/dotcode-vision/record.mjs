// Films index.html to an MP4 (1920x1080, 30 fps): NODE_PATH=$(npm root -g) node record.mjs [out.mp4] [--stills=1,2,...]
import { createRequire } from 'node:module';
import { spawn } from 'node:child_process';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
const { chromium } = createRequire(import.meta.url)('playwright');
const args = process.argv.slice(2);
const stills = args.find((a) => a.startsWith('--stills='))?.slice(9);
const out = args.find((a) => !a.startsWith('--')) ?? 'dotcode-vision.mp4';
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
await page.goto(`${pathToFileURL(resolve('index.html')).href}?record`);
await page.evaluate(() => document.fonts.ready);
const canvas = page.locator('#c');
if (stills) {
  for (const t of stills.split(',').map(Number)) {
    await page.evaluate((t) => window.renderAt(t), t);
    await canvas.screenshot({ path: `still-${t}.png` });
  }
} else {
  const FPS = 30, duration = await page.evaluate(() => window.DURATION);
  const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-i', '-',
    '-c:v', 'libx264', '-preset', 'slow', '-pix_fmt', 'yuv420p', '-crf', '16', '-movflags', '+faststart', out], { stdio: ['pipe', 'inherit', 'inherit'] });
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
