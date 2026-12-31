// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 -- a session notice's push: each kind has its own generic line in
// every language (never the fallback, never a time or a place); a session
// delivery is answered with what its push reached, which the database
// reconciles (sent, unknown, retryable, the devices tried); an unknown
// delivery and one with no device answer alike; a failure before any device
// was tried answers 503, worth another attempt. The events path keeps its
// one opaque accepted answer.
import { assert, assertEquals, assertNotEquals } from "jsr:@std/assert@1";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.121.0";
import {
  deliveryCounts,
  GENERIC_KIND,
  handle,
  notificationText,
  SESSION_KINDS,
  SUPPORTED_LOCALES,
} from "./index.ts";

const secret = "test-trigger-secret";

function request(body: Record<string, unknown>) {
  return new Request("https://example.test/send-push", {
    method: "POST",
    headers: { "x-deskilo-push-secret": secret },
    body: JSON.stringify(body),
  });
}

/// The handler reads only `from(table)`: a fake that answers it, typed as the client the handler takes.
function fakeClient(from: (table: string) => unknown): SupabaseClient {
  return { from } as unknown as SupabaseClient;
}

Deno.test("every session kind has its own line in every language", () => {
  for (const locale of SUPPORTED_LOCALES) {
    const generic = notificationText(GENERIC_KIND, locale).body;
    const lines = new Set<string>();
    for (const kind of SESSION_KINDS) {
      const { title, body } = notificationText(kind, locale);
      assertEquals(title, "DesKilo");
      assertNotEquals(body, generic, `${kind} in ${locale}`);
      assert(!/\d/.test(body), `${kind} in ${locale} names no time`);
      lines.add(body);
    }
    assertEquals(
      lines.size,
      SESSION_KINDS.size,
      `${locale}: one line per kind`,
    );
  }
});

Deno.test("the counts the database reconciles", () => {
  assertEquals(deliveryCounts([]), {
    devices: 0,
    sent: 0,
    unknown: 0,
    retryable: 0,
    rejected: 0,
  });
  assertEquals(
    deliveryCounts([
      "sent",
      "unknown",
      "retryable",
      "rejected",
      "unregistered",
    ]),
    { devices: 5, sent: 1, unknown: 1, retryable: 1, rejected: 2 },
  );
});

Deno.test("a session delivery is answered with its counts, an unknown one like no device", async () => {
  Deno.env.set("PUSH_SHARED_SECRET", secret);
  Deno.env.set(
    "FCM_SERVICE_ACCOUNT",
    JSON.stringify({ project_id: "fixture" }),
  );
  try {
    const chain = {
      select: () => chain,
      eq: () => chain,
      maybeSingle: () => Promise.resolve({ data: null }),
    };
    const client = fakeClient(() => chain);
    const response = await handle(
      request({ session_delivery_id: "unknown-delivery" }),
      client,
    );
    assertEquals(response.status, 200);
    assertEquals(await response.json(), {
      devices: 0,
      sent: 0,
      unknown: 0,
      retryable: 0,
      rejected: 0,
    });
  } finally {
    Deno.env.delete("FCM_SERVICE_ACCOUNT");
    Deno.env.delete("PUSH_SHARED_SECRET");
  }
});

Deno.test("a session delivery of a person with no device reaches none", async () => {
  Deno.env.set("PUSH_SHARED_SECRET", secret);
  Deno.env.set(
    "FCM_SERVICE_ACCOUNT",
    JSON.stringify({ project_id: "fixture" }),
  );
  try {
    const delivery = {
      id: "d1",
      workspace_id: "w1",
      member_id: "m1",
      kind: "session_reminder",
      channel: "push",
      event_id: "e1",
    };
    const tables: string[] = [];
    const chain = (table: string) => {
      const c = {
        select: () => c,
        eq: () => c,
        in: () => c,
        like: () => c,
        order: () => c,
        range: () => Promise.resolve({ data: [], error: null }),
        maybeSingle: () =>
          Promise.resolve({
            data: table === "session_notice_deliveries" ? delivery : null,
          }),
      };
      return c;
    };
    const client = fakeClient((t: string) => {
      tables.push(t);
      return chain(t);
    });
    const response = await handle(
      request({ session_delivery_id: "d1" }),
      client,
    );
    assertEquals(response.status, 200);
    assertEquals((await response.json()).devices, 0);
    assertEquals(tables, ["session_notice_deliveries", "push_endpoints"]);
  } finally {
    Deno.env.delete("FCM_SERVICE_ACCOUNT");
    Deno.env.delete("PUSH_SHARED_SECRET");
  }
});

Deno.test("a session delivery whose read fails is worth another attempt; an event keeps its opaque answer", async () => {
  Deno.env.set("PUSH_SHARED_SECRET", secret);
  Deno.env.set(
    "FCM_SERVICE_ACCOUNT",
    JSON.stringify({ project_id: "fixture" }),
  );
  try {
    const chain = {
      select: () => chain,
      eq: () => chain,
      maybeSingle: () => {
        throw new Error("fixture read refused");
      },
    };
    const client = fakeClient(() => chain);
    const session = await handle(
      request({ session_delivery_id: "d1" }),
      client,
    );
    assertEquals(session.status, 503);
    await session.body?.cancel();
    const event = await handle(request({ event_id: "e1" }), client);
    assertEquals(event.status, 202);
    assertEquals(await event.json(), { accepted: true });
  } finally {
    Deno.env.delete("FCM_SERVICE_ACCOUNT");
    Deno.env.delete("PUSH_SHARED_SECRET");
  }
});
