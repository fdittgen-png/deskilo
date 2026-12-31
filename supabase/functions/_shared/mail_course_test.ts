// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One table of cases over the three functions that e-mail a document: an
// invoice, a reminder, a purchase order. For each case: the status, the whole
// body of the answer, how often the provider was asked, which database
// functions were called with what, and what the log says. The requests go
// through the handler as they would arrive; the database and the provider are
// stand-ins, and the network is closed to every test of this file.
import {
  ATTEMPT,
  type Document,
  DOCUMENTS,
  LETTER,
  OTHER_ATTEMPT,
} from "./testing/mail_documents_test.ts";
import {
  attempt,
  call,
  KEPT_OUT,
  post,
  PROVIDER_KEY,
  refusal,
  REQUEST_ID,
  run,
  same,
  type Script,
} from "./testing/mail_stand_ins_test.ts";

/** What a case leaves: the answers, the provider's count, the calls, the log. */
type Expected = {
  answers: [status: number, body: string][];
  provider: number;
  calls: string[];
  log?: string[];
};

/** One line of the table: what the stand-ins answer, and what comes of it. */
type Case = Script & { name: string; expected: (d: Document) => Expected };

/** The opening of the attempt, with the caller's own token. */
const begin = (d: Document, id = ATTEMPT) =>
  call("caller", d.begin, { ...d.beginArgs, p_attempt_id: id });

/** The three calls of a send that came to an outcome. */
const recorded = (d: Document, outcome: string, provider = "", reason = "") => [
  begin(d),
  call("service", d.key, { p_workspace_id: d.body.workspace_id }),
  call("service", d.finish, {
    p_attempt_id: ATTEMPT,
    p_outcome: outcome,
    p_provider_id: provider,
    p_reason: reason,
  }),
];

/** The answer to a send whose outcome was recorded. */
const outcome = (state: string, reason = ""): [number, string] => [
  200,
  `{"id":"${ATTEMPT}","state":"${state}","reason":"${reason}"}`,
];

/** A send the provider or the letter refused, recorded with its reason. */
const refused = (reason: string, provider: number) => (d: Document) => ({
  answers: [outcome("refused", reason)],
  provider,
  calls: recorded(d, "refused", "", reason),
});

/** A send nobody can confirm: asked once, recorded, never asked again. */
const unconfirmed = (d: Document) => ({
  answers: [outcome("unconfirmed", "no confirmed answer")],
  provider: 1,
  calls: recorded(d, "unconfirmed", "", "no confirmed answer"),
});

/** A request refused before the database hears of it. */
const unheard = (status: number, body: string, log?: string[]) => () => ({
  answers: [[status, body] as [number, string]],
  provider: 0,
  calls: [],
  log,
});

/** A refusal of the database when the attempt is opened. */
const notOpened = (status: number, body: string) => (d: Document) => ({
  answers: [[status, body] as [number, string]],
  provider: 0,
  calls: [begin(d)],
});

/** The log line of a failure nobody caught, with [message]. */
const failed = (d: Document, message: string) =>
  `{"error":{"type":"Error","message":"${message}"},"level":"error","fn":"${d.name}","code":"internal_error","request_id":"${REQUEST_ID}"}`;

/** The answer to a failure nobody caught. */
const FAILED: [number, string] = [
  500,
  `{"error":"internal_error","request_id":"${REQUEST_ID}"}`,
];

/** The answer when the outcome is known and could not be written down. */
const NOT_RECORDED: [number, string] = [
  502,
  '{"error":"the outcome could not be recorded","state":"pending"}',
];

/** The log line of an outcome that could not be written down. */
const notRecorded = (d: Document) =>
  `{"level":"error","fn":"${d.name}","code":"outcome_not_recorded"}`;

/** A body with [change] in it, posted. */
const changed = (d: Document, change: Record<string, unknown>) =>
  post(d, JSON.stringify({ ...d.body, ...change }));

/** A provider that answers [status] with [body]. */
const provider = (status: number, body = "{}") => () =>
  Promise.resolve(new Response(body, { status }));

