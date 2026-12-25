// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoice's data inside a PDF, read from files built here. The oracle is
// the XML that was put in, character by character.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { CANDIDATES, embeddedInvoice, invoiceXml, XML_CHARS, XML_CHARS_A_FILE } from "./embedded.ts";
import { cii, deflated, Pdf, repeated, ublCreditNote, ublInvoice } from "./pdf_fixtures_test.ts";

const bytes = (s: string) => new TextEncoder().encode(s);
/** What is found in [pdf], cut short for a readable failure. */
const found = async (pdf: Uint8Array) => (await embeddedInvoice(pdf))?.slice(0, 2000) ?? null;

Deno.test("each of the three invoices is found, packed or not, with its type or only its subtype", async () => {
  for (const xml of [cii("F-1"), ublInvoice("F-1"), ublCreditNote("A-1")]) {
    const packed = await deflated(xml);
    const files = [
      new Pdf().stream(5, packed),
      new Pdf().stream(5, packed, { filter: "[ /FlateDecode ]", more: " /DecodeParms [ << /Predictor 1 >> ]" }),
      new Pdf().stream(5, bytes(xml), { filter: "" }),
      new Pdf().stream(5, bytes(xml), { filter: "[]" }),
      new Pdf().stream(5, packed, { type: "" }),
      new Pdf().stream(5, packed, { type: "", subtype: "/application#2fxml" }),
      new Pdf().stream(5, packed, { subtype: "" }),
    ];
    for (const [i, file] of files.entries()) assertEquals(await found(file.end()), xml, "file " + i);
  }
});

Deno.test("the length: by reference, before or after the stream, wrong, or not there at all", async () => {
  const xml = cii("F-1");
  const packed = await deflated(xml);
  const files: Record<string, Pdf> = {
    after: new Pdf().stream(5, packed, { length: "6 0 R" }).object(6, String(packed.length)),
    before: new Pdf().object(6, String(packed.length)).stream(5, packed, { length: "6 0 R" }),
    "in an object stream": new Pdf().stream(5, packed, { length: "6 0 R" }),
    short: new Pdf().stream(5, packed, { length: "12" }),
    long: new Pdf().stream(5, packed, { length: "99999999999" }),
    negative: new Pdf().stream(5, packed, { length: "-1" }),
    none: new Pdf().stream(5, packed, { length: "" }),
  };
  for (const [name, file] of Object.entries(files)) assertEquals(await found(file.end()), xml, name);
  // the word that ends a stream can stand inside the data: a length that fits is believed first
  const tricky = xml.replace("<ID>", "<!-- endstream 7 0 obj << /Type /EmbeddedFile >> --><ID>");
  assertEquals(await found(new Pdf().stream(5, bytes(tricky), { filter: "" }).end()), tricky);
  assertEquals(await found(new Pdf().stream(5, bytes(tricky), { filter: "", length: "6 0 R" }).object(6, String(bytes(tricky).length)).end()), tricky);
});

Deno.test("several attachments: the only invoice among them, or the only one with a standard's name", async () => {
  const other = await deflated("<note>not an invoice</note>");
  const [one, two] = [await deflated(cii("one")), await deflated(ublInvoice("two"))];
  assertEquals(await found(new Pdf().stream(5, other).stream(6, one).end()), cii("one"));
  for (const name of ["factur-x.xml", "ZUGFeRD-invoice.xml", "xrechnung.xml"]) {
    const file = new Pdf().stream(6, one).named(8, "order.xml", 6).stream(7, two).named(9, name, 7);
    assertEquals(await found(file.end()), ublInvoice("two"), name);
  }
  const inline = new Pdf().stream(6, one).stream(7, two)
    .object(9, "<< /AF [ << /UF (order.xml) /EF << /F 6 0 R >> >> << /F (factur\\055x.xml) /EF << /F 7 0 R >> >> ] >>");
  assertEquals(await found(inline.end()), ublInvoice("two"), "a description inside another object, its name with a code in it");
  const utf16 = new Pdf().stream(6, one).stream(7, two)
    .object(9, "<< /UF <FEFF006600610063007400750072002D0078002E0078006D006C> /EF << /F 7 0 R >> >>");
  assertEquals(await found(utf16.end()), ublInvoice("two"), "a name in UTF-16");
  const named = new Pdf().stream(5, other).named(8, "factur-x.xml", 5).stream(6, one);
  assertEquals(await found(named.end()), cii("one"), "a name alone makes no invoice");
});

