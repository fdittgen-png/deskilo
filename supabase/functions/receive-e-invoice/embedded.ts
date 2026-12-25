// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoice's data in a received file: the XML a PDF carries as an attachment
// (Factur-X, ZUGFeRD), or a file that is that XML itself.
//
// An attachment is a stream object of the PDF, and a stream object always
// stands in the open, never inside a compressed object stream. So the file is
// read once from its start to its end, object by object; its table of contents
// is not needed, and a file whose table is damaged is read all the same. Each
// character is looked at a fixed number of times, and what is unpacked is
// counted while it unpacks. Whatever is not understood (a filter other than
// FlateDecode, a predictor, an encrypted file) is "not found", never an error.

/** The longest XML taken, in characters: what einvoice_inbox takes. */
export const XML_CHARS = 5_000_000;
/** What the attachments that begin like an invoice may weigh together: one that is too long can stand before the right
 * one, and a file full of such would use up the function's processor time. */
export const XML_CHARS_A_FILE = 2 * XML_CHARS;
/** The attachments looked into: an invoice carries a few files beside its data. */
export const CANDIDATES = 20;
/** The root element stands within these first characters, or the file is no invoice; the rest is then not unpacked. */
const ROOT_CHARS = 64 * 1024;
/** The bytes that say how a file is encoded: its byte order mark, or the line its XML begins with. */
const HEAD_BYTES = 200;
/** The longest object read whole: a file's own dictionary has a few hundred characters. */
const OBJECT_CHARS = 64 * 1024;
/** The deepest nesting read; an attachment's description needs three levels. */
const DEPTH = 32;
/** One part given to the unpacking: Deflate makes at most about 1000 characters of one, so that a part weighs a
 * megabyte at the most before it is counted. */
const PART_BYTES = 1024;
/** The last bytes are given one by one: the runtime drops a part's whole output when something follows the data in it. */
const TAIL_BYTES = 64;
/** The names the standards give the invoice's data (Factur-X, ZUGFeRD, XRechnung). */
const DATA_NAMES = new Set(["factur-x.xml", "zugferd-invoice.xml", "xrechnung.xml"]);
/** The roots of UBL that are an invoice, by namespace. */
const UBL_ROOTS: Record<string, string> = {
  Invoice: "urn:oasis:names:specification:ubl:schema:xsd:Invoice-2",
  CreditNote: "urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2",
};

// ── the XML ──

/** The root element of [xml] as it is written (with its prefix); false when it is known to be no invoice, null when the
 * root does not stand within the first characters, or not whole. */
