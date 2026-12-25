// SPDX-License-Identifier: AGPL-3.0-or-later
//
// fr_pa — a French plateforme agréée through the common API the
// accredited platforms expose: AFNOR XP Z12-013 ("Interfaces de service
// des plateformes", Flow Service: POST /v1/flows, GET /v1/flows/{id}),
// authenticated by OAuth 2.0 client credentials (RFC 6749 §4.4). The
// platform routes the invoice through the national directory and reports
// it to the DGFiP; its lifecycle statuses come back on the flow.
//
// The base URL and the token URL are the platform's own: there is no
// shared sandbox, so the live round-trip needs the account the owner
// opens with one platform. Nothing here has been exchanged with one yet.

import {
  accepted,
  clip,
  Config,
  Connector,
  ConnectorDocument,
  Fetch,
  join,
  noVerdictYet,
  parseJson,
  refused,
  Submission,
} from "./common.ts";
import { clientCredentialsToken } from "../../_shared/platform_client.ts";

export { clientCredentialsToken };

/** The flow syntax the standard names for each of the app's formats. */
export const FLOW_SYNTAX: Record<string, string> = {
  en16931Cii: "CII",
  en16931Ubl: "UBL",
  facturX: "Factur-X",
};

export async function submitFrPa(
  cfg: Config,
  doc: ConnectorDocument,
  fetchImpl: Fetch,
): Promise<Submission> {
  const token = await clientCredentialsToken(cfg, fetchImpl);
  if (token instanceof Response) return refused(token);
  const trackingId = doc.number || doc.fileName;
  const form = new FormData();
  form.append(
    "flowInfo",
    new Blob([JSON.stringify({
      trackingId,
      name: doc.fileName,
      processingRule: "B2B",
      flowSyntax: FLOW_SYNTAX[doc.format] ?? "CII",
    })], { type: "application/json" }),
  );
  form.append(
    "file",
    new Blob([doc.bytes], { type: doc.mimeType }),
    doc.fileName,
  );
  doc.onDispatch?.();
  const res = await fetchImpl(join(cfg.base_url, "v1/flows"), {
    method: "POST",
    headers: { "Authorization": `Bearer ${token}` },
    body: form,
  });
  if (!res.ok) return refused(res);
  const text = await res.text();
  const body = parseJson(text);
  const flowId = String(body.flowId ?? body.id ?? "");
  return accepted(flowId, text, { flowId, trackingId });
}

/** How many reasons of a refusal are kept. */
const REASONS = 20;

/** A word or sentence of the platform as one line of plain text of at most [max] characters; "" for anything else. */
const plain = (said: unknown, max: number): string =>
  typeof said === "string" ? clip(said.slice(0, 4 * max).replace(/[\p{Cc}\s]+/gu, " ").trim(), max) : "";

/** Why the platform refused a flow: the details of its acknowledgement at level Error, not the warnings beside them. */
function reasonsOf(details: unknown): Array<{ item: string; reasonCode: string; reasonMessage: string }> {
  if (!Array.isArray(details)) return [];
  return details.filter((d) => d?.level === "Error").slice(0, REASONS).map((d) => ({
    item: plain(d.item, 200),
    reasonCode: plain(d.reasonCode, 64),
    reasonMessage: plain(d.reasonMessage, 500),
  }));
}

/** What the platform says of a flow it was sent. Its acknowledgement is about its own checks (virus, integrity, format,
 * sent twice): Error refuses the document. Ok says that the platform has taken it, which is no word of the customer:
 * it is kept in the receipt and is no verdict, as is Pending and a word the description does not know. */
export async function statusFrPa(
  cfg: Config,
  flowId: string,
  fetchImpl: Fetch,
): Promise<Submission> {
  const token = await clientCredentialsToken(cfg, fetchImpl);
  if (token instanceof Response) return refused(token);
  const res = await fetchImpl(
    join(cfg.base_url, `v1/flows/${encodeURIComponent(flowId)}`),
    {
      method: "GET",
      headers: {
        "Authorization": `Bearer ${token}`,
        "Accept": "application/json",
      },
    },
  );
  if (!res.ok) return refused(res);
  const text = await res.text();
  const body = parseJson(text);
  const acknowledgement = (body.acknowledgement ?? {}) as { status?: unknown; details?: unknown };
  // "acknowledgement" is the key that a later answer replaces in the record, and the app does not show it as the state of
  // the document, as it does "flowStatus"
  const receipt = { flowId, flowStatus: plain(body.flowStatus ?? body.status, 64) };
  const status = plain(acknowledgement.status, 64);
  if (acknowledgement.status !== "Error") {
    return noVerdictYet(flowId, text, status === "" ? receipt : { ...receipt, acknowledgement: { status } });
  }
  const reasons = reasonsOf(acknowledgement.details);
  return {
    status: "rejected",
    externalId: flowId,
    detail: clip(reasons.map((r) => `${r.reasonCode}: ${r.reasonMessage} (${r.item})`).join("; ")),
    receipt: { ...receipt, acknowledgement: { status, reasons } },
  };
}

/** The fr_pa connector record (#3337). */
export const frPaConnector: Connector = {
  id: "fr_pa",
  requiredFields: ["base_url", "token_url", "client_id", "client_secret"],
  acceptedFormats: ["en16931Cii", "facturX", "en16931Ubl"],
  sandbox: {},
  submit: submitFrPa,
  status: statusFrPa,
};