const CASES: Case[] = [
  // The provider's answer.
  {
    name: "accepted",
    expected: (d) => ({
      answers: [outcome("accepted")],
      provider: 1,
      calls: recorded(d, "accepted", "re_1"),
    }),
  },
  {
    name: "accepted from the test side, whose subject says so",
    begin: [attempt({ recipient_replaced: true })],
    subject: `[Test] ${LETTER.subject}`,
    expected: (d) => ({
      answers: [outcome("accepted")],
      provider: 1,
      calls: recorded(d, "accepted", "re_1"),
    }),
  },
  {
    name: "refused by the provider",
    provider: provider(422),
    expected: refused("provider_422", 1),
  },
  {
    name: "no answer from the provider",
    provider: () => Promise.reject(new DOMException("timed out", "TimeoutError")),
    expected: unconfirmed,
  },
  { name: "a fault of the provider", provider: provider(500), expected: unconfirmed },
  {
    name: "a key the provider is still working on",
    provider: provider(409),
    expected: unconfirmed,
  },
  {
    name: "a receipt that cannot be read",
    provider: provider(200, "<html>"),
    expected: unconfirmed,
  },
  {
    name: "a receipt that names no e-mail",
    provider: provider(200),
    expected: unconfirmed,
  },

  // The attempt.
  {
    name: "the same attempt twice: the second is answered, not sent",
    requests: (d) => [post(d), post(d)],
    begin: [attempt(), attempt({ state: "accepted", opened: false, sendable: false })],
    expected: (d) => ({
      answers: [
        outcome("accepted"),
        [
          200,
          `{"id":"${ATTEMPT}","state":"accepted","recipient":"customer@alpha.test","opened":false,"sendable":false}`,
        ],
      ],
      provider: 1,
      calls: [...recorded(d, "accepted", "re_1"), begin(d)],
    }),
  },
  {
    name: "an attempt that stayed unconfirmed: answered as it is, not sent",
    begin: [attempt({ state: "unconfirmed", opened: false, sendable: false })],
    expected: (d) => ({
      answers: [[
        200,
        `{"id":"${ATTEMPT}","state":"unconfirmed","recipient":"customer@alpha.test","opened":false,"sendable":false}`,
      ]],
      provider: 0,
      calls: [begin(d)],
    }),
  },
  {
    name: "an old attempt nobody decided",
    begin: [attempt({ opened: false, sendable: false })],
    expected: (d) => notOpened(409, `{"error":"${d.undecided}","code":"55000"}`)(d),
  },
  {
    name: "an earlier attempt still open, said by the database",
    begin: [refusal("55000", "an earlier e-mail has no confirmed outcome")],
    expected: notOpened(409, '{"error":"refused","code":"55000"}'),
  },
  {
    name: "an attempt the database does not describe",
    begin: [{ data: null, error: null }],
    expected: notOpened(500, '{"error":"no attempt"}'),
  },
  {
    name: "two calls that meet in the database: one is sent, one is told",
    together: true,
    requests: (d) => [post(d), changed(d, { attempt_id: OTHER_ATTEMPT })],
    begin: [attempt(), refusal("40001", "could not serialize access")],
    expected: (d) => ({
      answers: [
        outcome("accepted"),
        [d.met, '{"error":"refused","code":"40001"}'],
      ],
      provider: 1,
      calls: [begin(d), begin(d, OTHER_ATTEMPT), ...recorded(d, "accepted", "re_1").slice(1)],
    }),
  },

  // The right.
  {
    name: "no right",
    begin: [refusal("42501", "not allowed")],
    expected: notOpened(403, '{"error":"refused","code":"42501"}'),
  },
  {
    name: "a record the database refuses",
    begin: [refusal("22023", "unknown record")],
    expected: notOpened(400, '{"error":"refused","code":"22023"}'),
  },
  {
    name: "a refusal the app has words for",
    begin: [refusal("DK001", "words of the house")],
    expected: notOpened(400, '{"error":"words of the house","code":"DK001"}'),
  },
  {
    name: "no session",
    requests: (d) => [post(d, undefined, {})],
    expected: unheard(401, '{"error":"not signed in"}'),
  },
  {
    name: "a token issued to an assistant",
    requests: (d) => [
      post(d, undefined, {
        Authorization: `Bearer x.${btoa('{"client_id":"assistant"}')}.y`,
      }),
    ],
    expected: unheard(403, '{"error":"delegated_token_refused"}'),
  },

  // The body.
  {
    name: "a body that is no JSON",
    requests: (d) => [post(d, "{not json")],
    expected: unheard(400, '{"error":"invalid body"}'),
  },
  {
    name: "a body that is no document",
    requests: (d) => [post(d, "null")],
    expected: unheard(400, '{"error":"invalid body"}'),
  },
  {
    name: "a body that breaks off",
    requests: (d) => [
      post(
        d,
        new ReadableStream({
          pull: (controller) => controller.error(new Error("broken off")),
        }),
      ),
    ],
    expected: (d) => ({ ...unheard(...FAILED)(), log: [failed(d, "broken off")] }),
  },
  {
    name: "a body over the limit",
    requests: (d) => [changed(d, { pdf_base64: "JVBERi0" + "A".repeat(8_100_000) })],
    expected: unheard(400, '{"error":"body too large"}'),
  },
  {
    name: "an attachment over what the provider takes",
    requests: (d) => [changed(d, { pdf_base64: "JVBERi0" + "A".repeat(7_999_997) })],
    expected: refused("invalid_order_mail", 0),
  },

  // The key.
  {
    name: "no key on the server",
    key: { data: null, error: null },
    expected: refused("mail_not_configured", 0),
  },
  {
    name: "a key without its sender",
    key: { data: { api_key: PROVIDER_KEY }, error: null },
    expected: refused("mail_not_configured", 0),
  },
  {
    name: "a key that cannot be read",
    key: refusal("XX000", "vault closed"),
    expected: refused("mail_not_configured", 0),
  },

  // The record.
  {
    name: "accepted by the provider, and the recording fails",
    finish: () => Promise.resolve(refusal("57014", "statement timeout")),
    expected: (d) => ({
      answers: [NOT_RECORDED],
      provider: 1,
      calls: recorded(d, "accepted", "re_1"),
      log: [notRecorded(d)],
    }),
  },
  {
    name: "accepted by the provider, and the database is gone",
    finish: () => Promise.reject(new Error("connection closed")),
    expected: (d) => ({
      answers: [FAILED],
      provider: 1,
      calls: recorded(d, "accepted", "re_1"),
      log: [failed(d, "connection closed")],
    }),
  },
  {
    // The provider is asked again under the same key, and drops the repeat.
    name: "a recording that failed, and the app asks again at once",
    requests: (d) => [post(d), post(d)],
    begin: [attempt(), attempt({ opened: false })],
    finish: () => Promise.resolve(refusal("57014", "statement timeout")),
    expected: (d) => ({
      answers: [NOT_RECORDED, NOT_RECORDED],
      provider: 2,
      calls: [...recorded(d, "accepted", "re_1"), ...recorded(d, "accepted", "re_1")],
      log: [notRecorded(d), notRecorded(d)],
    }),
  },
];

