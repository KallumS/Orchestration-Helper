/* The Max for Live device, run in Node on a pretend Max and a pretend Live.
 *   python3 ableton/kit/build.py ableton/device.json && node --test ableton/tests/ */
'use strict';
const test = require('node:test');
const assert = require('node:assert');
const path = require('node:path');
const { load } = require('../kit/test/max.js');
require('../kit/test/palette_suite.js')();

const BUNDLE = path.join(__dirname, '..', 'OrchestrationHelper.js');
function device(opts) {
  const d = load(BUNDLE, Object.assign({ width: 760, height: 680 }, opts || {}));
  d.send('bang');
  d.run(100);
  d.show = () => { d.paint(); d.paint(); return d.texts(); };
  d.type = (s) => { for (const ch of s) d.send('key', ch.charCodeAt(0)); d.paint(); d.paint(); };
  d.clickOn = (label) => {
    const o = d.paint().find((x) => x.text === label);
    assert.ok(o, label + ' on screen');
    d.ctx.onclick(o.x + 3, o.y - 4, 1, 0, 0, 0, 0, 0); d.paint(); d.ctx.ondrag(o.x + 3, o.y - 4, 0); d.paint(); d.paint();
  };
  return d;
}

// What the script remembers, as it is saved with the Live set.
function kept(d) {
  d.ctx.save();
  const ext = JSON.parse(d.out.filter((a) => a[0] === 1 && a[1] === 'set').pop()[2]).ext;
  return Object.fromEntries(Object.entries(ext).map(([k, v]) => [k.split('\u0000')[1], v]));
}

test('the guide opens, unchanged, with its data', () => {
  const d = device();
  const t = d.show();
  assert.strictEqual(d.ctx.R.error, null, d.ctx.R.error);
  assert.ok(t.includes('ORCHESTRATION HELPER'), t.slice(0, 12).join(' | '));
});

test('typing finds instruments, and Return opens one', () => {
  const d = device();
  d.type('horn');
  let t = d.show();
  assert.ok(t.some((s) => /Horn/.test(s)), t.slice(0, 20).join(' | '));
  d.send('key', 13);
  t = d.show();
  assert.ok(t.some((s) => /PAIRINGS|Pairings|BRASS/.test(s)), 'an entry opened: ' + t.slice(0, 20).join(' | '));
});

test('a composer and a mood are found too', () => {
  for (const q of ['Herrmann', 'mysterious']) {
    const d = device();
    d.type(q);
    assert.ok(/[1-9]\d* match/.test(d.show().join(' ')), q + ': ' + d.show().slice(0, 12).join(' | '));
  }
});

test('Text Size, in the Options menu, is kept with the set; there are no themes of its own in Live', () => {
  const d = device();
  d.clickOn('Options');
  assert.ok(d.ctx.R.menu, 'the menu is open');
  const items = Array.from(d.ctx.R.menu.items, (it) => it.label);
  assert.deepStrictEqual(items, ['Text Size', '100%', '125%', '150%', '200%']);
  d.ctx.chooseMenu(items.indexOf('150%'));
  d.show();
  assert.strictEqual(d.ctx.R.menu, null);
  assert.strictEqual(kept(d).textsize, '150');
});

test('two instruments are compared', () => {
  const d = device();
  d.type('oboe vs clarinet');
  const t = d.show();
  assert.ok(t.includes('Oboe and Clarinet'), t.slice(0, 12).join(' | '));
  assert.ok(t.includes('Oboe + Clarinet'), 'what they do together');
  assert.strictEqual(d.ctx.R.error, null);
});

test('a favourite is kept with the set, and is there when the set is opened again', () => {
  const d = device();
  d.type('horn');
  d.send('key', 13);
  d.clickOn('Add to Favourites');
  assert.ok(d.show().includes('Remove from Favourites'));
  assert.strictEqual(kept(d).favourites, 'horn');
  const e = load(BUNDLE, { width: 760, height: 680 });
  e.send('restore', d.out.filter((a) => a[0] === 1 && a[1] === 'set').pop()[2]);
  e.send('bang');
  e.run(100);
  e.paint(); e.paint();
  assert.ok(e.texts().includes('FAVOURITES'), e.texts().slice(0, 14).join(' | '));
});
