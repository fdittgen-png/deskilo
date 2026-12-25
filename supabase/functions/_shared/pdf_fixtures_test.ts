// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A small writer of PDFs for the tests of the attachments, and the three
// invoices they carry.

const text = new TextEncoder();
const MB = 1024 * 1024;

/** A German name and a euro sign: what a wrong encoding would change. */
const SELLER = "Müller & Söhne €".replace("&", "&amp;");
const UBL = "urn:oasis:names:specification:ubl:schema:xsd:";
const XML = '<?xml version="1.0" encoding="UTF-8"?>\n';
export const cii = (number: string) =>
  XML + '<rsm:CrossIndustryInvoice xmlns:rsm="urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100"><ID>' + number +
  "</ID><Name>" + SELLER + "</Name></rsm:CrossIndustryInvoice>\n";
export const ublInvoice = (number: string) =>
  XML + '<!-- an invoice -->\n<Invoice xmlns="' + UBL + 'Invoice-2" xmlns:cbc="urn:x"><cbc:ID>' + number + "</cbc:ID></Invoice>";
export const ublCreditNote = (number: string) =>
  XML + "<ubl:CreditNote xmlns:cbc='urn:x' xmlns:ubl='" + UBL + "CreditNote-2'><cbc:ID>" + number + "</cbc:ID></ubl:CreditNote>";

/** [data] packed with Deflate, as FlateDecode reads it. */
export async function deflated(data: string | Uint8Array<ArrayBuffer>): Promise<Uint8Array<ArrayBuffer>> {
  return new Uint8Array(await new Response(new Blob([data]).stream().pipeThrough(new CompressionStream("deflate"))).arrayBuffer());
}

/** What a stream says of itself: every entry can be left out, or be wrong. */
type Entries = { type?: string; subtype?: string; filter?: string; length?: string; more?: string };

/** A PDF, written object by object in the order of the calls. */
export class Pdf {
  #parts: Uint8Array<ArrayBuffer>[] = [text.encode("%PDF-1.7\n%\u{e2}\u{e3}\n1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n")];

  /** Adds [part] as it stands. */
  raw(part: string | Uint8Array<ArrayBuffer>): this {
    this.#parts.push(typeof part === "string" ? text.encode(part) : part);
    return this;
  }

  /** Adds object [n] with [body]. */
  object(n: number, body: string): this {
    return this.raw(n + " 0 obj\n" + body + "\nendobj\n");
  }

  /** Adds object [n] as a stream of [data]: packed and an attachment, unless [entries] say something else. */
  stream(n: number, data: Uint8Array<ArrayBuffer>, entries: Entries = {}): this {
    const { type = "/EmbeddedFile", subtype = "/text#2Fxml", filter = "/FlateDecode", length = String(data.length), more = "" } = entries;
    const said = [["/Type", type], ["/Subtype", subtype], ["/Filter", filter], ["/Length", length]].filter(([, v]) => v !== "");
    return this.raw(n + " 0 obj\n<<" + said.map((e) => e.join(" ")).join(" ") + more + ">>\nstream\r\n").raw(data).raw("\nendstream\nendobj\n");
  }

  /** Adds object [n], which gives the attachment [file] its [name]. */
  named(n: number, name: string, file: number): this {
    return this.object(n, "<< /Type /Filespec /F (" + name + ") /UF (" + name + ") /EF << /F " + file + " 0 R /UF " + file + " 0 R >> >>");
  }

  /** The file, closed by its trailer with [entries]. */
  end(entries = "/Root 1 0 R"): Uint8Array<ArrayBuffer> {
    this.raw("xref\n0 1\n0000000000 65535 f \ntrailer\n<< " + entries + " >>\nstartxref\n0\n%%EOF\n");
    const file = new Uint8Array(this.#parts.reduce((size, p) => size + p.length, 0));
    let at = 0;
    for (const part of this.#parts) {
      file.set(part, at);
      at += part.length;
    }
    return file;
  }
}

/** [unit] over and over, [megabytes] long. */
export const repeated = (unit: string, megabytes: number): string => unit.repeat(Math.ceil((megabytes * MB) / unit.length)).slice(0, megabytes * MB);
