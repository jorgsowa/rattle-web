# Rattle web

A small web framework in [Rattle](https://github.com/anthropics/rattle), a Rust-like language whose contracts are proved in AnTT. An application declares routes, middleware, guards, handlers and HTML views. The path from a request's bytes to the reply's bytes is pure code with proved contracts.

This is a research demo. Run it only behind nginx: it has no TLS, no logins and no protection from cross-site request forgery.

| Crate | What it does |
| --- | --- |
| `http` | Parses HTTP/1.1 requests and serializes responses |
| `router` | Route table, path parameters and dispatch |
| `html` | Escaping and a small view builder |
| `kernel` | Runs middleware, the router, a guard and a handler for each request |
| `server` | Accepts TCP connections with a fixed number of worker threads |
| `demo` | A home page, `/posts/{id}`, a form and a guarded `/admin` |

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
curl -i --data-urlencode 'message=<script>' http://127.0.0.1:8089/contact
curl -i http://127.0.0.1:8089/admin
curl -i -H 'Authorization: Bearer a-long-demo-token-1' http://127.0.0.1:8089/admin
```

To put nginx in front of it, on port 8081 of the same container:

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

Implement `kernel::App`, as `demo/src/site.rt` does. Every route has to say who may use it:

```rust
Route::new(b"GET", vec![word(b"posts"), Segment::Param(b"id".to_vec())], Access::Public)
Route::new(b"GET", vec![word(b"admin")], Access::Guarded(0))
```

A handler can ask for proof that its guard ran. `pages::admin` does so with a `requires`, so calling it from a public route doesn't build.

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
| An application can't set `Content-Length`, `Transfer-Encoding`, `Connection`, `Content-Type` or `X-Content-Type-Options` itself | `http` | `http/specs/Serialize.antt` | yes |
| `dispatch` finds a route, says 404 or says 405 exactly when the spec does | `router` | `router/specs/Table.antt` | yes |
| Putting the extracted parameters back into the pattern gives the original path | `router` | `router/specs/Match.antt` | yes |
| `Table::new` returns an error exactly when some request matches two routes | `router` | `router/specs/Table.antt` | yes |
| Escaped text has no `<`, `>`, `"` or `'`, and each `&` starts one of five entities | `html` | `html/specs/Escape.antt` | yes |
| Unescaping escaped text gives the original | `html` | `html/specs/Escape.antt` | yes |
| A view has only tags and attribute names from a fixed list, and other bytes enter it only through escaping | `html` | `html/specs/View.antt` | yes |
| A guarded route's handler runs only if its guard accepted that request, and an unknown route is closed | `kernel` | `kernel/specs/Handling.antt` | yes |
| Middleware runs in the declared order, and none runs after one that stops | `kernel` | `kernel/specs/Chain.antt` | yes |
| A refused request never reaches the application, and a whole one always gets a reply | `kernel` | `kernel/specs/Serving.antt` | yes |
| `html`, `router`, `http` and `kernel` always return and never panic | all four | `#![total]` in each `src/lib.rt` | yes |
| The demo has exactly the declared routes, `/admin` needs the one right credential, and each handler sends a page from the view builder | `demo` | `demo/specs/Site.antt` | yes |
| The bytes on the wire are the kernel's reply | `server` | none | no |
| The credential is compared in constant time | `http` | none | no |

The view builder has no URL attributes, event handlers, scripts or CSS, so it makes no claim about them.

`breakages/` holds bugs to plant on purpose, such as a skipped guard, a missed quote or an accepted second `Content-Length`. `toolchain/breakages.sh CRATE` builds each in a copy of the project and expects it to be refused at the goal that its patch names.

## What is not proved

- **The server loop and sockets.** `server` uses std's sockets, so nothing is claimed about the wire. A client that is still sending when it is refused may see a reset connection instead of the reply.
- **Timing.** This covers deadlines, fairness and side channels. `same_secret` looks at every byte, but nothing proves that it takes constant time.
- **Load.** Each worker serves one connection at a time, for at most 10 seconds, so four slow clients can hold the demo's four workers. The request is parsed again after each read. nginx has to absorb both.
- **Stack and heap.** A program that runs out of either aborts, and Rattle's theorem allows that at any call.
- **Rattle's trusted base.** This is AnTT's kernel and elaborator, Rattle's front end, its models of x86 and Linux, the std contracts, the driver, the bootstrap and Bazel. See its [threat model](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/docs/THREAT_MODEL.md). Rattle's authors say that no person has read AnTT's kernel line by line.
- **The machine it ran on.** The theorem is about x86-64-v3 processors, and the runs here were emulated by Rosetta.
- **The specifications.** A proof shows that the code meets them, not that they say what you want.
- **The page in `web/`.** `web/strip.py` and rustc build it, and neither is proved. The contracts hold for a 64-bit `usize`, while WebAssembly's has 32 bits. There `http` can overflow if `max_body` is over 429,496,728, so the page keeps to the demo's 65,536.
- **nginx.** `deploy/nginx.conf` is only tested. `toolchain/compare.sh` sends the same odd requests to the demo directly and through nginx.

Also missing on purpose: HTTP/1.0, `Transfer-Encoding`, kept-alive connections, `HEAD`, `Allow` on a 405, percent-decoding of paths, sessions, TLS, file uploads and databases.