Deno.test("two different invoices and no valid name for one of them: the file does not say which, so none is taken", async () => {
  const [one, two] = [await deflated(cii("one")), await deflated(ublInvoice("two"))];
  const pair = () => new Pdf().stream(6, one).stream(7, two);
  assertEquals(await found(pair().end()), null, "no name");
  assertEquals(await found(pair().named(8, "factur-x.xml", 6).named(9, "xrechnung.xml", 7).end()), null, "a name for each");
  assertEquals(await found(pair().named(8, "factur-x.xml", 6).named(9, "xrechnung.xml", 6).end()), cii("one"), "two names for one");
  assertEquals(await found(pair().stream(8, bytes(cii("one")), { filter: "" }).named(9, "factur-x.xml", 8).end()), cii("one"));
  assertEquals(await found(new Pdf().stream(6, one).stream(7, bytes(cii("one")), { filter: "" }).end()), cii("one"), "the same invoice twice is one");
  // a name goes with the object that gave it
  assertEquals(await found(pair().named(9, "factur-x.xml", 6).named(9, "factur-x.xml", 7).end()), ublInvoice("two"));
  assertEquals(await found(pair().named(9, "factur-x.xml", 6).object(9, "<< /Type /Page >>").end()), null);
  // an invoice that cannot be read to its end is one all the same
  const cut = await deflated(cii("three").slice(0, -9));
  assertEquals(await found(new Pdf().stream(6, one).stream(7, cut).end()), null);
  assertEquals(await found(new Pdf().stream(6, one).stream(7, cut).named(9, "factur-x.xml", 6).end()), cii("one"));
  assertEquals(await found(new Pdf().stream(6, one).stream(7, cut).named(9, "factur-x.xml", 7).end()), null);
});

Deno.test("whatever was seen and not read makes the file unclear, unless the only standard's name calls an invoice read whole", async () => {
  const invoice = await deflated(cii("F-1"));
  const late = "<!--" + "x".repeat(70_000) + "-->" + ublInvoice("late");
  const unread: Record<string, (file: Pdf) => Pdf> = {
    "a packing not read here": (file) => file.stream(7, invoice, { filter: "/LZWDecode" }),
    "a predictor": (file) => file.stream(7, invoice, { more: " /DecodeParms << /Predictor 12 >>" }),
    "data in another file": (file) => file.stream(7, invoice, { more: " /F (elsewhere.xml)" }),
    "broken from its beginning": (file) => file.stream(7, bytes("no Deflate at all")),
    "cut off before its root": (file) => file.stream(7, bytes("<?xml version='1.0'?><rsm:Cross"), { filter: "" }),
    "a root that stands too late": (file) => file.stream(7, bytes(late), { filter: "" }),
    "spaces and no end": (file) => file.stream(7, bytes(" ".repeat(70_000)), { filter: "" }),
    "data that nothing ends": (file) => file.raw("7 0 obj\n<</Type/EmbeddedFile>>\nstream\n<note/>"),
  };
  for (const [what, add] of Object.entries(unread)) {
    assertEquals(await found(add(new Pdf().stream(6, invoice)).end()), null, what);
    assertEquals(await found(add(new Pdf().stream(6, invoice).named(9, "factur-x.xml", 6)).end()), cii("F-1"), what + ", and a name");
  }
  const lost = () => new Pdf().stream(6, invoice).named(9, "factur-x.xml", 77);
  assertEquals(await found(lost().end()), null, "a name whose object is missing");
  assertEquals(await found(lost().named(10, "xrechnung.xml", 6).end()), null, "one name is right, the other's object is missing");
  // the same invoice twice uses up most of what one file may unpack to: what no longer fits is not known
  const long = (n: number, mb: number) => deflated(cii("F-" + n).replace("<Name>", "<Name>" + " ".repeat(mb * 1024 * 1024)));
  const twice = async () => new Pdf().stream(6, await long(2, 4)).stream(7, await long(2, 4));
  assertEquals((await found((await twice()).end()))?.includes("F-2"), true);
  assertEquals(await found((await twice()).stream(8, await long(3, 3)).end()), null);
  // what plainly is another kind of file is read: it is no invoice
  const known = new Pdf().stream(6, invoice);
  for (const [i, start] of ["%PDF-1.4 a delivery note", "\x89PNG\r\n", "PK\x03\x04", "Dear customer", "<html><body>", "<note/>", "{}"].entries()) {
    const more = start[0] === "<" ? "<!-- text -->" : "\xff\x00".repeat(200);
    known.stream(20 + i, Uint8Array.from(start + more, (c) => c.charCodeAt(0)), { subtype: "", filter: "" });
  }
  assertEquals(await found(known.end()), cii("F-1"));
});

