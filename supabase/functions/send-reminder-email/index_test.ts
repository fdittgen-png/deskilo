// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3673 — the reminder e-mail's fencing: the database decides who may send
// before anything leaves; the key is read only with the service role; the
// outcome is always recorded; an attempt that already has an outcome is
// never sent again; a timeout is recorded as unconfirmed; the letter's
// language is required, never chosen here; a delegated token and a
// malformed body are refused before any call.
import { assertEquals } from "jsr:@std/assert@1";
import { guard } from "../_shared/serve.ts";
import { bodyLimitCases } from "../_shared/testing/body_limit_cases.ts";
import { type Db, handle, MAX_BODY_BYTES, parseSendRequest } from "./index.ts";
import type { OrderMailResult, SendOrder } from "../_shared/resend.ts";

const ids = {
  workspace_id: "00000000-0000-4000-8000-000000000001",
  invoice_id: "00000000-0000-4000-8000-000000000002",
  attempt_id: "00000000-0000-4000-8000-000000000003",
};
const body = {
  ...ids,
  level: 2,
  language: "fr",
  subject: "Relance 2 — facture F-2026-0001",
  text: "Veuillez trouver la relance ci-jointe.",
  pdf_base64: "JVBERi0xLjQ=",
  file_name: "relance-2-F-2026-0001.pdf",
};
// Not a real credential: a value the fake key read hands back.
const fixtureValue = "fixture-value-3673";

type Call = {
  fn: string;
  args: Record<string, unknown>;
  as: "caller" | "service";
};

function harness(opts: {
  begin?: { data: unknown; error: unknown };
  config?: { data: unknown; error: unknown };
  finish?: { data: unknown; error: unknown };
  result?: OrderMailResult;
}) {
  const calls: Call[] = [];
  const sent: SendOrder[] = [];
  const db = (as: "caller" | "service"): Db => ({
    rpc: (fn, args) => {
      calls.push({ fn, args, as });
      if (fn === "begin_reminder_email_v1") {
        return Promise.resolve(
          opts.begin ?? {
            data: {
              id: ids.attempt_id,
              state: "pending",
              recipient: "member@alpha.test",
              opened: true,
              sendable: true,
            },
            error: null,
          },
        );
      }
      if (fn === "business_mail_key_resolved") {
        return Promise.resolve(
          opts.config ?? {
            data: {
              api_key: fixtureValue,
              sender_email: "billing@space.test",
              sender_name: "The Space",
            },
            error: null,
          },
        );
      }
      return Promise.resolve(
        opts.finish ?? {
          data: {
            id: ids.attempt_id,
            state: (args as { p_outcome?: string }).p_outcome,
          },
          error: null,
        },
      );
    },
  });
  const deps = {
    caller: () => db("caller"),
    service: () => db("service"),
    send: (o: SendOrder) => {
      sent.push(o);
      return Promise.resolve(
        opts.result ??
          { kind: "accepted", providerId: "re_1" } as OrderMailResult,
      );
    },
  };
  return { calls, sent, deps };
}

const post = (
  b: unknown,
  headers: Record<string, string> = { Authorization: "Bearer user" },
) =>
  new Request("http://localhost/send-reminder-email", {
    method: "POST",
    headers,
    body: JSON.stringify(b),
  });

Deno.test("an accepted send: decided as the caller, keyed as the service, recorded", async () => {
  const h = harness({});
  const res = await handle(post(body), h.deps);
  assertEquals(res.status, 200);
  assertEquals(h.calls.map((c) => `${c.as}:${c.fn}`), [
    "caller:begin_reminder_email_v1",
    "service:business_mail_key_resolved",
    "service:finish_reminder_email",
  ]);
  assertEquals(h.calls[0].args.p_level, 2);
  assertEquals(h.calls[0].args.p_language, "fr");
  assertEquals(h.sent.length, 1);
  assertEquals(h.sent[0].recipient, "member@alpha.test");
  assertEquals(h.sent[0].subject, body.subject);
  assertEquals(h.sent[0].kind, "payment-reminder");
  assertEquals(h.sent[0].attemptId, "00000000000040008000000000000003");
  assertEquals(h.calls[2].args.p_outcome, "accepted");
  assertEquals(h.calls[2].args.p_provider_id, "re_1");
  // The key never reaches the answer.
  assertEquals((await res.text()).includes(fixtureValue), false);
});

Deno.test("a provider refusal is recorded as refused with its reason", async () => {
  const h = harness({ result: { kind: "refused", reason: "provider_422" } });
  await handle(post(body), h.deps);
  assertEquals(h.calls.at(-1)?.args.p_outcome, "refused");
  assertEquals(h.calls.at(-1)?.args.p_reason, "provider_422");
});

Deno.test("a timeout is recorded as unconfirmed and not retried", async () => {
  const h = harness({ result: { kind: "unconfirmed" } });
  const res = await handle(post(body), h.deps);
  assertEquals(res.status, 200);
  assertEquals(h.sent.length, 1);
  assertEquals(h.calls.at(-1)?.args.p_outcome, "unconfirmed");
});

Deno.test("a refusal by the database sends nothing and reads no key", async () => {
  for (
    const [code, status] of [
      ["42501", 403],
      ["55000", 409],
      ["40001", 409],
      ["22023", 400],
    ] as const
  ) {
    const h = harness({
      begin: { data: null, error: { code, message: "refused" } },
    });
    const res = await handle(post(body), h.deps);
    assertEquals(res.status, status);
    assertEquals(h.sent.length, 0);
    assertEquals(h.calls.some((c) => c.as === "service"), false);
  }
});

