const { test, before, after } = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

process.env.DATA_FILE = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'tracker-')), 'a.json');
const server = require('./server');
let base;
before(() => new Promise((r) => server.listen(0, () => { base = `http://127.0.0.1:${server.address().port}/api/activities`; r(); })));
after(() => server.close());

const post = (body) => fetch(base, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });

test('create, list, persist and delete an activity', async () => {
  const res = await post({ latitude: 33.6, longitude: 73, imagePath: '/tmp/p.jpg', timestamp: '2026-12-17T10:00:00Z' });
  assert.strictEqual(res.status, 201);
  const created = await res.json();
  assert.ok(created.id);

  const list = await (await fetch(base)).json();
  assert.deepStrictEqual(list.map((a) => a.id), [created.id]);
  assert.strictEqual(JSON.parse(fs.readFileSync(process.env.DATA_FILE, 'utf8')).length, 1);

  assert.strictEqual((await fetch(`${base}/${created.id}`, { method: 'DELETE' })).status, 200);
  assert.strictEqual((await fetch(`${base}/${created.id}`, { method: 'DELETE' })).status, 404);
  assert.deepStrictEqual(await (await fetch(base)).json(), []);
});

test('rejects invalid activities', async () => {
  assert.strictEqual((await post({ latitude: 'x', longitude: 1, timestamp: '2026-01-01' })).status, 400);
  assert.strictEqual((await post({ latitude: 95, longitude: 1, timestamp: '2026-01-01' })).status, 400);
  assert.strictEqual((await post({ latitude: 1, longitude: 1 })).status, 400);
  const bad = await fetch(base, { method: 'POST', body: '{not json' });
  assert.strictEqual(bad.status, 400);
});
