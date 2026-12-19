import { STAGES, load } from './demo.js';
import { examples, post, toWire } from './examples.js';

const PROVED = {
  parser: 'an accepted request is one well-formed message, and a refused one never reaches the site.',
  middleware: 'middleware runs in the declared order, and none runs after one that stops.',
  router: 'the router finds a route, says 404 or says 405 exactly when its specification does.',
  guard: 'a guarded route’s handler runs only if its guard accepted that request.',
  handler: 'a page has only tags from a fixed list, and whatever a visitor sent enters it through escaping.',
};

const at = id => document.getElementById(id);
const [request, crlf, bare, reply, view, why, proved] =
  ['request', 'crlf', 'bare', 'reply', 'view', 'why', 'proved'].map(at);
const segments = [...at('rattle').children];

const source = location.pathname.split('/')[1];
if (location.hostname.endsWith('.github.io') && source) {
  at('source').href = `https://github.com/${location.hostname.split('.')[0]}/${source}`;
  at('source').hidden = false;
}

function stateOf(number, decided, text) {
  if (number !== decided) return number < decided ? 'passed' : undefined;
  if (!text) return 'waiting';
  return STAGES[decided] === 'handler' ? 'answered' : 'refused';
}

function show({ stage, why: reason, reply: text }) {
  const decided = STAGES.indexOf(stage);
  segments.forEach((segment, number) => {
    const state = stateOf(number, decided, text);
    if (!state) delete segment.dataset.state;
    else if (segment.dataset.state !== state) segment.dataset.state = state;
    segment.ariaCurrent = number === decided ? 'step' : null;
  });
  // Setting the same text again would have it read out again.
  if (why.textContent !== reason) why.textContent = reason;
  proved.textContent = `Proved for the x86-64 build: ${PROVED[stage]}`;
  reply.textContent = text || 'Nothing is sent until the request is complete.';

  const [head, ...rest] = text.split('\r\n\r\n');
  let page = rest.join('\r\n\r\n');
  if (!head.includes('\r\nContent-Type: text/html')) {
    const plain = document.createElement('pre');
    plain.textContent = page;
    page = plain.outerHTML;
  }
  if (view.srcdoc !== page) view.srcdoc = page;
}

try {
  const response = await fetch('demo.wasm');
  if (!response.ok) throw new Error(`demo.wasm: ${response.status}`);
  const ask = await load(await response.arrayBuffer());
  const update = () => show(ask(toWire(request.value, bare.checked)));

  const buttons = examples.map(example => {
    const button = document.createElement('button');
    button.type = 'button';
    button.textContent = example.name;
    button.addEventListener('click', () => choose(example, button));
    return button;
  });

  const press = chosen => buttons.forEach(button => { button.ariaPressed = String(button === chosen); });

  function choose({ text, bare: isBare }, button) {
    request.value = text;
    (isBare ? bare : crlf).checked = true;
    press(button);
    update();
  }

  for (const input of [request, crlf, bare]) {
    input.addEventListener('input', () => {
      press();
      update();
    });
  }

  // The site's own form writes its request here, since there is no server to send it to.
  view.addEventListener('load', () => {
    const form = view.contentDocument.querySelector('form');
    form?.addEventListener('submit', event => {
      event.preventDefault();
      const path = request.value.split(' ')[1];
      choose({ text: post(path, new URLSearchParams(new FormData(form)).toString()) });
    });
  });

  at('examples').append(...buttons);
  choose(examples[0], buttons[0]);
} catch (error) {
  why.textContent = 'The demo didn’t load. Check your connection, and reload the page.';
  console.error(error);
}
