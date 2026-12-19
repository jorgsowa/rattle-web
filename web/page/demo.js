export const STAGES = ['parser', 'middleware', 'router', 'guard', 'handler'];

/** Takes the bytes of demo.wasm, and returns a function from a request's text to its answer. */
export async function load(wasm) {
  const { instance } = await WebAssembly.instantiate(wasm);
  const demo = instance.exports;
  const read = (at, length) => new TextDecoder().decode(new Uint8Array(demo.memory.buffer, at, length));

  return request => {
    const bytes = new TextEncoder().encode(request);
    // Making room can replace memory.buffer, so it has to come first.
    const at = demo.input(bytes.length);
    new Uint8Array(demo.memory.buffer, at, bytes.length).set(bytes);
    demo.answer();
    return {
      stage: STAGES[demo.stage()],
      why: read(demo.why(), demo.why_length()),
      reply: read(demo.reply(), demo.reply_length()),
    };
  };
}