Deno.test("a replayed attempt with an outcome is answered, never sent again", async () => {
  const h = harness({
    begin: {
      data: {
        id: ids.attempt_id,
        state: "accepted",
        recipient: "member@alpha.test",
      },
      error: null,
    },
  });
  const res = await handle(post(body), h.deps);
  assertEquals(res.status, 200);
  assertEquals(h.sent.length, 0);
  assertEquals(h.calls.length, 1);
});

Deno.test("an old pending replay is never sent again: a person decides it", async () => {
  const h = harness({
    begin: {
      data: {
        id: ids.attempt_id,
        state: "pending",
        recipient: "member@alpha.test",
        opened: false,
        sendable: false,
      },
      error: null,
    },
  });
  const res = await handle(post(body), h.deps);
  assertEquals(res.status, 409);
  assertEquals(h.sent.length, 0);
  assertEquals(h.calls.length, 1);
});

Deno.test("a young pending replay is sent under the same idempotency key", async () => {
  const h = harness({
    begin: {
      data: {
        id: ids.attempt_id,
        state: "pending",
        recipient: "member@alpha.test",
        opened: false,
        sendable: true,
      },
      error: null,
    },
  });
  await handle(post(body), h.deps);
  assertEquals(h.sent.length, 1);
  assertEquals(h.sent[0].attemptId, "00000000000040008000000000000003");
});

Deno.test("an unconfigured sender records a refusal without calling the provider", async () => {
  const h = harness({ config: { data: null, error: null } });
  await handle(post(body), h.deps);
  assertEquals(h.sent.length, 0);
  assertEquals(h.calls.at(-1)?.args.p_outcome, "refused");
  assertEquals(h.calls.at(-1)?.args.p_reason, "mail_not_configured");
});

Deno.test("an outcome that could not be recorded says so", async () => {
  const h = harness({ finish: { data: null, error: { message: "down" } } });
  const res = await handle(post(body), h.deps);
  assertEquals(res.status, 502);
});

Deno.test("a malformed body, no language or no session is refused before any call", async () => {
  const h = harness({});
  assertEquals(
    (await handle(post({ ...body, invoice_id: "x" }), h.deps)).status,
    400,
  );
  assertEquals(
    (await handle(post({ ...body, subject: "a\nBcc: b" }), h.deps)).status,
    400,
  );
  assertEquals(
    (await handle(post({ ...body, language: "" }), h.deps)).status,
    400,
  );
  assertEquals(
    (await handle(post({ ...body, language: "pt" }), h.deps)).status,
    400,
  );
  assertEquals((await handle(post(body, {}), h.deps)).status, 401);
  assertEquals(h.calls.length, 0);
  assertEquals("error" in parseSendRequest({ ...body, level: 0 }), true);
});

Deno.test("a delegated token is refused before any call", async () => {
  const claims = btoa(JSON.stringify({ client_id: "assistant" })).replace(
    /=+$/,
    "",
  );
  const h = harness({});
  const res = await handle(
    post(body, { Authorization: `Bearer x.${claims}.y` }),
    h.deps,
  );
  assertEquals(res.status, 403);
  assertEquals(h.calls.length, 0);
});

// #4412 -- an uncaught error is the envelope: a code and the request id, never the error's own words.
Deno.test("#4412 send-reminder-email: a thrown error answers the envelope and no internal message", async () => {
  const saved = console.error;
  console.error = () => {};
  try {
    const answer = await guard("send-reminder-email", (req) =>
      handle(req, {
        caller: () => {
          throw new Error("anon key sb_publishable_xyz rejected");
        },
        service: () => {
          throw new Error("unused");
        },
      }))(
      new Request("http://x", {
        method: "POST",
        body: JSON.stringify(body),
        headers: { Authorization: "Bearer tok", "x-request-id": "r-mail" },
      }),
    );
    assertEquals(answer.status, 500);
    const text = await answer.text();
    assertEquals(JSON.parse(text), { error: "internal_error", request_id: "r-mail" });
    assertEquals(/sb_|anon|rejected/i.test(text), false);
  } finally {
    console.error = saved;
  }
});

// #5160 — the body is read no further than its limit, in bytes.
bodyLimitCases({
  name: "send-reminder-email",
  maxBytes: MAX_BODY_BYTES,
  body,
  field: "text",
  run: async (req) => {
    const h = harness({});
    const res = await handle(req, h.deps);
    return { status: res.status, calls: h.calls.length };
  },
});

Deno.test("from the test side the subject says so, on a repeated call too", async () => {
  for (const opened of [true, false]) {
    const h = harness({
      begin: {
        data: {
          id: ids.attempt_id,
          state: "pending",
          recipient: "me@space.test",
          recipient_replaced: true,
          opened,
          sendable: true,
        },
        error: null,
      },
    });
    assertEquals((await handle(post(body), h.deps)).status, 200);
    assertEquals(h.sent[0].recipient, "me@space.test");
    assertEquals(h.sent[0].subject, `[Test] ${body.subject}`);
  }
  // an answer that does not name the side is one of the live side, or of a server that knows no other
  const live = harness({});
  await handle(post(body), live.deps);
  assertEquals(live.sent[0].subject, body.subject);
});
