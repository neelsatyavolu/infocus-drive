const { test } = require('node:test');
const assert = require('node:assert/strict');

const load = () => import('../app/static/api.js');

test('a part zip URL carries its archive range and number', async () => {
  const { downloadZipUrl } = await load();
  const url = new URL(downloadZipUrl(['Shoot', 'notes.txt'], { after: 'Shoot/a b.mov', through: null, number: 2, count: 3 }), 'https://drive.example.com');
  assert.deepEqual(url.searchParams.getAll('path'), ['Shoot', 'notes.txt']);
  assert.equal(url.searchParams.get('after'), 'Shoot/a b.mov');
  assert.equal(url.searchParams.has('through'), false);
  assert.equal(url.searchParams.get('part'), '2');
  assert.equal(url.searchParams.get('parts'), '3');
});

test('a whole zip URL has no part params', async () => {
  const { downloadZipUrl } = await load();
  const url = new URL(downloadZipUrl(['Shoot']), 'https://drive.example.com');
  assert.equal(url.searchParams.has('part'), false);
});