Deno.test("no part of a file is unpacked twice: twenty attachments over the same bytes cost what one does", async () => {
  // blocks of Deflate that hold nothing: all of the work and no output
  const blocks = new Uint8Array(9 * 1024 * 1024);
  for (let i = 2; i + 5 <= blocks.length; i += 5) blocks.set([0, 0, 0, 0xff, 0xff], i);
  blocks.set([0x78, 0x5e]); // the head of zlib that is text too: what holds it stays readable
  const cost = async (times: number) => {
    // each seems to end at once, but its length reaches over all that follow, whose first lines it holds as text
    const file = new Pdf();
    const close = "\nendstream\nendobj\n";
    const head = (n: number) => n + " 0 obj\n<</Type/EmbeddedFile/Filter/FlateDecode/Length " + (100 + n) + " 0 R>>\nstream\n";
    const inside = close.length + head(10).length + 2;
    for (let n = 10; n < 10 + times; n++) {
      if (n > 10) file.raw(new Uint8Array([0, inside, 0, 0xff - inside, 0xff])).raw(close);
      file.raw(head(n)).raw(new Uint8Array([0x78, 0x5e]));
    }
    file.raw(blocks.subarray(2)).raw(close);
    for (let n = 10; n < 10 + times; n++) file.object(100 + n, String(blocks.length + (9 + times - n) * (inside + 5)));
    const pdf = file.end();
    const started = performance.now();
    assertEquals(await found(pdf), null);
    return performance.now() - started;
  };
  await cost(1);
  const [once, often] = [await cost(1), await cost(CANDIDATES)];
  assert(often < 5 * once + 200, "one " + Math.round(once) + " ms, twenty " + Math.round(often) + " ms");
  // an attachment inside another one's bytes is not looked at, so nothing is said about it
  const inner = new Pdf().raw("5 0 obj\n<</Type/EmbeddedFile/Length 6 0 R>>\nstream\n<note/>\nendstream\n");
  const invoice = bytes(cii("F-1"));
  const before = "7 0 obj\n<</Type/EmbeddedFile/Length " + invoice.length + ">>\nstream\n";
  inner.raw(before).raw(invoice).raw("\nendstream\nendobj\n").object(6, String("<note/>\nendstream\n".length + before.length + invoice.length));
  assertEquals(await found(inner.end()), null);
});

Deno.test("the end of the round's time ends the unpacking, and is no answer about the file", async () => {
  const file = new Pdf().stream(5, await deflated(cii("F-1"))).end();
  assertEquals(await embeddedInvoice(file, () => true), undefined);
  let asked = 0;
  const long = await deflated(cii(Array.from({ length: 50_000 }, (_, i) => String((i * 7919) % 99_991)).join(" ")));
  assertEquals(await embeddedInvoice(new Pdf().stream(5, long).end(), () => ++asked > 20), undefined);
  assertEquals((await embeddedInvoice(file, () => false))?.length, cii("F-1").length);
});

Deno.test("only so many attachments are looked into; the one with a standard's name is among them", async () => {
  const other = await deflated("<note/>");
  const many = () => {
    const file = new Pdf();
    for (let i = 0; i < CANDIDATES; i++) file.stream(10 + i, other);
    return file;
  };
  const invoice = await deflated(cii("late"));
  assertEquals(await found(many().stream(99, invoice).end()), null);
  assertEquals(await found(many().stream(99, invoice).named(100, "factur-x.xml", 99).end()), cii("late"));
  assertEquals(await found(new Pdf().raw(many().stream(99, invoice).end()).stream(5, invoice).end()), null, "what was not looked at could be another invoice");
});

