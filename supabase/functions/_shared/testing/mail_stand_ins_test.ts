// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The stand-ins of the table of cases for the three mail senders: a database
// and a provider that write down how they were asked, and a comparison whose
// failure names the case and never shows an address, a key or a letter.
//
// It holds no test itself. Its name ends as a test's does because every file of
// `_shared` that does not is part of what each function is delivered with.
import { scrub } from "../log.ts";
import { guard } from "../serve.ts";
import {
  type Answered,
  ATTEMPT,
  type Document,
  LETTER,
  type StandInDb,
} from "./mail_documents_test.ts";

/** The caller's token, the provider's key and the request id of every case. */
export const SESSION = "Bearer table-session";
export const PROVIDER_KEY = "table-provider-key";
export const REQUEST_ID = "table-request";

/** The one address of the provider; any other is a call to the outside. */
const PROVIDER = "https://api.resend.com/emails";

/** What a case hands the stand-ins; what is left out goes well. */
export type Script = {
  /** The requests, one after the other; by default the body of the app once. */
  requests?: (d: Document) => Request[];
  /** The requests go out at once, and the first waits for the second. */
  together?: boolean;
  /** What opening the attempt answers, call by call; the last one repeats. */
  begin?: Answered[];
  /** What the database answers for the sender and its key. */
  key?: Answered;
  /** What recording the outcome answers; a function may throw. */
  finish?: () => Promise<Answered>;
  /** What the provider answers. */
  provider?: () => Promise<Response>;
  /** The subject the provider is given; by default the one of the letter. */
  subject?: string;
};

/** Everything a case leaves behind. */
export type Seen = {
  answers: { status: number; body: string; headers: Headers }[];
  /** How often the provider was asked. */
  provider: number;
  /** What in a request to the provider was not as it should be, by its name. */
  wrong: string[];
  /** The database functions called, by whom and with what. */
  calls: string[];
  /** The lines written to the log, of every level. */
  log: string[];
};

/** The attempt as the database opens it. */
export const attempt = (more: Record<string, unknown> = {}): Answered => ({
  data: {
    id: ATTEMPT,
    state: "pending",
    recipient: "customer@alpha.test",
    opened: true,
    sendable: true,
    ...more,
  },
  error: null,
});

/** A refusal of the database. */
export const refusal = (code: string, message: string): Answered => ({
  data: null,
  error: { code, message },
});

/** A request as the app sends it. */
export const post = (
  d: Document,
  body: BodyInit = JSON.stringify(d.body),
  headers: Record<string, string> = { Authorization: SESSION },
) =>
  new Request(`http://localhost/${d.name}`, {
    method: "POST",
    headers: { ...headers, "x-request-id": REQUEST_ID },
    body,
  });

/** One database call as the table writes it down. */
export const call = (
  as: string,
  fn: string,
  args: Record<string, unknown>,
) => `${as}:${fn} ${JSON.stringify(args)}`;

/** The provider's part of a request, by name, as it should be. */
function expectedOrder(d: Document, subject: string): Record<string, string> {
  return {
    method: "POST",
    authorization: `Bearer ${PROVIDER_KEY}`,
    type: "application/json",
    idempotency: `${d.idempotency}/${ATTEMPT.replace(/-/g, "")}`,
    body: JSON.stringify({
      from: "The Space <office@space.test>",
      to: ["customer@alpha.test"],
      subject,
      text: LETTER.text,
      attachments: [{ filename: LETTER.file_name, content: LETTER.pdf_base64 }],
    }),
  };
}

/** Runs [script] through the handler of [d], as a request to the function. */
export async function run(d: Document, script: Script): Promise<Seen> {
  const seen: Seen = { answers: [], provider: 0, wrong: [], calls: [], log: [] };
  let begun = 0;
  const both = Promise.withResolvers<void>();
  const db = (as: string): StandInDb => ({
    rpc: async (fn, args) => {
      seen.calls.push(call(as, fn, args));
      if (fn === d.begin) {
        const answers = script.begin ?? [attempt()];
        const mine = answers[Math.min(begun++, answers.length - 1)];
        if (begun === 2) both.resolve();
        if (script.together) await both.promise;
        return mine;
      }
      if (fn === d.key) {
        return script.key ?? {
          data: {
            api_key: PROVIDER_KEY,
            sender_email: "office@space.test",
            sender_name: " The Space ",
          },
          error: null,
        };
      }
      if (fn !== d.finish) seen.wrong.push(`the database function ${fn}`);
      if (script.finish) return await script.finish();
      const { p_attempt_id, p_outcome, p_reason } = args;
      return {
        data: { id: p_attempt_id, state: p_outcome, reason: p_reason },
        error: null,
      };
    },
  });
  const serve = guard(d.name, (req) =>
    d.handle(req, {
      caller: (authorization) =>
        db(authorization === SESSION ? "caller" : "another caller"),
      service: () => db("service"),
    }));
  const outside = globalThis.fetch;
  const levels = ["debug", "info", "log", "warn", "error"] as const;
  const written = levels.map((level) => console[level]);
  globalThis.fetch = (input, init) => {
    if (String(input) !== PROVIDER) {
      seen.wrong.push("the address called");
      return Promise.reject(new TypeError("no call leaves a test"));
    }
    seen.provider++;
    const headers = new Headers(init?.headers);
    const given: Record<string, string> = {
      method: init?.method ?? "",
      authorization: headers.get("Authorization") ?? "",
      type: headers.get("Content-Type") ?? "",
      idempotency: headers.get("Idempotency-Key") ?? "",
      body: String(init?.body),
    };
    const wanted = expectedOrder(d, script.subject ?? LETTER.subject);
    for (const part of Object.keys(wanted)) {
      if (given[part] !== wanted[part]) seen.wrong.push(`the provider's ${part}`);
    }
    return (script.provider ?? (() => Promise.resolve(Response.json({ id: "re_1" }))))();
  };
  for (const level of levels) {
    console[level] = (...line: unknown[]) => {
      seen.log.push(line.map(String).join(" "));
    };
  }
  try {
    const requests = (script.requests ?? ((of) => [post(of)]))(d);
    const responses: Response[] = [];
    if (script.together) {
      responses.push(...await Promise.all(requests.map(serve)));
    } else {
      for (const request of requests) responses.push(await serve(request));
    }
    for (const response of responses) {
      seen.answers.push({
        status: response.status,
        body: await response.text(),
        headers: response.headers,
      });
    }
  } finally {
    globalThis.fetch = outside;
    levels.forEach((level, i) => console[level] = written[i]);
  }
  return seen;
}

/** What no log line and no failure may show, wherever it stands. */
export const KEPT_OUT = [
  SESSION.replace("Bearer ", ""),
  PROVIDER_KEY,
  "customer@alpha.test",
  "office@space.test",
  LETTER.subject,
  LETTER.text,
  LETTER.pdf_base64,
];

/** [text] fit for a failure: bounded, and nothing of [KEPT_OUT] in it. */
export function shown(text: string): string {
  let out = text;
  for (const part of KEPT_OUT) out = out.replaceAll(part, "[left out]");
  return scrub(out).slice(0, 1200);
}

/** Fails, naming [what], when [got] is not [wanted] to the letter. */
export function same(what: string, got: unknown, wanted: unknown): void {
  const [a, b] = [JSON.stringify(got), JSON.stringify(wanted)];
  if (a !== b) {
    throw new Error(`${what}\n  got:    ${shown(a)}\n  wanted: ${shown(b)}`);
  }
}
