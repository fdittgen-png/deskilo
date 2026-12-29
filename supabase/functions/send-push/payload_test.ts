// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2559 C2 -- XPRIV-payload: what a push shows and carries. The records it
// is about hold an amount, a message, a contact and a token (sentinels);
// none of them reaches the visible text or the data of any message FCM is
// asked to deliver. The text is generic per kind in the recipient's own
// language; the data is the qualified reference (installation, workspace,
// record kind and id) and nothing else. The required notification is still
// delivered.
import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  buildMessage,
  cachedAccessToken,
  handle,
  notificationText,
  recipientLocale,
  referenceData,
  resetTokenCacheForTests,
  GENERIC_KIND,
  SUPPORTED_LOCALES,
} from "./index.ts";

const SENTINELS = [
  "SENTINEL-AMOUNT-4242",
  "SENTINEL-MESSAGE-BODY",
  "SENTINEL-CONTACT@example.org",
  "SENTINEL-TOKEN-abc123",
  "Alice Sentinel",
];

type Row = Record<string, unknown>;

/** A read-only stand-in for the service-role client: filters rows by the
 * calls the function makes; deletes answer empty, and so does an rpc whose answers do not stand in the table `rpc:<name>`, each given once. */
function fakeSupabase(tables: Record<string, Row[]>) {
  // deno-lint-ignore no-explicit-any
  const query = (table: string): any => {
    let rows = [...(tables[table] ?? [])];
    let head = false;
    const chain = {
      select: (_cols: string, opts?: { head?: boolean }) => {
        head = opts?.head === true;
        return chain;
      },
      eq: (c: string, v: unknown) => {
        rows = rows.filter((r) => r[c] === v);
        return chain;
      },
      neq: (c: string, v: unknown) => {
        rows = rows.filter((r) => r[c] !== v);
        return chain;
      },
      is: (c: string, v: unknown) => {
        rows = rows.filter((r) => (r[c] ?? null) === v);
        return chain;
      },
      in: (c: string, vs: unknown[]) => {
        rows = rows.filter((r) => vs.includes(r[c]));
        return chain;
      },
      like: (c: string, p: string) => {
        const prefix = p.replace(/%$/, "");
        rows = rows.filter((r) => String(r[c]).startsWith(prefix));
        return chain;
      },
      order: () => chain,
      limit: () => chain,
      range: (from: number, to: number) =>
        Promise.resolve({ data: rows.slice(from, to + 1), error: null }),
      maybeSingle: () =>
        Promise.resolve({ data: rows[0] ?? null, error: null }),
      delete: () => chain,
      then: (resolve: (v: unknown) => unknown) =>
        resolve(
          head
            ? { count: rows.length, error: null }
            : { data: rows, error: null },
        ),
    };
    return chain;
  };
  return {
    from: query,
    rpc: (name: string) => {
      const answers = tables[`rpc:${name}`];
      return Promise.resolve({ data: answers ? answers.shift() ?? null : [], error: null });
    },
  };
}

const INSTALLATION = "11111111-1111-4111-8111-111111111111";
const WORKSPACE = "22222222-2222-4222-8222-222222222222";

