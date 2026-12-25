// design:render emits tokens.js only after comparing both generated files.
'use strict';

const byId = id => document.getElementById(id);
const mode = matchMedia('(prefers-color-scheme: dark)');
const board = byId('board');
let appearance = mode.matches ? 'dark' : 'light';

function showBoard(next) {
  appearance = next;
  for (const name of ['light', 'dark']) {
    byId(name).setAttribute('aria-pressed', String(name === appearance));
  }
  const image = board.value + '-' + appearance + '.png';
  byId('original').href = image;
  byId('render').src = image;
  byId('render').alt = board.selectedOptions[0].text + ' · ' + appearance + ' · Open the full image';
}

function sample(row, label, value, color) {
  const span = document.createElement('span');
  if (color) {
    const chip = document.createElement('i');
    chip.style.backgroundColor = value;
    span.appendChild(chip);
  }
  span.append(label + ' ' + value);
  row.querySelector('.values').appendChild(span);
}

const {sizes, light, dark} = navigationTokens;
const list = byId('rows');
const rows = [];
for (const name of [...Object.keys(light), ...Object.keys(sizes)]) {
  const row = document.querySelector('template').content.firstElementChild.cloneNode(true);
  const property = name.replace(/-([a-z])/g, (_, initial) => initial.toUpperCase());
  row.dataset.token = name;
  row.querySelector('h3').textContent = 'nav.' + name;
  const [css, dart] = row.querySelectorAll('code');
  css.textContent = '--nav-' + name;
  dart.textContent = 'AtodeNavigationTokens' + (name in sizes ? '.' : '(brightness).') + property;
  if (name in sizes) {
    sample(row, 'Size', sizes[name] + 'px', false);
  } else {
    sample(row, 'Light', light[name], true);
    sample(row, 'Dark', dark[name] ?? light[name], true);
  }
  rows.push(row);
  list.appendChild(row);
}

function checkSheet() {
  const sheet = getComputedStyle(document.documentElement);
  const palette = mode.matches ? {...light, ...dark} : light;
  const missing = rows.filter(row => {
    const name = row.dataset.token;
    const expected = palette[name] ?? sizes[name] + 'px';
    const actual = sheet.getPropertyValue('--nav-' + name).trim().toLowerCase();
    row.classList.toggle('changed', actual !== expected);
    return actual !== expected;
  });
  byId('status').textContent = missing.length
    ? missing.length + ' CSS values differ from this export.'
    : rows.length + ' tokens verified at export · Elyx, CSS and Flutter';
}

byId('filter').addEventListener('input', event => {
  const term = event.target.value.trim().toLowerCase();
  for (const row of rows) row.hidden = !row.textContent.toLowerCase().includes(term);
  byId('empty').hidden = rows.some(row => !row.hidden);
});
for (const name of ['light', 'dark']) byId(name).onclick = () => showBoard(name);
board.onchange = () => showBoard(appearance);
mode.addEventListener('change', checkSheet);
showBoard(appearance);
checkSheet();
