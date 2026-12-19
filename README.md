# Rattle web

A small web framework in [Rattle](https://github.com/anthropics/rattle), a Rust-like language whose contracts are proved in AnTT. An application declares routes, roles, handlers and HTML views. The framework brings login, sessions, a firewall, protection from cross-site requests and security headers, and an application can't turn them off by mistake. The path from a request's bytes to the reply's bytes is pure code with proved contracts.

This is a research demo. Run it only behind nginx with TLS: it has none itself and doesn't limit login attempts.

| Crate | What it does |
| --- | --- |
| `hash` | SHA-256, and PBKDF2 for passwords |
| `http` | Parses HTTP/1.1 requests and serializes responses |
| `router` | Route table, path parameters and dispatch |
| `html` | Escaping and a small view builder |
| `kernel` | Runs middleware, the router, a guard and a handler for each request |
| `security` | Users, roles, login and sessions around any application |
| `server` | Accepts TCP connections with a fixed number of worker threads |
| `store` | An in-memory table whose rows can be read only through their owner |
| `demo` | A home page, `/posts/{id}`, a form and a guarded `/admin` |
| `notes` | Notes of several users, where each sees only their own |

## Quick start

You need Docker with `linux/amd64` containers, because Rattle supports only x86-64-v3 Linux. On Apple silicon everything below ran under Rosetta.

```sh
git clone https://github.com/anthropics/rattle ../rattle
git -C ../rattle checkout 3237c1496bb7566637d2bacf51c67d8c984d4e56

RATTLE_MEMORY=32g toolchain/start.sh
docker exec -w /work/rattle/rattle rattle-build timeout 50400 ./bootstrap.sh
docker exec rattle-build timeout 14400 bazel build //demo
```

The bootstrap builds Rattle itself and took three hours here. The last command is the verdict: it exits with 0 only if every contract in the linked program is proved. To run the demo:

```sh
docker exec -e DEMO_ADDRESS=0.0.0.0:8080 -e DEMO_TOKEN=a-long-demo-token-1 rattle-build bazel-bin/demo/demo
```

Then, in another terminal:

```sh
curl -i http://127.0.0.1:8089/posts/7
curl -i -H 'Sec-Fetch-Site: same-origin' --data-urlencode 'message=<script>' http://127.0.0.1:8089/contact
curl -i http://127.0.0.1:8089/admin
curl -i -H 'Authorization: Bearer a-long-demo-token-1' http://127.0.0.1:8089/admin
```

Browsers send `Sec-Fetch-Site` themselves. Any other client has to add it to whatever isn't a GET.

The notes app has users, who log in with a password. It is started with their names and hashes, and `notes hash` makes a hash from the password on its input:

```sh
docker exec rattle-build timeout 14400 bazel build //notes
make_hash() { docker exec -i rattle-build bazel-bin/notes/notes hash; }
ANN=$(echo password-of-ann | make_hash)
BOB=$(echo password-of-bob | make_hash)
ROOT=$(echo password-of-root | make_hash)
docker exec -e NOTES_ADDRESS=0.0.0.0:8080 -e NOTES_USERS="ann:${ANN},bob:${BOB},root:${ROOT}:admin" rattle-build bazel-bin/notes/notes
```

These passwords are examples, and typed like this they stay in the shell's history. An admin can also see the users' names at `/users`.

Then open <http://localhost:8089>. The session's cookie is `Secure`, so without TLS only `localhost` works, and not in every browser.

To put nginx in front of either, on port 8081 of the same container:

```sh
docker run --rm --network container:rattle-build -v "$PWD/deploy/nginx.conf:/etc/nginx/nginx.conf:ro" nginx:stable-alpine
```

## In a browser

`web/` runs the demo in a web page, without `server`. `web/build.sh` takes the contracts out of the other crates, runs their tests as 32-bit WebAssembly and puts the page in `web/build/site`. It needs rustup, Node and Python, but neither Docker nor Rattle:

```sh
rustup target add wasm32-unknown-unknown wasm32-wasip1
web/build.sh
python3 -m http.server --directory web/build/site
```

No theorem covers [this build](#what-is-not-proved). On GitHub, `.github/workflows/pages.yml` publishes the page from `main`, once the source under Settings, Pages is GitHub Actions.

## Writing an application

Implement `security::Site`, as `notes/src/site.rt` does. Every route has to say who may use it. Guard 0 accepts every user, and any other number is a role:

```rust
Route::new(b"GET", vec![word(b"")], Access::Public)
Route::new(b"GET", vec![word(b"notes")], Access::Guarded(0))
Route::new(b"GET", vec![word(b"users")], Access::Guarded(ADMIN))
```

There are two handlers. `show` answers a GET and gets `&self`, so it can't change anything. `act` answers the rest. Both are told which user asks:

```rust
fn show(&self, route: usize, user: Option<usize>, request: &Request, values: &[Vec<u8>]) -> Response
fn act(&mut self, route: usize, user: Option<usize>, request: &Request, values: &[Vec<u8>]) -> Response
```

`Secured::new(users, routes, site)` puts the firewall around the site and adds `/login` and `/logout`. A user has a `Password`, which holds a salt and a hash, and which `Password::new` makes and `Password::read` reads. `http::form` reads a form's field, `Response::redirect` sends the browser to another page of the site, and the `Href` and `Action` attributes of a view hold links.

To get the isolation theorem for a site, prove `IsPrivate` for its handlers: what they show and change depends only on what their user may see. `notes/proofs/Private.antt` does it in under 100 lines.

A site with its own guards or middleware can implement `kernel::App` instead, as `demo/src/site.rt` does. There a handler can ask for proof that its guard ran. `pages::admin` does so with a `requires`, so calling it from a public route doesn't build.

While you work, `bazel run //CRATE:CRATE.dev` lists open goals in seconds, but it gives no verdict. Only `bazel build` does.

## What is proved

Each specification is a short definition to read on its own. "Proved" means that `bazel build` accepted the contract, which relies on [what Rattle trusts](#what-is-not-proved).

| Property | Crate | Spec file | Proved |
| --- | --- | --- | --- |
| `parse` returns exactly what the reference parser returns | `http` | `http/specs/Parse.antt` | yes |
| An accepted request is one well-formed message: one `Host`, no `Transfer-Encoding`, at most one `Content-Length` and a body of that length, no bare LF, no folded header, no blank before a colon | `http` | `http/specs/Message.antt` | yes |
| Once a request is complete or refused, more bytes change neither the result nor the number of bytes used | `http` | `http/specs/Parse.antt` | yes |
| Line length, header count and body size keep to the limits, and an incomplete request is always shorter than `input_limit` | `http` | `http/specs/Message.antt`, `Parse.antt` | yes |
| No line of a response's head has a CR or LF in it, and `Content-Length` is the body's length | `http` | `http/specs/Serialize.antt` | yes |
| Every response tells the browser to run no scripts, to show the page in no frame and to keep no copy, and an application can't set these headers itself, nor those that frame the message | `http` | `http/specs/Serialize.antt` | yes |
| A redirect leads to a path of this site. The only cookie is the session's, and it is `Secure`, `HttpOnly` and `SameSite=Lax` | `http` | `http/specs/Serialize.antt`, `Values.antt` | yes |
| `sha256` and `pbkdf2` return exactly what FIPS 180-4, RFC 2104 and RFC 8018 define, for every password, salt and number of rounds, with keys of 32 bytes | `hash` | `hash/specs/Sha256.antt`, `Pbkdf2.antt` | yes |
| `dispatch` finds a route, says 404 or says 405 exactly when the spec does | `router` | `router/specs/Table.antt` | yes |
| Putting the extracted parameters back into the pattern gives the original path | `router` | `router/specs/Match.antt` | yes |
| `Table::new` returns an error exactly when some request matches two routes | `router` | `router/specs/Table.antt` | yes |
| Escaped text has no `<`, `>`, `"` or `'`, and each `&` starts one of five entities | `html` | `html/specs/Escape.antt` | yes |
| Unescaping escaped text gives the original | `html` | `html/specs/Escape.antt` | yes |
| A view has only tags and attribute names from a fixed list, and other bytes enter it only through escaping | `html` | `html/specs/View.antt` | yes |
| Every link and form of a view leads to this site | `html` | `html/specs/View.antt` | yes |
| A guarded route's handler runs only if its guard accepted that request, and an unknown route is closed | `kernel` | `kernel/specs/Handling.antt` | yes |
| Middleware runs in the declared order, and none runs after one that stops | `kernel` | `kernel/specs/Chain.antt` | yes |
| A refused request never reaches the application, and a whole one always gets a reply | `kernel` | `kernel/specs/Serving.antt` | yes |
| Only a handler changes the application. A refused request, a 404, a 405 and a 403 leave it as it was | `kernel` | `kernel/specs/Handling.antt`, `Serving.antt` | yes |
| A request that another site made a browser send changes nothing, whatever the application and its middleware do | `kernel` | `kernel/specs/Serving.antt` | yes |
| On any site behind the firewall, nobody is taken for a user as long as nobody has sent that user's name with a password that leads to the stored hash | `security` | `security/specs/Isolation.antt` | yes |
| On any such site with private handlers, everyone gets exactly the replies that they would get if nobody else had ever sent a request, and that covers logins, logouts and people without a session | `security` | `security/specs/Isolation.antt` | yes |
| A login ends the user's session before it and uses up the secret that it was given. A session ends after 8 hours or at the logout | `security` | `security/specs/Sessions.antt` | yes |
| A new row changes only what its owner sees | `store` | `store/specs/Table.antt` | yes |
| A hash that was computed ahead of a login changes no answer, even if it is for another password | `hash`, `security` | `hash/src/derived.rt`, `kernel/src/app.rt` | yes |
| `hash`, `html`, `router`, `http`, `kernel`, `security` and `store` always return and never panic | all seven | `#![total]` in each `src/lib.rt` | yes |
| The demo has exactly the declared routes, `/admin` needs the one right credential, and each handler sends a page from the view builder | `demo` | `demo/specs/Site.antt` | yes |
| `notes` has exactly the declared routes and pages, and both theorems of `security` hold for it | `notes` | `notes/specs/Site.antt`, `Pages.antt` | yes |
| The bytes on the wire are the kernel's reply | `server` | none | no |
| Credentials, hashes and sessions are compared in constant time | `http` | none | no |

Isolation is about the bytes of replies. It says nothing of how long they take, and all users share the app's memory and its four workers. Whoever logs in with a user's password counts as that user.

The view builder has no event handlers, scripts or CSS, so it makes no claim about them.

`breakages/` holds bugs to plant on purpose, such as a skipped guard, a missed quote or an accepted second `Content-Length`. `toolchain/breakages.sh CRATE` builds each in a copy of the project and expects it to be refused at the goal that its patch names.

## What is not proved

- **The server loop and sockets.** `server` uses std's sockets, so nothing is claimed about the wire. A client that is still sending when it is refused may see a reset connection instead of the reply.
- **Timing.** This covers deadlines, fairness and side channels. `same_secret` looks at every byte, but nothing proves that it takes constant time. A login for an unknown name does the same hashing as any other. Over 240 logins the two took equally long, give or take 6 ms, but nothing proves that they always do.
- **Guessing.** The theorems take each login's secret as given. `server` reads 32 bytes for it from `/dev/urandom`, and nothing is proved about how hard they are to guess. Only nginx limits the number of attempts at a password.
- **Hashing.** The theorems say that the code computes PBKDF2 with SHA-256, and not that it is hard to invert or that two passwords never share a hash. `notes` takes no hash with fewer than 600,000 rounds, OWASP's least, which took 0.5 to 0.8 seconds here. `server` hashes without the application's lock, so others are still answered, but each login keeps one of the four workers busy meanwhile, and four at once keep all of them busy. nginx limits that only per client.
- **Browsers.** Protection from other sites needs a browser that sends `Sec-Fetch-Site` and tells the truth there. One that doesn't send it can only read. Headless Chrome was tested.
- **Sharing.** The server keeps the application behind one `Mutex`, so it answers one request at a time. That each request gets the lock and the latest state is std's contract and the server's code, which isn't proved.
- **Memory.** `store` and the sessions are only in memory, and gone when the program ends. A user of `notes` can keep 100 notes of 4096 bytes.
- **Load.** Each worker serves one connection at a time, for at most 10 seconds, so four slow clients can hold the demo's four workers. The request is parsed again after each read. nginx has to absorb both.
- **Stack and heap.** A program that runs out of either aborts, and Rattle's theorem allows that at any call.
- **Rattle's trusted base.** This is AnTT's kernel and elaborator, Rattle's front end, its models of x86 and Linux, the std contracts, the driver, the bootstrap and Bazel. See its [threat model](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/docs/THREAT_MODEL.md). Rattle's authors say that no person has read AnTT's kernel line by line.
- **The machine it ran on.** The theorem is about x86-64-v3 processors, and the runs here were emulated by Rosetta.
- **The specifications.** A proof shows that the code meets them, not that they say what you want.
- **The page in `web/`.** `web/strip.py` and rustc build it, and neither is proved. The contracts hold for a 64-bit `usize`, while WebAssembly's has 32 bits. There `http` can overflow if `max_body` is over 429,496,728, so the page keeps to the demo's 65,536.
- **nginx.** `deploy/nginx.conf` is only tested. `toolchain/compare.sh` sends the same odd requests to the demo directly and through nginx.

Also missing on purpose: HTTP/1.0, `Transfer-Encoding`, kept-alive connections, `HEAD`, `Allow` on a 405, percent-decoding of paths, more than one session for a user, registration, changing a password, TLS, file uploads and databases on disk.