function tables(): Record<string, Row[]> {
  return {
    installation_identity: [{ installation_id: INSTALLATION }],
    workspaces: [{
      id: WORKSPACE,
      default_locale: "de",
      name: "Alice Sentinel",
    }],
    members: [
      {
        id: "m-actor",
        workspace_id: WORKSPACE,
        status: "active",
        is_admin: false,
        is_owner: false,
        user_id: "u-actor",
        preferred_locale_override: null,
        email: "SENTINEL-CONTACT@example.org",
      },
      {
        id: "m-fr",
        workspace_id: WORKSPACE,
        status: "active",
        is_admin: true,
        is_owner: false,
        user_id: "u-fr",
        preferred_locale_override: null,
        email: "SENTINEL-CONTACT@example.org",
      },
      {
        id: "m-it",
        workspace_id: WORKSPACE,
        status: "active",
        is_admin: false,
        is_owner: false,
        user_id: "u-it",
        preferred_locale_override: "it",
      },
    ],
    profiles: [
      { id: "u-fr", preferred_locale: "fr", full_name: "Alice Sentinel" },
      { id: "u-it", preferred_locale: "en" },
    ],
    events: [
      {
        id: "ev-1",
        workspace_id: WORKSPACE,
        type: "invoice_reminder",
        action: "sent",
        status: "done",
        actor_member_id: "m-actor",
        subject_member_id: "m-it",
        payload: {
          amount: "SENTINEL-AMOUNT-4242",
          note: "SENTINEL-MESSAGE-BODY",
        },
      },
      {
        id: "ev-2",
        workspace_id: WORKSPACE,
        type: "reservation",
        action: "cancelled",
        status: "done",
        actor_member_id: "m-actor",
        subject_member_id: "m-it",
        payload: { place: "Alice Sentinel's desk" },
      },
    ],
    member_notes: [
      {
        id: "note-1",
        workspace_id: WORKSPACE,
        from_member_id: "m-actor",
        to_member_id: "m-fr",
        conversation_id: null,
        body: "SENTINEL-MESSAGE-BODY SENTINEL-AMOUNT-4242",
      },
      {
        id: "note-2",
        workspace_id: WORKSPACE,
        from_member_id: "m-actor",
        to_member_id: null,
        conversation_id: "conv-1",
        body: "SENTINEL-MESSAGE-BODY",
      },
    ],
    conversation_participants: [
      { conversation_id: "conv-1", member_id: "m-actor", left_at: null },
      { conversation_id: "conv-1", member_id: "m-it", left_at: null },
    ],
    push_endpoints: [
      { member_id: "m-fr", endpoint: "fcm:device-fr" },
      { member_id: "m-it", endpoint: "fcm:device-it" },
      { member_id: "m-actor", endpoint: "fcm:device-actor" },
    ],
  };
}

const SA = {
  client_email: "push@example.iam.gserviceaccount.com",
  private_key: "-----BEGIN PRIVATE KEY-----\nAAAA\n-----END PRIVATE KEY-----",
  project_id: "demo-project",
};

/** Runs the real handler with FCM stubbed; returns every message sent. */
async function run(
  body: Record<string, string>,
  configured = true,
  status = 202,
  rows: Record<string, Row[]> = tables(),
) {
  resetTokenCacheForTests();
  await cachedAccessToken(SA, () => Promise.resolve("oauth-token"));
  Deno.env.set("FCM_SERVICE_ACCOUNT", JSON.stringify(SA));
  if (configured) Deno.env.set("PUSH_SHARED_SECRET", "test-trigger-secret");
  else Deno.env.delete("PUSH_SHARED_SECRET");
  const sent: { message: Record<string, unknown> }[] = [];
  const original = globalThis.fetch;
  globalThis.fetch = ((_url: string, init?: RequestInit) => {
    sent.push(JSON.parse(String(init?.body)));
    return Promise.resolve(Response.json({ name: "ok" }));
  }) as typeof fetch;
  try {
    const res = await handle(
      new Request("http://localhost/send-push", {
        method: "POST",
        headers: configured ? { "x-deskilo-push-secret": "test-trigger-secret" } : {},
        body: JSON.stringify(body),
      }),
      // deno-lint-ignore no-explicit-any
      fakeSupabase(rows) as any,
    );
    assertEquals(res.status, status);
    return { res: status === 202 ? await res.json() : null, sent };
  } finally {
    globalThis.fetch = original;
    Deno.env.delete("FCM_SERVICE_ACCOUNT");
    Deno.env.delete("PUSH_SHARED_SECRET");
  }
}

function only(sent: { message: Record<string, unknown> }[]) {
  assertEquals(sent.length, 1);
  return sent[0].message;
}

function assertNoSentinel(sent: unknown) {
  const raw = JSON.stringify(sent);
  for (const s of SENTINELS) {
    assert(!raw.includes(s), `a delivered message carries ${s}`);
  }
}