function invoiceRoot(xml: string): string | false | null {
  const start = xml.slice(0, ROOT_CHARS);
  let at = 0;
  while (true) {
    while (/\s/.test(start.charAt(at))) at++;
    const end = start.startsWith("<?", at) ? "?>" : start.startsWith("<!--", at) ? "-->" : null;
    if (end === null) break;
    const past = start.indexOf(end, at + 2);
    if (past < 0) return null;
    at = past + end.length;
  }
  const tag = /<(?:([\w.-]+):)?([\w.-]+)(?=[\s/>])/y;
  tag.lastIndex = at;
  const named = tag.exec(start);
  if (named === null) return null;
  const [written, prefix, name] = named;
  if (name === "CrossIndustryInvoice") return written.slice(1);
  if (!Object.hasOwn(UBL_ROOTS, name)) return false;
  const attribute = /\s+([^\s=<>"'/]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/y;
  const wanted = prefix === undefined ? "xmlns" : "xmlns:" + prefix;
  at = tag.lastIndex;
  while (true) {
    attribute.lastIndex = at;
    const a = attribute.exec(start);
    if (a === null) return /^\s*\/?>/.test(start.slice(at)) ? false : null;
    if (a[1] === wanted) return UBL_ROOTS[name] === (a[2] ?? a[3]) ? written.slice(1) : false;
    at = attribute.lastIndex;
  }
}

/** Whether a file that begins with [head] plainly is no XML: its first character, past a byte order mark and spaces, is
 * another one than the "<" of every XML. */
function isOther(head: Uint8Array): boolean {
  const passed = [0, 9, 10, 13, 32, 0xef, 0xbb, 0xbf, 0xfe, 0xff];
  const first = head.find((byte) => !passed.includes(byte));
  return first !== undefined && first !== 0x3c;
}

/** Whether [xml] ends with the end of its [root]: a file cut short begins like a whole one. */
function isWhole(xml: string, root: string): boolean {
  const end = "</" + root;
  const at = xml.lastIndexOf(end);
  return at > 0 && /^\s*>\s*(?:<!--|<\?|$)/.test(xml.slice(at + end.length));
}

/** The decoder for a file that begins with [head]: by its byte order mark, else by the encoding its first line names,
 * else UTF-8. A byte that means nothing in it throws: an invoice is not guessed. */
function decoderFor(head: Uint8Array): TextDecoder {
  if (head[0] === 0xff && head[1] === 0xfe) return new TextDecoder("utf-16le", { fatal: true });
  if (head[0] === 0xfe && head[1] === 0xff) return new TextDecoder("utf-16be", { fatal: true });
  const line = new TextDecoder().decode(head.subarray(0, HEAD_BYTES));
  const named = /^<\?xml[^>]*?\sencoding\s*=\s*["']([\w.:-]+)["']/.exec(line)?.[1];
  return new TextDecoder(named ?? "utf-8", { fatal: true });
}

/** [parts], the first of them long enough to say how the file is encoded. */
async function* withHead(parts: AsyncIterable<Uint8Array>): AsyncGenerator<Uint8Array> {
  let head: Uint8Array | null = new Uint8Array(0);
  for await (const part of parts) {
    if (head === null) {
      yield part;
      continue;
    }
    const joined: Uint8Array = new Uint8Array(head.length + part.length);
    joined.set(head);
    joined.set(part, head.length);
    head = joined.length < HEAD_BYTES ? joined : null;
    if (head === null) yield joined;
  }
  if (head !== null) yield head;
}

/** What a file inside another one is: the invoice's XML, something that is known to be no invoice, something unclear (an
 * invoice nobody can use, being too long, cut short or no text, or a file whose root was not reached), or not known
 * because the time was over. */
type Read = { xml: string } | "other" | "unclear" | "out_of_time";

/** What [parts] make together. What begins like an invoice uses up the [room]; once [spent] says so, the parts stop
 * coming, and only what is whole by then is an answer. */
async function xmlOf(parts: AsyncIterable<Uint8Array>, room = { chars: XML_CHARS_A_FILE }, spent = () => false): Promise<Read> {
  const limit = Math.min(XML_CHARS, room.chars);
  let decoder: TextDecoder | null = null;
  let xml = "";
  let root: string | false | null = null;
  try {
    for await (const part of withHead(parts)) {
      if (decoder === null && isOther(part)) return "other";
      decoder ??= decoderFor(part);
      xml += decoder.decode(part, { stream: true });
      if (root === null && (xml.length >= ROOT_CHARS || xml.length > limit)) {
        root = invoiceRoot(xml);
        if (root === null) return "unclear";
      }
      if (root === false) return "other";
      if (xml.length > limit) return "unclear";
    }
    xml += decoder?.decode() ?? "";
  } catch (error) {
    // handled: an encoding nobody knows, or bytes that are no text in it, make no invoice anybody can use
    if (error instanceof TypeError || error instanceof RangeError) return (root ?? invoiceRoot(xml)) === false ? "other" : "unclear";
    throw error;
  } finally {
    if (typeof root === "string") room.chars -= Math.min(xml.length, limit);
  }
  root ??= invoiceRoot(xml);
  if (root === false) return "other";
  // the database takes no NUL, and XML has none
  if (root !== null && isWhole(xml, root) && !xml.includes("\0")) return { xml };
  return spent() ? "out_of_time" : "unclear";
}

/** The [bytes] of a file that is the invoice's XML itself, or null. */
export async function invoiceXml(bytes: Uint8Array): Promise<string | null> {
  const read = await xmlOf(stored(bytes));
  return typeof read === "object" ? read.xml : null;
}

/** [data] as it stands, part by part. */
async function* stored(data: Uint8Array): AsyncGenerator<Uint8Array> {
  for (let at = 0; at < data.length; at += ROOT_CHARS) yield data.subarray(at, at + ROOT_CHARS);
}

/** [data] unpacked, part by part; ends where the data ends, breaks or is followed by something else, or when the time is
 * [spent]: that is asked for every part given, as many of them can unpack to nothing. */
async function* inflated(data: Uint8Array, spent: () => boolean): AsyncGenerator<Uint8Array> {
  let at = 0;
  const packed = new ReadableStream<BufferSource>({
    pull(parts) {
      if (at >= data.length || spent()) return parts.close();
      const size = data.length - at > TAIL_BYTES ? Math.min(PART_BYTES, data.length - at - TAIL_BYTES) : 1;
      parts.enqueue(data.slice(at, at + size));
      at += size;
    },
  });
  const reader = packed.pipeThrough(new DecompressionStream("deflate")).getReader();
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) return;
      yield value;
    }
  } catch {
    // handled: what came so far is judged by itself: a whole invoice, or none
  } finally {
    void reader.cancel().catch(() => {
      // handled: the rest is not wanted
    });
  }
}

