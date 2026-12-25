// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2358 — what every e-invoicing connector shares: the shapes, and the
// one rule for turning a provider's answer into a logged outcome. Each
// connector is pure and takes its `fetch` as a parameter, so the tests
// answer for the provider and no request ever leaves a test run.

import type { Config, Fetch } from "../../_shared/platform_client.ts";

export type { Config, Fetch };
export { join, parseJson, toBase64 } from "../../_shared/platform_client.ts";

export interface Submission {
  /** accepted = the platform took the upload; rejected = it affirmatively
   * refused the upload; failed = nothing can have been accepted (#3335);
   * uncertain = the upload may have landed and the answer is missing,
   * unreadable or ambiguous — never to be resent automatically. */
  status: "accepted" | "rejected" | "failed" | "uncertain";
  /** The HTTP status of a refusing answer, when there was one. */
  httpStatus?: number;
  externalId: string;
  detail: string;
  /** What the provider said about the document, as it said it: the
   * Peppol evidence, the SdI notification, the KSeF number and UPO
   * reference, the ANAF download id. Stored with the transmission. */
  receipt: Record<string, unknown>;
  /** #3881 -- the platform holds the upload but has no verdict on the
   * document yet: [receipt] is what it said, and it decides nothing. */
  pending?: boolean;
  /** #3932 -- the platform decided the document in the answer to the upload
   * itself (no later query exists): the handler records it as the verdict. */
  verdict?: "accepted" | "rejected";
}

/** What a check of the connection found: the account's company, as far as the platform says it, or why there is no
 * connection. `register` says that the number is of a company register, and not one a test account made up. */
export type ConnectionCheck =
  | { ok: true; companyName: string | null; companyNumber: string | null; register: boolean; live: boolean | null }
  | { ok: false; reason: "access_refused" | "not_reachable" | "unexpected_answer"; httpStatus?: number };

/** One provider, declared where it is implemented (#3337). The registry in
 * connectors.ts is the only list of them: removing a provider is deleting its
 * file and its line there, and no switch elsewhere names it. */
export interface Connector {
  /** The value of `einvoice_credentials.provider`. */
  id: string;
  /** The config fields the provider cannot send without. */
  requiredFields: string[];
  /** The syntaxes it accepts, by the app's format names; empty = anything. */
  acceptedFormats: string[];
  /** The documented test environment the owner starts from. */
  sandbox: Config;
  /** #3883 -- a sandbox test document opens the national channel's issuing
   * gate: the connector reads the platform's own verdict on a document. */
  testDocument?: boolean;
  submit(
    cfg: Config,
    doc: ConnectorDocument,
    fetchImpl: Fetch,
  ): Promise<Submission>;
  /** Whether the stored access opens the account, with nothing sent; absent = the provider has no check. */
  check?(cfg: Config, fetchImpl: Fetch): Promise<ConnectionCheck>;
  /** What became of an earlier submission; absent = no read-back. */
  status?(
    cfg: Config,
    externalId: string,
    fetchImpl: Fetch,
  ): Promise<Submission>;
}

export interface ConnectorDocument {
  fileName: string;
  mimeType: string;
  bytes: Uint8Array<ArrayBuffer>;
  /** The app's EInvoiceFormat name (facturX, en16931Cii, peppolBis, …). */
  format: string;
  /** Where a network delivers it: the buyer's electronic address
   * (BT-49) — Peppol routes by it. */
  receiver?: { scheme: string; id: string };
  /** The invoice number, for providers that track by it. */
  number?: string;
  /** Called by a connector immediately before the request that carries the
   * document: from then on a missing or unreadable answer is `uncertain`,
   * before it nothing can have been accepted (#3335). */
  onDispatch?: () => void;
}

/** A provider's own words, cut to what a log row can hold. */
export const clip = (text: string, max = 500): string => text.slice(0, max);

/** A word or sentence of a platform as one line of plain text of at most [max] characters; "" for anything else. */
export const plain = (said: unknown, max: number): string =>
  typeof said === "string" ? clip(said.slice(0, 4 * max).replace(/[\p{Cc}\s]+/gu, " ").trim(), max) : "";

/** Text with what can carry a credential taken out: a URL (its query can
 * carry a key) and a `key=value` pair of a secret's name. */
export const redact = (text: string): string =>
  text
    .replace(/\b[a-z][a-z0-9+.-]*:\/\/\S+/gi, "[url]")
    .replace(
      /\b(api[_-]?key|key|token|secret|password|authorization|signature)=\S+/gi,
      "$1=[redacted]",
    );

/** An error as the log and the record may keep it: its class and its
 * message with nothing that can carry a credential, never the object (its
 * stack and fields can hold the request's address). */
export const safeError = (error: unknown): string =>
  clip(
    error instanceof Error
      ? `${error.name}: ${redact(error.message)}`
      : redact(String(error)),
  );

/** A non-2xx answer: the provider said no. */
export async function refused(res: Response): Promise<Submission> {
  const text = await res.text();
  return {
    status: "rejected",
    httpStatus: res.status,
    externalId: "",
    detail: clip(`${res.status} ${text}`),
    receipt: {},
  };
}

/** The provider could not be reached (or answered something unreadable
 * before a decision existed). */
export const unreachable = (error: unknown): Submission => ({
  status: "failed",
  externalId: "",
  // A refused destination (#3090) keeps its fixed key; anything else is
  // the platform or the network speaking, clipped for the log.
  detail: error instanceof Error &&
      (error.message === "destination_not_allowed" ||
        error.message === "redirect_refused")
    ? error.message
    : safeError(error),
  receipt: {},
});

export const accepted = (
  externalId: string,
  detail: string,
  receipt: Record<string, unknown> = {},
): Submission => ({
  status: "accepted",
  externalId,
  detail: clip(detail),
  receipt,
});

/** #3881 -- the platform answered and holds the upload, but has no verdict on
 * the document yet: the handler stores [receipt] and records no verdict and
 * no query error. */
export const noVerdictYet = (
  externalId: string,
  detail: string,
  receipt: Record<string, unknown> = {},
): Submission => ({ ...accepted(externalId, detail, receipt), pending: true });

export function fromBase64(text: string): Uint8Array<ArrayBuffer> {
  return Uint8Array.from(atob(text), (c) => c.charCodeAt(0));
}
