// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2470 — the HMRC actions of accounting-connect: the open obligations of a
// connected VAT registration, the submission of a PREPARED return, and
// HMRC's own check of the fraud-prevention headers.
//
//   POST {action: "hmrc_obligations", connection_id, declaration_id, client}
//   POST {action: "hmrc_submit", connection_id, declaration_id, boxes, client}
//   POST {action: "hmrc_validate_headers", connection_id, client}
//
// The database decides first, with the caller's own token
// (`hmrc_filing_context_v1`: the owner of a GB space with mtdSubmission and
// vatDeclarations on, a prepared and unchanged return, a connected registration
// bound to the space's own VAT number). The URL, the VRN and the period come
// from that answer and the installation's chosen environment, never from the
// request. The nine boxes the client sends are checked against the server's
// own totals before anything leaves. Only a receipt from HMRC files the
// return, through the service-only `file_vat_declaration_hmrc_v1`. A timeout
// or an empty answer is UNCONFIRMED: nothing is filed, no receipt is invented
// and nothing is retried here; a later duplicate is HMRC's to report.

import { HMRC_ENVIRONMENTS, hmrcEndpoints } from "../_shared/hmrc_endpoints.ts";
import {
  differingBoxes,
  hasAcquisitionLines,
  nineBoxesFromLines,
} from "../_shared/hmrc_boxes.ts";
import {
  type ClientValues,
  fraudHeaders,
  FraudHeadersMissing,
  type HmrcFailure,
  HmrcInputError,
  type NineBoxes,
  obligationFor,
  openObligations,
  submitReturn,
  validateHeaders,
  type VendorValues,
} from "../_shared/hmrc_mtd.ts";
import { type Deps, FN, json, resolved, UUID } from "./connection.ts";
import { logLine } from "../_shared/log.ts";
import { freshToken } from "./deliver.ts";

const text = (v: unknown, max: number): string =>
  typeof v === "string" ? v.trim().slice(0, max) : "";

/** The browser's own values, as the web client collected them. Nothing is
 * guessed here: a missing value stays empty and the headers refuse. */
function clientOf(
  raw: unknown,
  request: Request,
  now: Date,
  userId: string,
): ClientValues {
  const c = typeof raw === "object" && raw !== null
    ? raw as Record<string, unknown>
    : {};
  // The address the trusted proxy in front of this function appended last:
  // an earlier hop is whatever the client claimed.
  const hops = text(request.headers.get("x-forwarded-for"), 400).split(",").map(
    (h) => h.trim(),
  ).filter(Boolean);
  const forwarded = hops.length > 0 ? hops[hops.length - 1] : "";
  return {
    browserJsUserAgent: text(c.browser_js_user_agent, 400),
    deviceId: text(c.device_id, 100),
    // Who the person is comes from the verified sign-in, never from the page.
    userId,
    timezone: text(c.timezone, 20),
    screens: text(c.screens, 200),
    windowSize: text(c.window_size, 100),
    doNotTrack: c.do_not_track === true,
    multiFactor: text(c.multi_factor, 300) || undefined,
    // The person's public address and port as THIS server saw them.
    publicIp: forwarded,
    publicIpTimestamp: now.toISOString(),
    publicPort: text(request.headers.get("x-forwarded-port"), 6),
  };
}

function vendorOf(deps: Deps, client: ClientValues): VendorValues {
  return {
    productName: "Deskilo Cowork",
    version: `deskilo=${text(deps.env("DESKILO_VERSION"), 40) || "unknown"}`,
    publicIp: text(deps.env("HMRC_VENDOR_PUBLIC_IP"), 60),
    forwardedFor: client.publicIp,
  };
}

/** The user id of the bearer token (the gateway verified its signature). */
function subjectOf(authorization: string): string {
  try {
    const payload = authorization.replace(/^Bearer /i, "").split(".")[1] ?? "";
    const json = JSON.parse(
      atob(payload.replace(/-/g, "+").replace(/_/g, "/")),
    );
    const sub = typeof json?.sub === "string" ? json.sub : "";
    return UUID.test(sub) ? sub : "";
  } catch {
    return "";
  }
}