// ── the PDF ──

/** A value of a PDF: a number, a name (with its slash), a text, a reference to an object, a list or a dictionary. */
type Value = null | boolean | number | string | { text: string } | { ref: number } | Value[] | Dictionary;
type Dictionary = Map<string, Value>;

/** An attachment: where its data begins, the next end of a stream after it (-1 when there is none), the length it
 * states, and whether it is packed (null: in a way not read here). */
type Candidate = { at: number; end: number; length: Value; packed: boolean | null };

const isSpace = (code: number) => code === 32 || code === 10 || code === 13 || code === 9 || code === 12 || code === 0;
/** A character that ends a word: a space, or one of ( ) < > [ ] { } / %. */
const isEnd = (code: number) =>
  isSpace(code) || code === 40 || code === 41 || code === 60 || code === 62 || code === 91 || code === 93 || code === 123 ||
  code === 125 || code === 47 || code === 37;

/** The value that begins at [from], and where the reading stopped. The value is undefined when there is none, or it is
 * not whole; what follows is then read on from [next], so that no character is read twice. */
function readValue(pdf: string, from: number): { value: Value | undefined; next: number } {
  const limit = Math.min(pdf.length, from + OBJECT_CHARS);
  const open: Array<{ dictionary: boolean; items: Value[] }> = [];
  let at = from;
  let whole: Value | undefined;
  const put = (value: Value) => {
    if (open.length > 0) open[open.length - 1].items.push(value);
    else whole = value;
  };
  while (at < limit && whole === undefined) {
    const code = pdf.charCodeAt(at);
    const doubled = pdf.charCodeAt(at + 1) === code;
    if (isSpace(code)) {
      at++;
    } else if (code === 37) { // % a comment, to the end of its line
      while (at < limit && pdf.charCodeAt(at) !== 10 && pdf.charCodeAt(at) !== 13) at++;
    } else if (code === 91 || (code === 60 && doubled)) { // [ or <<
      if (open.length >= DEPTH) return { value: undefined, next: at + 1 };
      open.push({ dictionary: code === 60, items: [] });
      at += code === 60 ? 2 : 1;
    } else if (code === 93 || code === 62) { // ] or >>
      const closed = open.pop();
      if (closed === undefined || closed.dictionary !== (code === 62 && doubled)) return { value: undefined, next: at + 1 };
      put(closed.dictionary ? dictionaryOf(closed.items) : closed.items);
      at += code === 62 ? 2 : 1;
    } else if (code === 40) { // ( a text
      const text = readText(pdf, at, limit);
      if (text === null) return { value: undefined, next: limit };
      put({ text: text.text });
      at = text.next;
    } else if (code === 60) { // < a text in hexadecimal
      let end = at + 1;
      while (end < limit && pdf.charCodeAt(end) !== 62) end++;
      const digits = pdf.slice(at + 1, end).replace(/[^0-9A-Fa-f]/g, "");
      put({ text: digits.replace(/../g, (two) => String.fromCharCode(parseInt(two, 16))) });
      at = end + 1;
    } else {
      const start = at++;
      while (at < limit && !isEnd(pdf.charCodeAt(at))) at++;
      const word = pdf.slice(start, at);
      const list = open.at(-1)?.items;
      if (code === 47) put(word.replace(/#([0-9A-Fa-f]{2})/g, (_, hex) => String.fromCharCode(parseInt(hex, 16))));
      else if (/^[+-]?(?:\d+(?:\.\d*)?|\.\d+)$/.test(word)) put(Number(word));
      else if (word === "R" && list !== undefined && typeof list.at(-1) === "number" && typeof list.at(-2) === "number") {
        const [ref] = list.splice(-2) as number[];
        list.push({ ref });
      } else if (word === "true" || word === "false") put(word === "true");
      else if (word === "null") put(null);
      else return { value: undefined, next: start }; // another word: the object ends without its value
    }
  }
  return { value: whole, next: at };
}

/** The text in brackets at [from], its escapes read, or null when it does not end before [limit]. */
function readText(pdf: string, from: number, limit: number): { text: string; next: number } | null {
  let depth = 0;
  let text = "";
  let kept = from + 1;
  for (let at = from; at < limit; at++) {
    const code = pdf.charCodeAt(at);
    if (code === 92) { // a backslash: the next character is meant as it stands, or a code of three digits
      const octal = /^[0-7]{1,3}/.exec(pdf.slice(at + 1, at + 4))?.[0];
      text += pdf.slice(kept, at) + (octal ? String.fromCharCode(parseInt(octal, 8) & 255) : pdf.charAt(at + 1));
      at += octal?.length ?? 1;
      kept = at + 1;
    } else if (code === 40) {
      depth++;
    } else if (code === 41 && --depth === 0) {
      return { text: text + pdf.slice(kept, at), next: at + 1 };
    }
  }
  return null;
}

/** Pairs of a name and its value; what is no pair is left out. */
function dictionaryOf(items: Value[]): Dictionary {
  const dictionary: Dictionary = new Map();
  for (let i = 0; i + 1 < items.length; i += 2) {
    const key = items[i];
    if (typeof key === "string") dictionary.set(key, items[i + 1]);
  }
  return dictionary;
}

/** The number of the object whose word "obj" stands at [at], or null: "12 0 obj". */
function objectNumber(pdf: string, at: number): number | null {
  const last = pdf.charCodeAt(at - 1);
  if (!isSpace(last) && !(last >= 48 && last <= 57)) return null;
  // a number has at most ten digits and a generation five: whatever is longer is no object
  const before = /(?:^|\D)(\d{1,10})[\s\0]{1,4}\d{1,5}[\s\0]{0,4}$/.exec(pdf.slice(Math.max(0, at - 24), at));
  return before === null ? null : Number(before[1]);
}

const isText = (v: Value | undefined): v is { text: string } => typeof v === "object" && v !== null && "text" in v;
const isReference = (v: Value | undefined): v is { ref: number } => typeof v === "object" && v !== null && "ref" in v;

/** Adds to [named] the objects that a file description in [value] calls by one of the standards' names. */
function namesIn(value: Value, named: number[] = []): number[] {
  if (Array.isArray(value)) value.forEach((v) => namesIn(v, named));
  if (!(value instanceof Map)) return named;
  const files = value.get("/EF");
  if (files instanceof Map) {
    for (const key of ["/UF", "/F"]) {
      const name = value.get(key);
      const target = files.get(key) ?? files.get("/F");
      if (!isText(name) || !isReference(target)) continue;
      // a name in UTF-16 begins with its mark; in these names every other byte is then a NUL
      const plain = name.text.startsWith("\u{fe}\u{ff}") ? name.text.slice(2).replaceAll("\0", "") : name.text;
      if (DATA_NAMES.has(plain.toLowerCase())) named.push(target.ref);
    }
  }
  for (const inner of value.values()) namesIn(inner, named);
  return named;
}

/** How the stream [dictionary] describes is packed: true with Deflate, false not at all, null in a way not read here. */
function packing(dictionary: Dictionary): boolean | null {
  // the data of an external file is not in this one
  if (dictionary.has("/F")) return null;
  const parameters = [dictionary.get("/DecodeParms") ?? []].flat().filter((p) => p !== null);
  if (parameters.some((p) => !(p instanceof Map) || (p.get("/Predictor") ?? 1) !== 1)) return null;
  const filters = [dictionary.get("/Filter") ?? []].flat();
  if (filters.length === 0) return false;
  return filters.length === 1 && filters[0] === "/FlateDecode" ? true : null;
}

/** Whether [dictionary] is that of an attachment that may be an XML: its type is optional, so an XML's subtype counts. */
function mayBeXml(dictionary: Dictionary): boolean {
  const subtype = dictionary.get("/Subtype");
  return dictionary.get("/Type") === "/EmbeddedFile" ||
    (typeof subtype === "string" && /^\/(?:text|application)\/xml$/i.test(subtype));
}

/** What the reading of a PDF keeps of it: the attachments by object number, the numbers that stand alone (a length can
 * be one), and by the object that says so the objects called by one of the standards' names. */
type Contents = { attachments: Map<number, Candidate>; numbers: Map<number, number>; names: Map<number, number[]> };

/** Reads [pdf] once from start to end; null when it is encrypted. An object written twice counts as it stands last,
 * and a name it gave before is gone. */
function contentsOf(pdf: string): Contents | null {
  const contents: Contents = { attachments: new Map(), numbers: new Map(), names: new Map() };
  const word = /obj|trailer/g;
  let noMoreEnds = false;
  for (let found = word.exec(pdf); found !== null; found = word.exec(pdf)) {
    const isTrailer = found[0] === "trailer";
    const id = isTrailer ? null : objectNumber(pdf, found.index);
    if (!isTrailer && id === null) continue;
    const { value, next } = readValue(pdf, word.lastIndex);
    word.lastIndex = next;
    if (value instanceof Map && value.has("/Encrypt") && (isTrailer || value.get("/Type") === "/XRef")) return null;
    if (id === null) continue;
    contents.numbers.delete(id);
    contents.attachments.delete(id);
    contents.names.delete(id);
    if (typeof value === "number") contents.numbers.set(id, value);
    if (value === undefined) continue;
    const named = namesIn(value);
    if (named.length > 0) contents.names.set(id, named);
    if (!(value instanceof Map)) continue;
    const begin = streamStart(pdf, next);
    if (begin === null) continue;
    // past the stream's data, in which nothing is an object of this file
    const length = value.get("/Length") ?? null;
    let end = fits(pdf, begin, length) ? begin + (length as number) : -1;
    if (end < 0 && !noMoreEnds) end = pdf.indexOf("endstream", begin);
    if (end < 0) noMoreEnds = true;
    word.lastIndex = end < 0 ? begin : end;
    if (mayBeXml(value)) contents.attachments.set(id, { at: begin, end, length, packed: packing(value) });
  }
  return contents;
}

/** Where the data of a stream begins whose dictionary ends at [from], or null when no stream follows. */
function streamStart(pdf: string, from: number): number | null {
  const word = /[\s\0]{0,64}stream(?:\r\n|\n|\r)/y;
  word.lastIndex = from;
  return word.test(pdf) ? word.lastIndex : null;
}

/** Whether [length] is the one of the data at [begin]: the word that ends it follows, after a line's end at most. */
function fits(pdf: string, begin: number, length: Value): boolean {
  if (typeof length !== "number" || !Number.isInteger(length) || length < 0 || begin + length > pdf.length) return false;
  const word = /[\s\0]{0,4}endstream/y;
  word.lastIndex = begin + length;
  return word.test(pdf);
}

/** Where the data of [candidate] stands: as long as it says, else up to the word that ends it, without the line's end
 * before that; null when nothing ends it. */
function rangeOf(pdf: string, candidate: Candidate, numbers: Map<number, number>): { from: number; to: number } | null {
  const { at, end, length } = candidate;
  const stated = isReference(length) ? numbers.get(length.ref) ?? null : length;
  if (fits(pdf, at, stated)) return { from: at, to: at + (stated as number) };
  if (end < 0) return null;
  const line = pdf.startsWith("\r\n", end - 2) ? 2 : pdf[end - 1] === "\n" || pdf[end - 1] === "\r" ? 1 : 0;
  return { from: at, to: Math.max(at, end - line) };
}

/** The invoice's XML attached to the PDF [bytes], or null when it is not clear which one that is. It is clear when every
 * attachment was read and is known, and one invoice is among them (the same XML twice is one). It is clear too when all
 * valid names of the standards call one invoice that was read whole: the others do not matter then. Undefined when the
 * time was [spent] before the answer: that says nothing about the file. */
export async function embeddedInvoice(bytes: Uint8Array, spent = () => false): Promise<string | null | undefined> {
  // one character per byte, so that a place in the text is the place in the file
  const pdf = new TextDecoder("latin1").decode(bytes);
  const contents = contentsOf(pdf);
  if (contents === null) return null;
  const { attachments, numbers } = contents;
  const named = new Set([...contents.names.values()].flat());
  const order = [...attachments].sort(([a, x], [b, y]) => Number(named.has(b)) - Number(named.has(a)) || x.at - y.at);
  // the work of one file: what its attachments unpack to, and no more packed bytes than it has, each read once at most
  const room = { chars: XML_CHARS_A_FILE };
  let packedLeft = bytes.length;
  const done: Array<{ from: number; to: number }> = [];
  // the invoices by their XML, and whether each is called by a name
  const invoices = new Map<string, boolean>();
  // whether something was seen and not read: with a name, or without one
  let unclearNamed = [...named].some((id) => !attachments.has(id));
  let unclear = unclearNamed;
  for (const [i, [id, candidate]] of order.entries()) {
    const range = i < CANDIDATES && candidate.packed !== null ? rangeOf(pdf, candidate, numbers) : null;
    let read: Read = "unclear";
    if (range !== null && range.to - range.from <= packedLeft && !done.some((d) => range.from < d.to && d.from < range.to)) {
      packedLeft -= range.to - range.from;
      done.push(range);
      const data = bytes.subarray(range.from, range.to);
      read = await xmlOf(candidate.packed ? inflated(data, spent) : stored(data), room, spent);
    }
    if (read === "out_of_time") return undefined;
    if (read === "unclear") {
      unclear = true;
      unclearNamed ||= named.has(id);
    } else if (read !== "other") invoices.set(read.xml, invoices.get(read.xml) || named.has(id));
  }
  if (!unclear && invoices.size === 1) return [...invoices.keys()][0];
  const called = [...invoices].filter(([, byName]) => byName);
  return called.length === 1 && !unclearNamed ? called[0][0] : null;
}
