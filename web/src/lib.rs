//! The demo site for a web page, which writes a request, has it answered and reads the outcome.

use demo::site::Site;
use http::{Limits, Outcome, Reason, Request, Response, parse};
use kernel::{App, Flow, respond};
use router::Table;
use std::cell::{Cell, RefCell};

const TOKEN: &[u8] = b"a-long-demo-token-1";
/// The same as in `demo/src/main.rt`. A `usize` has 32 bits here, so a much larger `max_body` could overflow the parser.
const LIMITS: Limits = Limits { max_line: 4096, max_headers: 64, max_body: 65536 };

#[derive(Clone, Copy)]
enum Stage {
    Parser,
    Middleware,
    Router,
    Guard,
    Handler,
}

struct Answer {
    stage: Stage,
    why: &'static str,
    /// Empty while the request is incomplete.
    reply: Vec<u8>,
}

thread_local! {
    static INPUT: RefCell<Vec<u8>> = const { RefCell::new(Vec::new()) };
    static ANSWER: RefCell<Answer> =
        const { RefCell::new(Answer { stage: Stage::Parser, why: "", reply: Vec::new() }) };
}

/// The demo site, which also notes how far a request comes.
struct Watched {
    site: Site,
    reached: Cell<Stage>,
    was_guarded: Cell<bool>,
}

impl App for Watched {
    fn begin(&mut self, now: u64, secret: &[u8]) {
        self.site.begin(now, secret);
    }

    fn table(&self) -> &Table {
        self.site.table()
    }

    fn middleware_count(&self) -> usize {
        self.site.middleware_count()
    }

    fn middleware(&self, number: usize, request: Request) -> Flow {
        let flow = self.site.middleware(number, request);
        self.reached.set(match flow {
            Flow::GoesOn(_) => Stage::Router,
            Flow::Stops(_) => Stage::Middleware,
        });
        flow
    }

    fn accepts(&self, guard: usize, request: &Request) -> bool {
        self.reached.set(Stage::Guard);
        self.was_guarded.set(true);
        self.site.accepts(guard, request)
    }

    fn answer(&mut self, route: usize, request: &Request, values: &[Vec<u8>]) -> Response {
        self.reached.set(Stage::Handler);
        self.site.answer(route, request, values)
    }
}

fn refusal(reason: Reason) -> &'static str {
    match reason {
        Reason::BadLineEnd => "The parser refused a line that doesn’t end in CR LF.",
        Reason::LineTooLong => "The parser refused a line of more than 4096 bytes.",
        Reason::BadRequestLine => "The parser refused the first line. It has to be a method, a path and a version.",
        Reason::BadVersion => "The parser refused the version. It takes only HTTP/1.1.",
        Reason::BadHeader => "The parser refused a malformed header.",
        Reason::TooManyHeaders => "The parser refused more than 64 headers.",
        Reason::TransferEncoding => "The parser refused Transfer-Encoding, which it doesn’t support.",
        Reason::BadHost => "The parser refused the request. It needs exactly one Host header.",
        Reason::BadLength => "The parser refused a Content-Length that isn’t a plain number.",
        Reason::RepeatedLength => "The parser refused a second Content-Length.",
        Reason::BodyTooLong => "The parser refused a body of more than 65536 bytes.",
    }
}

fn answer_to(input: &[u8]) -> Answer {
    let site = Site::new(TOKEN).expect("the demo's routes are unambiguous");
    let mut app = Watched { site, reached: Cell::new(Stage::Parser), was_guarded: Cell::new(false) };
    let reply = respond(&mut app, &LIMITS, input).unwrap_or_default();
    let stage = app.reached.get();
    let why = match (stage, parse(input, &LIMITS)) {
        (_, Outcome::Incomplete) => "The parser is waiting for the rest of the request.",
        (_, Outcome::Rejected(reason)) => refusal(reason),
        (Stage::Parser | Stage::Middleware, _) => "Middleware stopped the request. This site takes only GET and POST.",
        (Stage::Router, _) if reply.starts_with(b"HTTP/1.1 405 ") => "The router has this path, but not for this method.",
        (Stage::Router, _) => "The router has no route for this path.",
        (Stage::Guard, _) => "The guard refused the request, so the handler never ran.",
        (Stage::Handler, _) if app.was_guarded.get() => "The guard accepted the token, and the handler answered.",
        (Stage::Handler, _) => "The handler answered.",
    };
    Answer { stage, why, reply }
}

/// Makes room for a request of this length, and says where to write it.
#[unsafe(no_mangle)]
pub extern "C" fn input(length: usize) -> *mut u8 {
    INPUT.with_borrow_mut(|input| {
        input.clear();
        input.resize(length, 0);
        input.as_mut_ptr()
    })
}

#[unsafe(no_mangle)]
pub extern "C" fn answer() {
    ANSWER.set(INPUT.with_borrow(|input| answer_to(input)));
}

/// The stage that decided the answer, counted from 0.
#[unsafe(no_mangle)]
pub extern "C" fn stage() -> u32 {
    ANSWER.with_borrow(|answer| answer.stage as u32)
}

#[unsafe(no_mangle)]
pub extern "C" fn why() -> *const u8 {
    ANSWER.with_borrow(|answer| answer.why.as_ptr())
}

#[unsafe(no_mangle)]
pub extern "C" fn why_length() -> usize {
    ANSWER.with_borrow(|answer| answer.why.len())
}

#[unsafe(no_mangle)]
pub extern "C" fn reply() -> *const u8 {
    ANSWER.with_borrow(|answer| answer.reply.as_ptr())
}

#[unsafe(no_mangle)]
pub extern "C" fn reply_length() -> usize {
    ANSWER.with_borrow(|answer| answer.reply.len())
}