Deno.test("an object written twice, and an update at the file's end: the later one counts", async () => {
  const [old, now] = [await deflated(cii("old")), await deflated(cii("new"))];
  assertEquals(await found(new Pdf().stream(5, old).stream(5, now).end()), cii("new"));
  const updated = new Pdf().raw(new Pdf().stream(5, old, { length: "6 0 R" }).object(6, "7").end())
    .stream(5, now, { length: "6 0 R" }).object(6, String(now.length)).end("/Root 1 0 R /Prev 9");
  assertEquals(await found(updated), cii("new"));
  assertEquals(await found(new Pdf().stream(5, old).object(5, "<< /Type /Page >>").end()), null, "the later one is no attachment");
});

Deno.test("what follows the data does no harm; data that is cut short or broken is no invoice", async () => {
  const xml = cii("F-1");
  const packed = await deflated(xml);
  const joined = (a: Uint8Array, b: Uint8Array) => new Uint8Array([...a, ...b]);
  for (const garbage of ["\n", "\r\n\r\n", " garbage after the data"]) {
    assertEquals(await found(new Pdf().stream(5, joined(packed, bytes(garbage))).end()), xml);
  }
  assertEquals(await found(joined(new Pdf().stream(5, packed).end(), bytes(repeated("\x00\x07 garbage", 1)))), xml);
  assertEquals(await found(joined(bytes("sent by a mailer\n"), new Pdf().stream(5, packed).end())), xml);
  const long = cii(Array.from({ length: 5000 }, (_, i) => String((i * 7919) % 9973)).join(" "));
  const whole = await deflated(long);
  assertEquals(await embeddedInvoice(new Pdf().stream(5, whole).end()), long);
  assertEquals(await found(new Pdf().stream(5, whole.slice(0, whole.length / 2)).end()), null, "cut short");
  assertEquals(await found(new Pdf().stream(5, bytes(xml.slice(0, -9)), { filter: "" }).end()), null, "cut short, not packed");
  const broken = whole.map((b, i) => (i > 900 && i < 950 ? b ^ 0xff : b));
  assertEquals(await found(new Pdf().stream(5, broken).end()), null, "broken in the middle");
  assertEquals(await found(new Pdf().stream(5, bytes("no Deflate at all")).end()), null);
});

Deno.test("what is not read here is not found: another filter, a predictor, an external file, an encrypted file, none at all", async () => {
  const packed = await deflated(cii("F-1"));
  const files: Record<string, Uint8Array> = {
    filter: new Pdf().stream(5, packed, { filter: "/LZWDecode" }).end(),
    "two filters": new Pdf().stream(5, packed, { filter: "[ /ASCII85Decode /FlateDecode ]" }).end(),
    predictor: new Pdf().stream(5, packed, { more: " /DecodeParms << /Predictor 12 >>" }).end(),
    external: new Pdf().stream(5, packed, { more: " /F (elsewhere.xml)" }).end(),
    encrypted: new Pdf().stream(5, packed).end("/Root 1 0 R /Encrypt 9 0 R"),
    "encrypted, its trailer a stream": new Pdf().stream(5, packed).stream(9, packed, { type: "/XRef", subtype: "", more: " /Encrypt 8 0 R" }).end(""),
    "another type": new Pdf().stream(5, packed, { type: "/XObject", subtype: "/Image" }).end(),
    "no attachment": new Pdf().end(),
    empty: new Pdf().stream(5, new Uint8Array(0)).end(),
    "no PDF": new Uint8Array(0),
  };
  for (const [name, file] of Object.entries(files)) assertEquals(await found(file), null, name);
});

Deno.test("only an invoice's root counts, in its own namespace", async () => {
  const roots = [
    "<Invoice><ID/></Invoice>",
    '<Invoice xmlns="urn:x"></Invoice>',
    '<Order xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"></Order>',
    '<a:Invoice xmlns:b="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"></a:Invoice>',
    '<constructor xmlns="urn:x"></constructor>',
    "<!-- <CrossIndustryInvoice> -->",
    "<?xml version='1.0'",
    "",
  ];
  for (const xml of roots) assertEquals([await invoiceXml(bytes(xml)), await found(new Pdf().stream(5, bytes(xml), { filter: "" }).end())], [null, null], xml);
});

