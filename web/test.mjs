import { readFileSync, existsSync } from 'node:fs';
import assert from 'node:assert/strict';
import test from 'node:test';

test('static routes, artwork and dialog triggers resolve after build', () => {
  for (const file of ['index.html', 'secret/index.html', '404.html']) {
    const html = readFileSync(`dist/${file}`, 'utf8');
    const ids = [...html.matchAll(/\sid="([^"]+)"/g)].map(match => match[1]);
    assert.equal(ids.length, new Set(ids).size);
    for (const [,id] of html.matchAll(/(?:data-open="|href="#)([\w-]+)"/g)) {
      assert.ok(ids.includes(id), `${file}: ${id}`);
    }
    for (const [,path] of html.matchAll(/(?:src="|href="|url\(["']?)(\/[^"')\s]+)/g)) {
      assert.ok(existsSync(`dist${path}`), `${file}: ${path}`);
    }
    if (file === 'index.html') {
      assert.ok(ids.includes('entry0') && ids.includes('entry2'));
      assert.equal((html.match(/commons.wikimedia.org\/wiki\/File:/g) ?? []).length, 6);
    }
  }
});