const ALLOWED_DATA_KEYS = [
  "inst",
  "kind",
  "ref_id",
  "ref_kind",
  "src",
  "v",
  "ws",
];

Deno.test("a direct message rings its recipient with generic text in their language and a qualified reference", async () => {
  const { res, sent } = await run({ note_id: "note-1" });
  assertEquals(res, { accepted: true });
  const message = only(sent);
  assertEquals(message.notification, {
    title: "DesKilo",
    body: "Vous avez un nouveau message.",
  });
  assertEquals(message.data, {
    v: "1",
    kind: "member_note",
    src: "w",
    inst: INSTALLATION,
    ws: WORKSPACE,
    ref_kind: "note",
    ref_id: "note-1",
  });
  assertNoSentinel(sent);
});

Deno.test("a message of a conversation names the conversation by id, nothing more (#2556)", async () => {
  const { res, sent } = await run({ note_id: "note-2" });
  assertEquals(res, { accepted: true });
  const message = only(sent);
  assertEquals(message.token, "device-it");
  assertEquals(message.data, {
    v: "1",
    kind: "member_note",
    src: "w",
    inst: INSTALLATION,
    ws: WORKSPACE,
    ref_kind: "note",
    ref_id: "note-2",
    conv: "conv-1",
  });
  assertNoSentinel(sent);
});

Deno.test("a payment reminder names no amount; the member's own language override wins", async () => {
  const { res, sent } = await run({ event_id: "ev-1" });
  assertEquals(res, { accepted: true });
  const message = only(sent);
  assertEquals(message.token, "device-it");
  assertEquals(message.notification, {
    title: "DesKilo",
    body: "La attende un promemoria di pagamento.",
  });
  assertEquals((message.data as Record<string, string>).ref_kind, "event");
  assertEquals((message.data as Record<string, string>).ref_id, "ev-1");
  assertNoSentinel(sent);
});

Deno.test("a removed reservation reaches the subject and the admins with the same generic title, never the actor", async () => {
  const { res, sent } = await run({ event_id: "ev-2" });
  assertEquals(res, { accepted: true });
  assertEquals(sent.map((s) => s.message.token).sort(), [
    "device-fr",
    "device-it",
  ]);
  for (const { message } of sent) {
    assertEquals((message.notification as { title: string }).title, "DesKilo");
    assertEquals(Object.keys(message.data as object).sort(), ALLOWED_DATA_KEYS);
    for (const v of Object.values(message.data as Record<string, unknown>)) {
      assertEquals(typeof v, "string");
    }
  }
  assertNoSentinel(sent);
});

Deno.test("a booking the desk changed reaches its holder, with neither the place nor the times", async () => {
  const rows = tables();
  rows.events.push({
    id: "ev-moved",
    workspace_id: WORKSPACE,
    type: "reservation",
    action: "modified",
    status: "applied",
    actor_member_id: "m-actor",
    subject_member_id: "m-it",
    payload: { moved_from: { place: "Alice Sentinel's desk" } },
  });
  const { sent } = await run({ event_id: "ev-moved" }, true, 202, rows);
  const message = only(sent);
  assertEquals((message.notification as { body: string }).body, notificationText("reservation_changed", "it").body);
  assertNoSentinel(sent);
});

Deno.test("a business that has moved tells each member the server names, once, without its name or address", async () => {
  const rows = tables();
  rows["rpc:business_moved_recipients_v1"] = [{ workspace_id: WORKSPACE, members: ["m-it"] }];
  const { sent } = await run({ departure_id: "dep-1" }, true, 202, rows);
  const message = only(sent);
  assertEquals((message.notification as { body: string }).body, notificationText("business_moved", "it").body);
  assertEquals((message.data as Record<string, string>).kind, "business_moved");
  assertEquals(Object.keys(message.data as object).sort(), ALLOWED_DATA_KEYS);
  assertNoSentinel(sent);
  const again = await run({ departure_id: "dep-1" }, true, 202, rows);
  assertEquals(again.sent, []);
  for (const locale of SUPPORTED_LOCALES) {
    assert(notificationText("business_moved", locale).body !== notificationText(GENERIC_KIND, locale).body, locale);
  }
});