Deno.test("the encoding is the one the file names; what is no text in it is no invoice", async () => {
  const xml = cii("F-1");
  const utf16 = (little: boolean) => {
    const data = new DataView(new ArrayBuffer(xml.length * 2 + 2));
    [..."\u{feff}" + xml].forEach((c, i) => data.setUint16(i * 2, c.charCodeAt(0), little));
    return new Uint8Array(data.buffer);
  };
  assertEquals([await invoiceXml(utf16(true)), await invoiceXml(utf16(false)), await invoiceXml(bytes("\u{feff}" + xml))], [xml, xml, xml]);
  const latin = xml.replace("UTF-8", "ISO-8859-1").replace(" €", "");
  assertEquals(await invoiceXml(Uint8Array.from(latin, (c) => c.charCodeAt(0))), latin);
  assertEquals(await found(new Pdf().stream(5, await deflated(Uint8Array.from(latin, (c) => c.charCodeAt(0)))).end()), latin);
  assertEquals(await invoiceXml(Uint8Array.from(latin.replace("ISO-8859-1", "UTF-8"), (c) => c.charCodeAt(0))), null, "not UTF-8");
  assertEquals(await invoiceXml(bytes(xml.replace("UTF-8", "x-unknown"))), null);
  assertEquals(await invoiceXml(bytes(xml.replace("F-1", "F\x001"))), null, "a NUL, which the database would refuse for ever");
});

Deno.test("too long: the unpacking stops at the limit, and the other attachments are looked at", async () => {
  const padded = (size: number) => cii("F-1").replace("<ID>", "<ID>" + " ".repeat(size));
  const base = padded(0).length;
  assertEquals((await embeddedInvoice(new Pdf().stream(5, await deflated(padded(XML_CHARS - base))).end()))?.length, XML_CHARS);
  assertEquals(await found(new Pdf().stream(5, await deflated(padded(XML_CHARS - base + 1))).end()), null);
  assertEquals(await invoiceXml(bytes(padded(XML_CHARS - base + 1))), null);
  const invoice = await deflated(cii("F-2"));
  const spaces = await deflated(new Uint8Array(100 * 1024 * 1024).fill(32));
  const begun = await deflated(cii("F-1").slice(0, 200) + repeated(" ", 100));
  const together = XML_CHARS_A_FILE / XML_CHARS;
  for (const [bomb, times, name, xml] of [[spaces, CANDIDATES - 1, "factur-x.xml", cii("F-2")], [spaces, 1, "", null], [begun, together, "factur-x.xml", cii("F-2")], [begun, 1, "", null]] as const) {
    const file = new Pdf();
    for (let i = 0; i < times; i++) file.stream(10 + i, bomb);
    const started = performance.now();
    file.stream(99, invoice);
    if (name !== "") file.named(100, name, 99);
    assertEquals(await found(file.end()), xml);
    const took = performance.now() - started;
    assert(took < 3000, times + " files that unpack to 100 MB each took " + Math.round(took) + " ms");
  }
});

Deno.test("the time grows with the size of a hostile file, not faster", async () => {
  const units: Record<string, string> = {
    digits: "1",
    objects: "1 0 obj",
    "words that end none": "obj",
    "open dictionaries": "1 0 obj<<",
    "open lists": "1 0 obj[[[[",
    "open texts": "1 0 obj(\\",
    "open hexadecimal": "1 0 obj<",
    comments: "1 0 obj%",
    "long numbers": "1 0 obj" + "1".repeat(60_000) + "x",
    "streams without an end": "1 0 obj<</Type/EmbeddedFile>>stream\n",
    "streams with a length that fits nothing": "1 0 obj<</Type/EmbeddedFile/Length 9>>stream\nendstream",
    descriptions: "1 0 obj<</EF<</F 1 0 R>>/F(factur-x.xml)>>",
    trailers: "trailer<<",
    spaces: " ",
    names: "1 0 obj<</" + "#41".repeat(20_000),
  };
  for (const [name, unit] of Object.entries(units)) {
    const file = new Pdf().raw(repeated(unit, 10)).end();
    const started = performance.now();
    assertEquals(await embeddedInvoice(file), null, name);
    const took = performance.now() - started;
    // a time that grew with the square of the size would be hours
    assert(took < 4000, name + " took " + Math.round(took) + " ms");
  }
  const attribute = "<Invoice " + repeated("a='", 9);
  assertEquals([await invoiceXml(bytes(attribute)), await invoiceXml(bytes(repeated("<!--", 9)))], [null, null]);
});