/** Runs one line of the table for [d] and compares all it leaves. */
async function holds(d: Document, c: Case): Promise<void> {
  const seen = await run(d, c);
  const wanted = c.expected(d);
  const at = `${d.name}, ${c.name}`;
  same(`${at}: what went out`, seen.wrong, []);
  same(`${at}: the answers`, seen.answers.map((a) => [a.status, a.body]), wanted.answers);
  same(`${at}: how often the provider was asked`, seen.provider, wanted.provider);
  same(`${at}: the database calls`, seen.calls, wanted.calls);
  same(`${at}: the log`, seen.log, wanted.log ?? []);
  for (const { headers } of seen.answers) {
    same(`${at}: the kind of answer`, headers.get("Content-Type"), "application/json");
    same(`${at}: who may read it`, headers.get("Access-Control-Allow-Origin"), "*");
  }
  for (const part of KEPT_OUT) {
    same(`${at}: a private part in the log`, seen.log.some((l) => l.includes(part)), false);
  }
}

/** A test that cannot reach the network, whatever the run was allowed. */
const closed = (name: string, fn: () => Promise<void>) =>
  Deno.test({ name, permissions: { net: false }, fn });

for (const d of DOCUMENTS) {
  for (const c of CASES) closed(`${d.name}: ${c.name}`, () => holds(d, c));

  for (const [change, words] of d.misread) {
    closed(`${d.name}: ${words}, for ${Object.keys(change).join(" and ")}`, () =>
      holds(d, {
        name: words,
        requests: (of) => [changed(of, change)],
        expected: unheard(400, `{"error":"${words}"}`),
      }));
  }

  closed(`${d.name}: the browser's question is answered, nothing starts`, async () => {
    const seen = await run(d, {
      requests: () => [new Request("http://localhost/", { method: "OPTIONS" })],
    });
    same("the answer", seen.answers.map((a) => [a.status, a.body]), [[200, "ok"]]);
    same("the calls", [seen.calls, seen.provider, seen.log], [[], 0, []]);
  });
}

/** What [fn] fails with, or nothing. */
async function failureOf(fn: () => unknown): Promise<string> {
  try {
    await fn();
  } catch (error) {
    return error instanceof Error ? error.message : String(error);
  }
  return "";
}

closed("a call to an address outside fails its case", async () => {
  const stray: Document = {
    ...DOCUMENTS[0],
    handle: async (req, deps) => {
      await fetch("https://mail.example/").catch(() => null);
      return await DOCUMENTS[0].handle(req, deps);
    },
  };
  const failure = await failureOf(() => holds(stray, CASES[0]));
  same("the failure", failure.includes("the address called"), true);
});

closed("a failure names its case and shows nothing private", async () => {
  const failure = await failureOf(() => same("the case", KEPT_OUT, []));
  same("the case is named", failure.startsWith("the case"), true);
  same("nothing private", KEPT_OUT.filter((part) => failure.includes(part)), []);
});
