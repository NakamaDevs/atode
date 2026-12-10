// Pin every Celesketch component label on screen, for a labeled capture.
// Run in the browser console of a Celesketch viewer page, inside a level.
// Celesketch shows a label (.clabel) only for the hovered component. This
// sweeps synthetic pointer moves over the canvas, records each component's
// label, and clones the labels into a fixed overlay. Exits to other levels
// ("portals") have no Celesketch label; add them with portal(name, x, y).
const frame = () => new Promise((r) => requestAnimationFrame(() => r()));
const move = (c, x, y) =>
  c.dispatchEvent(new PointerEvent('pointermove', {
    clientX: x, clientY: y, bubbles: true, pointerId: 1, pointerType: 'mouse',
  }));

async function sweep(step = 16) {
  const c = document.querySelector('canvas');
  const r = c.getBoundingClientRect();
  const found = {};
  for (let y = r.top + 60; y < r.bottom - 40; y += step) {
    for (let x = r.left + 10; x < r.right - 10; x += step) {
      move(c, x, y);
      await frame();
      const l = document.querySelector('.clabel');
      if (l) {
        const n = l.querySelector('.clabel-name').textContent;
        if (!found[n]) found[n] = { x, y };
      }
    }
  }
  return found;
}

async function pin(found) {
  const c = document.querySelector('canvas');
  document.getElementById('__pins')?.remove();
  const ov = document.createElement('div');
  ov.id = '__pins';
  ov.style.cssText = 'position:fixed;inset:0;pointer-events:none;z-index:50';
  document.body.appendChild(ov);
  for (const p of Object.values(found)) {
    move(c, p.x, p.y);
    await frame();
    await frame();
    const l = document.querySelector('.clabel:not(#__pins .clabel)');
    if (!l) continue;
    const r = l.getBoundingClientRect();
    const k = l.cloneNode(true);
    k.classList.remove('sel');
    k.style.cssText = `position:fixed;left:${r.left}px;top:${r.top}px;transform:none;margin:0;`;
    ov.appendChild(k);
  }
  move(c, 3, 3);
  const s = document.createElement('style');
  s.textContent = '#__pins .clabel *{text-shadow:0 0 4px #000,0 0 8px #000,0 0 12px #000;}';
  document.head.appendChild(s);
}

function portal(name, x, y) {
  const ov = document.getElementById('__pins');
  const k = ov.firstElementChild.cloneNode(true);
  const nameEl = k.querySelector('.clabel-name');
  nameEl.textContent = name;
  const sub = [...k.querySelectorAll('*')].find((e) => e !== nameEl && e.children.length === 0);
  if (sub) sub.textContent = 'Link to the top level';
  ov.appendChild(k);
  const r = k.getBoundingClientRect();
  k.style.left = `${x - r.width / 2}px`;
  k.style.top = `${y}px`;
}

// Usage: await pin(await sweep()); then portal('exe.dev proxy', x, y) as needed.
// A full sweep takes about 45 s; start it without await if the console times out.