Deno.test("a test side says so before every line, in the reader's language", async () => {
  const words = { en: "Test: ", fr: "Test\u{a0}: ", de: "Test: ", es: "Prueba: ", it: "Prova: " } as const;
  for (const [locale, word] of Object.entries(words) as [keyof typeof words, string][]) {
    const live = notificationText("reservation_changed", locale);
    assertEquals(notificationText("reservation_changed", locale, true), {
      title: live.title,
      body: word + live.body,
    });
    assertEquals(notificationText("some_future_kind", locale, true).body.startsWith(word), true);
  }
  // the business itself says which side it is; the live side stays without a word
  for (const [environment, word] of [["dev", "Prova: "], ["prod", ""]]) {
    const rows = tables();
    rows.workspaces[0].environment = environment;
    rows.events.push({
      id: "ev-moved",
      workspace_id: WORKSPACE,
      type: "reservation",
      action: "modified",
      status: "applied",
      actor_member_id: "m-actor",
      subject_member_id: "m-it",
      payload: { moved_from: { place: "Alice Sentinel's desk" } },
    });
    const { sent } = await run({ event_id: "ev-moved" }, true, 202, rows);
    assertEquals(
      (only(sent).notification as { body: string }).body,
      word + notificationText("reservation_changed", "it").body,
    );
  }
});

Deno.test("a member's time that waits rings like any request: no project, no words, no length and no name", async () => {
  const rows = tables();
  Object.assign(rows.events[0], {
    type: "project_time",
    action: "submitted",
    status: "pending",
    payload: { project: "SENTINEL-AMOUNT-4242", description: "SENTINEL-MESSAGE-BODY", day: "2026-05-12", minutes: 95 },
  });
  const { sent } = await run({ event_id: "ev-1" }, true, 202, rows);
  assert(sent.length > 0);
  assertNoSentinel(sent);
  for (const { message } of sent) {
    const { body } = message.notification as { body: string };
    assert(!/project|2026|95/i.test(body), body);
  }
});

Deno.test("an unknown kind still rings, with the generic update line", () => {
  assertEquals(notificationText("some_future_kind", "es"), {
    title: "DesKilo",
    body: "Tiene una novedad.",
  });
  assertEquals(notificationText("pending_request", "de").title, "DesKilo");
});

Deno.test("language: override, then profile, then workspace, then English", () => {
  assertEquals(recipientLocale("it", "fr", "de"), "it");
  assertEquals(recipientLocale(null, "fr-FR", "de"), "fr");
  assertEquals(recipientLocale("", "", "DE"), "de");
  assertEquals(recipientLocale("pt", "", null), "en");
});

Deno.test("an unreadable installation id leaves no reference, never a partial one", () => {
  assertEquals(referenceData("member_note", null), {
    v: "1",
    kind: "member_note",
  });
  const built = buildMessage({
    token: "t",
    kind: "member_note",
    locale: "en",
    reference: null,
  });
  assertEquals(Object.keys(built.message).sort(), [
    "data",
    "notification",
    "token",
  ]);
});

Deno.test("#5193 an owner with two decisions about other members: the push sets no icon number", async () => {
  const rows = tables();
  const decision = (id: string) => ({
    id,
    workspace_id: WORKSPACE,
    type: "reservation",
    action: "created",
    status: "pending",
    actor_member_id: "m-it",
    subject_member_id: "m-it",
    payload: {},
  });
  rows.events.push(decision("ev-decide-1"), decision("ev-decide-2"));
  const { sent } = await run({ note_id: "note-1" }, true, 202, rows);
  const message = only(sent);
  assertEquals(
    Object.keys(message).sort(),
    ["data", "notification", "token"],
    "the app writes the inbox's number; a push leaves it as it is",
  );
});

Deno.test("without the shared secret, a caller without the service credential sends nothing", async () => {
  const { sent } = await run({ note_id: "note-1" }, false, 401);
  assertEquals(sent.length, 0);
});
