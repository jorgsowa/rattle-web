// Sends the page's examples and a few other requests to the built demo.wasm.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { load } from './page/demo.js';
import { examples, post, toWire } from './page/examples.js';

const expected = {
  'Home page': ['handler', '200', '<h1>Rattle web</h1>'],
  'A post': ['handler', '200', '<p>7</p>'],
  'Script in a form': ['handler', '200', '<p>&lt;script&gt;alert(1)&lt;/script&gt;</p>'],
  'Admin without a token': ['guard', '403', 'Forbidden'],
  'Admin with the token': ['handler', '200', 'The guard accepted this request.'],
  'Unknown path': ['router', '404', 'Not found'],
  DELETE: ['middleware', '501', 'Not implemented'],
  'Two lengths': ['parser', '400', 'Refused'],
  'Bare line feeds': ['parser', '400', 'Refused'],
  'Cut short': ['parser', undefined, ''],
};
const others = [
  ['Wrong method', post('/', ''), ['router', '405', 'Method not allowed']],
  ['Wrong token', 'GET /admin HTTP/1.1\nHost: x\nAuthorization: Bearer a-long-demo-token-2\n\n', ['guard', '403', '']],
  ['Largest body', post('/contact', `message=${'a'.repeat(65528)}`), ['handler', '200', 'aaaa']],
  ['Larger body', post('/contact', `message=${'a'.repeat(65529)}`), ['parser', '413', 'Refused']],
  ['Huge length', 'POST / HTTP/1.1\nHost: x\nContent-Length: 99999999999999999999\n\n', ['parser', '413', 'Refused']],
  ['Nothing', '', ['parser', undefined, '']],
];

const wasm = await readFile(new URL('build/site/demo.wasm', import.meta.url));
assert.deepEqual(WebAssembly.Module.imports(new WebAssembly.Module(wasm)), []);
assert.deepEqual(examples.map(example => example.name), Object.keys(expected));

const ask = await load(wasm);
const cases = [...examples.map(({ name, text, bare }) => [name, text, expected[name], bare]), ...others];
for (const [name, text, [stage, status, part], bare] of cases) {
  const answer = ask(toWire(text, bare));
  assert.equal(answer.stage, stage, name);
  assert.equal(answer.reply.split(' ')[1], status, name);
  assert.ok(answer.reply.includes(part), name);
  assert.ok(answer.why, name);
}
console.log(`${cases.length} requests got the right answers from demo.wasm (${wasm.length} bytes)`);
