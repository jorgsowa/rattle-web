const HOST = 'Host: example.test';

const get = (path, ...headers) => [`GET ${path} HTTP/1.1`, HOST, ...headers, '', ''].join('\n');

export function post(path, body) {
  const length = new TextEncoder().encode(body).length;
  return [`POST ${path} HTTP/1.1`, HOST, 'Sec-Fetch-Site: same-origin', `Content-Length: ${length}`, '', body].join('\n');
}

export const examples = [
  { name: 'Home page', text: get('/') },
  { name: 'A post', text: get('/posts/7') },
  { name: 'Script in a form', text: post('/contact', 'message=<script>alert(1)</script>') },
  { name: 'Admin without a token', text: get('/admin') },
  { name: 'Admin with the token', text: get('/admin', 'Authorization: Bearer a-long-demo-token-1') },
  { name: 'Unknown path', text: get('/nowhere') },
  { name: 'DELETE', text: get('/').replace('GET', 'DELETE') },
  { name: 'Two lengths', text: post('/contact', 'message=hi').replace('\n\n', '\nContent-Length: 4\n\n') },
  { name: 'Bare line feeds', text: get('/'), bare: true },
  { name: 'Cut short', text: get('/').trimEnd() },
];

/** The text as it is sent. A text field keeps only LF, so the CR comes back here. */
export const toWire = (text, bare) => (bare ? text : text.replaceAll('\n', '\r\n'));