async function sha256Hex(text: string): Promise<string> {
  const bytes = new TextEncoder().encode(text);
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
  return [...digest].map((b) => b.toString(16).padStart(2, "0")).join("");
}

const failureStatus: Record<HmrcFailure["reason"], number> = {
  token: 401,
  not_authorised: 403,
  already_submitted: 409,
  refused: 422,
  busy: 429,
  unreachable: 504,
};

function failed(f: HmrcFailure): Response {
  // A timeout or a server fault is NOT a refusal: the return may have
  // arrived. It is unconfirmed, and the person checks at HMRC before trying
  // again.
  if (f.reason === "unreachable") {
    return json({ error: "unconfirmed", code: f.code }, 504);
  }
  return json({ error: f.reason, code: f.code }, failureStatus[f.reason]);
}

type Context = {
  declaration_id: string;
  period_start: string;
  period_end: string;
  total_vat_cents: number;
  /** The prepared return's own lines (the server computes the boxes from them). */
  lines: unknown;
  vrn: string;
  connection_id: string;
};

/** Everything the three actions share: the caller's right, the chosen
 * environment, a fresh token and the headers. */
async function prepare(
  deps: Deps,
  request: Request,
  authorization: string,
  body: Record<string, unknown>,
  needsDeclaration: boolean,
): Promise<
  | { response: Response }
  | {
    api: string;
    sandbox: boolean;
    token: string;
    vrn: string;
    fraud: Record<string, string>;
    context?: Context;
  }
> {
  const connectionId = text(body.connection_id, 40);
  const declarationId = text(body.declaration_id, 40);
  if (
    !UUID.test(connectionId) || (needsDeclaration && !UUID.test(declarationId))
  ) {
    return {
      response: json(
        { error: "connection_id and declaration_id required" },
        400,
      ),
    };
  }
  const endpoints = hmrcEndpoints(deps.env);
  if (!endpoints) {
    return { response: json({ error: "hmrc_not_configured" }, 503) };
  }
  let context: Context | undefined;
  if (needsDeclaration) {
    const r = await deps.caller(authorization).rpc("hmrc_filing_context_v1", {
      p_declaration_id: declarationId,
      p_connection_id: connectionId,
    });
    if (r.error || !r.data) {
      return {
        response: json({ error: "not allowed to file this return" }, 403),
      };
    }
    context = r.data as Context;
  } else {
    const r = await deps.caller(authorization).rpc(
      "hmrc_connection_manageable_v1",
      { p_connection_id: connectionId },
    );
    if (r.error || !r.data) {
      return {
        response: json({ error: "not allowed to use this connection" }, 403),
      };
    }
  }
  const held = await resolved(deps, connectionId);
  if (
    !held || held.revoked || held.target_id !== "hmrc_mtd" ||
    held.status !== "connected"
  ) {
    return { response: json({ error: "connect_hmrc_first" }, 409) };
  }
  const vrn = context?.vrn ?? held.remote_tenant_id;
  if (!/^\d{9}$/.test(vrn) || held.remote_tenant_id !== vrn) {
    return { response: json({ error: "wrong_registration" }, 409) };
  }
  const token = await freshToken(deps, held);
  if (!token) return { response: json({ error: "sign_in_again" }, 401) };
  const client = clientOf(
    body.client,
    request,
    (deps.now ?? (() => new Date()))(),
    subjectOf(authorization),
  );
  let fraud: Record<string, string>;
  try {
    fraud = fraudHeaders(client, vendorOf(deps, client));
  } catch (e) {
    if (e instanceof FraudHeadersMissing) {
      return {
        response: json(
          { error: "fraud_headers_missing", missing: e.missing },
          422,
        ),
      };
    }
    throw e;
  }
  return { api: endpoints.api, sandbox: endpoints === HMRC_ENVIRONMENTS.sandbox, token, vrn, fraud, context };
}

