// Draws the HUD from build/snapshots/*.json over the matching 3D picture, using the exact boxes the
// game worked out, then checks that no text is wider than its box. Needs Playwright.
// Usage: node tools/draw-hud.cjs [output folder] [name filter]
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const root = path.join(__dirname, '..');
const shots = path.join(root, 'build', 'snapshots');
const out = process.argv[2] || path.join(shots, 'hud');
const filter = process.argv[3] || '';
fs.mkdirSync(out, { recursive: true });

const rgba = (c, a = 1) => `rgba(${c.join(',')},${a})`;
const data = (file, type) => `data:${type};base64,${fs.readFileSync(file).toString('base64')}`;
const font = data(path.join(__dirname, 'fonts', 'fredoka-one.woff2'), 'font/woff2');

function icons() {
  const folder = path.join(shots, 'icons');
  const found = {};
  if (fs.existsSync(folder)) for (const f of fs.readdirSync(folder)) found[f.replace('.png', '')] = data(path.join(folder, f), 'image/png');
  return found;
}

function html(shot, pictures) {
  const { Width: W, Height: H, Top, Input } = shot.Screen;
  const scene = path.join(shots, `${shot.Name}.png`);
  const parts = shot.Hud.map((o) => {
    const border = o.Class === 'TextLabel' ? null : o.Strokes[0];
    const edge = o.Class === 'TextLabel' ? o.Strokes[0] : null;
    let style = `left:${o.X}px;top:${o.Y}px;width:${o.W}px;height:${o.H}px;border-radius:${o.Radius}px;background:${rgba(o.Background, o.BackgroundOpacity)};`;
    // A fade goes from full color to nothing, at Roblox's angle (0 is left to right).
    if (o.Fade !== undefined) style += `background:linear-gradient(${o.Fade + 90}deg,${rgba(o.Background, o.BackgroundOpacity)},${rgba(o.Background, 0)});`;
    if (border) style += `box-shadow:0 0 0 ${border.Thickness}px ${rgba(border.Color)};`;
    let inside = '';
    if (o.Text) {
      const align = { Left: 'flex-start', Center: 'center', Right: 'flex-end' }[o.Align];
      style += `justify-content:${align};`;
      const stroke = edge ? `-webkit-text-stroke:${edge.Thickness * 2}px ${rgba(edge.Color)};paint-order:stroke fill;` : '';
      inside = `<span data-name="${o.Name}" style="font-size:${o.TextSize}px;color:${rgba(o.TextColor, o.TextOpacity)};${stroke}">${o.Text.replaceAll('\uE002', '⬢')}</span>`; // Roblox's fonts draw the Robux symbol there
    }
    if (o.Picture && pictures[o.Picture]) inside = `<img src="${pictures[o.Picture]}" style="width:100%;height:100%;object-fit:contain;${o.Dark ? 'filter:brightness(0.12)' : ''}">`;
    return `<div class="o" style="${style}">${inside}</div>`;
  }).join('');
  // Roblox's own controls, drawn where its scripts put them, to judge the whole screen together.
  const small = Math.min(W, H) <= 500;
  const jump = small ? 70 : 120;
  const roblox = `<div class="core" style="left:12px;top:7px;width:44px;height:44px"></div><div class="core" style="left:64px;top:7px;width:44px;height:44px"></div>`
    + (Input === 'Touch' ? `<div class="core ring" style="left:${W * 0.4 * 0.35}px;top:${H - (small ? 125 : 210)}px;width:${jump * 1.3}px;height:${jump * 1.3}px"></div>
       <div class="core ring" style="left:${W - (jump * 1.5 - 10) - (shot.Screen.Right || 0)}px;top:${H - (small ? jump + 20 : jump * 1.75) - (shot.Screen.Bottom || 0)}px;width:${jump}px;height:${jump}px;font-size:${jump * 0.5}px">⌃</div>` : '');
  return `<style>@font-face{font-family:Fredoka;src:url(${font})}
    *{box-sizing:border-box;margin:0}body{width:${W}px;height:${H}px;overflow:hidden;position:relative;font-family:Fredoka,'Noto Color Emoji';background:#9ab}
    .scene{position:absolute;inset:0;width:100%;height:100%}.o{position:absolute;display:flex;align-items:center}
    .o span{white-space:nowrap;line-height:1}.core{position:absolute;border-radius:50%;background:rgba(18,18,21,.35);color:#fffb;display:flex;align-items:center;justify-content:center}
    .ring{background:rgba(255,255,255,.14);border:2px solid #fff8}</style>
    ${fs.existsSync(scene) ? `<img class="scene" src="${data(scene, 'image/png')}">` : ''}${roblox}${parts}`;
}

(async () => {
  const browser = await chromium.launch();
  const pictures = icons();
  let bad = 0;
  for (const file of fs.readdirSync(shots).filter((f) => f.endsWith('.json') && f.includes(filter)).sort()) {
    const shot = JSON.parse(fs.readFileSync(path.join(shots, file)));
    const { Width, Height } = shot.Screen;
    const page = await browser.newPage({ viewport: { width: Width, height: Height }, deviceScaleFactor: Width < 1000 ? 2 : 1 });
    await page.setContent(html(shot, pictures));
    await page.evaluate(() => document.fonts.ready);
    const wide = await page.evaluate(() => [...document.querySelectorAll('.o span')]
      .filter((s) => s.offsetWidth > s.parentElement.offsetWidth + 1 || parseFloat(getComputedStyle(s).fontSize) < 9.5)
      .map((s) => `${s.dataset.name} "${s.textContent}" is ${s.offsetWidth} wide in a box of ${s.parentElement.offsetWidth}, text size ${getComputedStyle(s).fontSize}`));
    bad += wide.length;
    wide.forEach((w) => console.log(`  ${shot.Name}: ${w}`));
    await page.screenshot({ path: path.join(out, `${shot.Name}.png`) });
    await page.close();
  }
  await browser.close();
  console.log(bad ? `${bad} TEXT PROBLEMS` : 'all text fits');
  process.exit(bad ? 1 : 0);
})();