const boxesOf = (raw: unknown): NineBoxes | null => {
  if (typeof raw !== "object" || raw === null) return null;
  const b = raw as Record<string, unknown>;
  const keys: (keyof NineBoxes)[] = [
    "vatDueSales",
    "vatDueAcquisitions",
    "totalVatDue",
    "vatReclaimedCurrPeriod",
    "netVatDue",
    "totalValueSalesExVAT",
    "totalValuePurchasesExVAT",
    "totalValueGoodsSuppliedExVAT",
    "totalAcquisitionsExVAT",
  ];
  const out = {} as Record<string, number>;
  for (const k of keys) {
    if (typeof b[k] !== "number") return null;
    out[k] = b[k] as number;
  }
  return out as unknown as NineBoxes;
};

export async function hmrcObligations(
  deps: Deps,
  request: Request,
  authorization: string,
  body: Record<string, unknown>,
): Promise<Response> {
  const p = await prepare(deps, request, authorization, body, true);
  if ("response" in p) return p.response;
  const c = p.context!;
  const r = await openObligations(
    deps.fetcher ?? fetch,
    p.api,
    p.vrn,
    p.token,
    p.fraud,
    c.period_start,
    c.period_end,
  );
  if (!r.ok) return failed(r);
  return json({
    obligations: r.obligations,
    matched: obligationFor(r.obligations, c.period_start, c.period_end),
  });
}

export async function hmrcSubmit(
  deps: Deps,
  request: Request,
  authorization: string,
  body: Record<string, unknown>,
): Promise<Response> {
  const sent = boxesOf(body.boxes);
  if (!sent) return json({ error: "nine boxes required" }, 400);
  const p = await prepare(deps, request, authorization, body, true);
  if ("response" in p) return p.response;
  const c = p.context!;
  // The nine boxes are the SERVER's, computed from the prepared return's own
  // lines (the contract shared with the Dart form catalogue). What the page
  // shows must equal them to the penny, box by box; otherwise nothing leaves.
  if (hasAcquisitionLines(c.lines)) {
    return json({ error: "acquisition_not_supported" }, 422);
  }
  const boxes = nineBoxesFromLines(c.lines);
  if (!boxes) return json({ error: "return_not_computable" }, 409);
  const pence = (n: number) => Math.round(n * 100);
  if (
    pence(boxes.totalVatDue) - pence(boxes.vatReclaimedCurrPeriod) !==
      Number(c.total_vat_cents)
  ) {
    return json({ error: "figures_differ_from_return" }, 409);
  }
  const differing = differingBoxes(boxes, sent);
  if (differing.length > 0) {
    return json({ error: "figures_differ_from_return", boxes: differing }, 409);
  }

  const actor = subjectOf(authorization);
  const fileHere = async (receipt: { formBundleNumber: string }) => {
    const filed = await deps.service().rpc("file_vat_declaration_hmrc_v1", {
      p_declaration_id: c.declaration_id,
      p_actor_user: actor,
      p_receipt: receipt.formBundleNumber,
    });
    return !filed.error;
  };

  // One submission at a time per return; a return HMRC already accepted is
  // only filed here from the receipt kept, and posts nothing.
  const holder = crypto.randomUUID();
  // The figures this submission is for: a return prepared again with other
  // lines never inherits an earlier acceptance.
  const keys = Object.keys(boxes).sort() as (keyof typeof boxes)[];
  const digest = await sha256Hex(
    JSON.stringify([
      c.period_start,
      c.period_end,
      p.vrn,
      ...keys.map((k) => [k, pence(boxes[k])]),
    ]),
  );
  // The database cannot know which office this server reaches. The sandbox is
  // asked for by its own name; the other name means the real one, and is
  // refused to a business that stands on a chosen date.
  const claim = await deps.service().rpc(p.sandbox ? "claim_hmrc_sandbox_submission_v1" : "claim_hmrc_submission_v2", {
    p_declaration_id: c.declaration_id,
    p_holder: holder,
    p_seconds: 60,
    p_boxes_sha256: digest,
    p_recovery_marker: typeof body.recovery_marker === "string"
      ? body.recovery_marker
      : null,
  });
  const claimed = claim.data as
    | {
      claimed?: boolean;
      state?: string;
      form_bundle_number?: string;
      processing_date?: string;
      charge_ref_number?: string;
    }
    | null;
  if ((claim.error as { code?: string } | null)?.code === "DKT05") {
    return json({ error: "chosen_date" }, 409);
  }
  if (claim.error || !claimed) {
    return json({ error: "submission_unavailable" }, 503);
  }
  if (!claimed.claimed) {
    if (claimed.state === "accepted_for_other_figures") {
      // HMRC took an earlier version of this return; its receipt is not this
      // one's and nothing is filed or posted from here.
      return json({ error: "accepted_for_other_figures" }, 409);
    }
    if (claimed.state === "accepted" && claimed.form_bundle_number) {
      const kept = {
        formBundleNumber: claimed.form_bundle_number,
        processingDate: claimed.processing_date ?? "",
        chargeRefNumber: claimed.charge_ref_number || null,
      };
      return await fileHere(kept)
        ? json({ status: "filed", channel: "hmrc_mtd", receipt: kept })
        : json({ error: "accepted_not_recorded", receipt: kept }, 500);
    }
    return claimed.state === "unconfirmed"
      ? json({ error: "unconfirmed" }, 409)
      : json({ error: "in_flight" }, 409);
  }

  let sentToHmrc = false;
  try {
    const obligations = await openObligations(
      deps.fetcher ?? fetch,
      p.api,
      p.vrn,
      p.token,
      p.fraud,
      c.period_start,
      c.period_end,
    );
    if (!obligations.ok) {
      // Nothing was posted: a failed read is not an unconfirmed return.
      return obligations.reason === "unreachable"
        ? json({ error: "unreachable", code: obligations.code }, 502)
        : failed(obligations);
    }
    const open = obligationFor(
      obligations.obligations,
      c.period_start,
      c.period_end,
    );
    if (!open) return json({ error: "no_open_obligation" }, 422);
    let result;
    try {
      sentToHmrc = true;
      result = await submitReturn(
        deps.fetcher ?? fetch,
        p.api,
        p.vrn,
        p.token,
        p.fraud,
        open.periodKey,
        boxes,
      );
    } catch (e) {
      sentToHmrc = false;
      if (e instanceof HmrcInputError) {
        return json({ error: "invalid_return", field: e.field }, 422);
      }
      throw e;
    }
    if (!result.ok) {
      // A refusal means HMRC did not take it, except "already submitted",
      // whose receipt we do not hold: that one stays unconfirmed.
      sentToHmrc = result.reason === "unreachable" ||
        result.reason === "already_submitted";
      return failed(result);
    }
    // HMRC has the return. Keep the receipt FIRST, then file it here; a
    // failed local write leaves the receipt kept and the next attempt files it.
    const kept = await deps.service().rpc("record_hmrc_acceptance", {
      p_declaration_id: c.declaration_id,
      p_holder: holder,
      p_form_bundle: result.receipt.formBundleNumber,
      p_processing_date: result.receipt.processingDate,
      p_charge_ref: result.receipt.chargeRefNumber ?? "",
    });
    // Only a KEPT receipt ends the attempt as accepted. If keeping it failed
    // the row stays unconfirmed (HMRC has the return, we may hold no receipt)
    // and the receipt goes back in the answer.
    sentToHmrc = Boolean(kept.error);
    if (kept.error || !await fileHere(result.receipt)) {
      logLine("error", FN, "hmrc_accepted_not_filed");
      return json(
        { error: "accepted_not_recorded", receipt: result.receipt },
        500,
      );
    }
    return json({
      status: "filed",
      channel: "hmrc_mtd",
      receipt: result.receipt,
    });
  } finally {
    // Ends an attempt that did not reach acceptance: nothing sent deletes the
    // claim, an unknown outcome keeps it `unconfirmed`. (After acceptance the
    // row is `accepted` and this changes nothing.)
    await deps.service().rpc("release_hmrc_submission", {
      p_declaration_id: c.declaration_id,
      p_holder: holder,
      p_sent: sentToHmrc,
    });
  }
}

export async function hmrcValidateHeaders(
  deps: Deps,
  request: Request,
  authorization: string,
  body: Record<string, unknown>,
): Promise<Response> {
  const p = await prepare(deps, request, authorization, body, false);
  if ("response" in p) return p.response;
  const r = await validateHeaders(
    deps.fetcher ?? fetch,
    p.api,
    p.token,
    p.fraud,
  );
  return r.ok ? json({ code: r.code, errors: r.errors }) : failed(r);
}
