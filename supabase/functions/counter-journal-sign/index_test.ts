// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 -- the till journal's signer against a fake database that keeps 1072's and 1187's rules (pgTAP 673 and 779
// prove those on the real one): a business gets one key, the first stored when two runs provision at once, each entry
// is signed once under the key that made its signature, and the signature verifies with the public key alone, as the
// app's verifier (till_journal_signature.dart) checks it.
import { assertEquals } from "jsr:@std/assert@1";
import {
  b64,
  handle,
  JOURNAL_SECRET_HEADER,
  newKeyPair,
  signHash,
  unb64,
} from "./index.ts";

const SECRET = "journal-secret-for-tests";
const SERVICE = "service-credential-for-tests";
type Row = Record<string, unknown>;

function database(
  entries: Array<{ id: string; ws: string; hash: string }>,
  opts: {
    refuseKey?: string;
    raceKey?: string;
    refuseSign?: Set<string>;
    refuseMark?: boolean;
  } = {},
) {
  // the entries that could not be signed, in the order they were tried: they come after those that wait
  const tried: string[] = [];
  const signatures = new Map<string, { signature: string; keyId: string }>();
  const keys = new Map<
    string,
    { keyId: string; publicKey: string; privateKey: string }
  >();
  // a workspace whose first read misses a key another run is storing at that moment
  const missed = new Set<string>();
  const rpc = async (fn: string, args: Row) => {
    const ws = String(args.p_workspace_id ?? "");
    if (fn === "counter_journal_unsigned_v1") {
      const skip = (args.p_skip ?? []) as string[];
      const waiting = entries
        .filter((e) => !signatures.has(e.id) && !skip.includes(e.ws))
        .sort((a, b) => tried.indexOf(a.id) - tried.indexOf(b.id))
        .slice(0, Number(args.p_limit));
      return {
        data: waiting.map((e) => ({
          entry_id: e.id,
          workspace_id: e.ws,
          hash: e.hash,
        })),
        error: null,
      };
    }
    if (fn === "counter_journal_signing_key_v1") {
      if (ws === opts.raceKey && !missed.has(ws)) {
        missed.add(ws);
        // the other run stores its key between this read and this run's store
        const other = await newKeyPair(crypto.subtle);
        keys.set(ws, { keyId: "first", ...other });
        return { data: null, error: null };
      }
      const k = keys.get(ws);
      return {
        data: k ? { key_id: k.keyId, private_key: k.privateKey } : null,
        error: null,
      };
    }
    if (fn === "counter_journal_key_store_v1") {
      if (ws === opts.refuseKey) {
        return { data: null, error: { message: "refused" } };
      }
      // the first key stays: a second provisioning is answered with it
      const kept = keys.get(ws);
      if (kept && !args.p_rotate) return { data: kept.keyId, error: null };
      const keyId = crypto.randomUUID();
      keys.set(ws, {
        keyId,
        publicKey: String(args.p_public_key),
        privateKey: String(args.p_private_key),
      });
      return { data: keyId, error: null };
    }
    if (fn === "counter_journal_sign_v1") {
      const id = String(args.p_entry_id);
      const entry = entries.find((e) => e.id === id)!;
      const active = keys.get(entry.ws)?.keyId;
      if (opts.refuseSign?.has(id)) {
        return { data: null, error: { message: "refused" } };
      }
      if (args.p_key_id && args.p_key_id !== active) {
        return { data: null, error: { message: "key_replaced" } };
      }
      if (!signatures.has(id)) {
        signatures.set(id, {
          signature: String(args.p_signature),
          keyId: String(active),
        });
      }
      return { data: null, error: null };
    }
    if (fn === "counter_journal_tried_v1" && !opts.refuseMark) {
      tried.push(String(args.p_entry_id));
      return { data: null, error: null };
    }
    return { data: null, error: { message: `unknown ${fn}` } };
  };
  return { db: { rpc }, signatures, keys, tried };
}

const deps = (db: ReturnType<typeof database>["db"]) => ({
  service: () => db,
  env: (n: string) =>
    ({
      COUNTER_JOURNAL_SECRET: SECRET,
      SUPABASE_SERVICE_ROLE_KEY: SERVICE,
    } as Record<string, string>)[n],
  now: () => 0,
  crypto: crypto.subtle,
});

const post = (headers: Record<string, string>) =>
  new Request("http://x/counter-journal-sign", { method: "POST", headers });

async function verifies(
  publicKey: string,
  hash: string,
  signature: string,
): Promise<boolean> {
  const key = await crypto.subtle.importKey(
    "raw",
    unb64(publicKey),
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"],
  );
  return crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    unb64(signature),
    new TextEncoder().encode(hash),
  );
}

Deno.test("each entry is signed once with its business's key, and verifies with the public key", async () => {
  const h = (n: number) => String(n).repeat(64).slice(0, 64);
  const fake = database([{ id: "e1", ws: "A", hash: h(1) }, {
    id: "e2",
    ws: "A",
    hash: h(2),
  }, { id: "e3", ws: "B", hash: h(3) }]);
  let calls = 0;
  const d = { ...deps(fake.db), now: () => (calls++ < 5 ? 0 : 1e9) };
  const res = await handle(post({ [JOURNAL_SECRET_HEADER]: SECRET }), d);
  assertEquals(res.status, 200);
  assertEquals(fake.signatures.size, 3);
  assertEquals(fake.keys.size, 2);
  for (
    const [id, ws, hash] of [["e1", "A", h(1)], ["e2", "A", h(2)], [
      "e3",
      "B",
      h(3),
    ]]
  ) {
    assertEquals(
      await verifies(
        fake.keys.get(ws)!.publicKey,
        hash,
        fake.signatures.get(id)!.signature,
      ),
      true,
    );
    assertEquals(unb64(fake.signatures.get(id)!.signature).length, 64);
  }
  assertEquals(unb64(fake.keys.get("A")!.publicKey).length, 65);
});

Deno.test("a business whose key is not stored is skipped and named; the others are signed", async () => {
  const fake = database([{ id: "e1", ws: "A", hash: "a".repeat(64) }, {
    id: "e2",
    ws: "B",
    hash: "b".repeat(64),
  }], { refuseKey: "A" });
  let calls = 0;
  const res = await handle(post({ [JOURNAL_SECRET_HEADER]: SECRET }), {
    ...deps(fake.db),
    now: () => (calls++ < 5 ? 0 : 1e9),
  });
  assertEquals((await res.json()).failed, ["A"]);
  assertEquals([...fake.signatures.keys()], ["e2"]);
});

Deno.test("a business that cannot be signed for never holds the others back, even when it fills a page", async () => {
  const many = Array.from(
    { length: 450 },
    (_, i) => ({ id: `a${i}`, ws: "A", hash: "a".repeat(64) }),
  );
  const fake = database(
    [...many, { id: "b1", ws: "B", hash: "b".repeat(64) }],
    { refuseKey: "A" },
  );
  let calls = 0;
  const res = await handle(post({ [JOURNAL_SECRET_HEADER]: SECRET }), {
    ...deps(fake.db),
    now: () => (calls++ < 10 ? 0 : 1e9),
  });
  assertEquals((await res.json()).failed, ["A"]);
  assertEquals([...fake.signatures.keys()], ["b1"]);
});

/** One run of the signer that has time for [reads] batches: what it answered. */
async function run(
  fake: ReturnType<typeof database>,
  reads = 5,
): Promise<{ signed: number; failed: string[] }> {
  let calls = 0;
  const res = await handle(post({ [JOURNAL_SECRET_HEADER]: SECRET }), {
    ...deps(fake.db),
    now: () => (calls++ <= reads ? 0 : 1e9),
  });
  assertEquals(res.status, 200);
  return await res.json();
}

/** 201 entries of business A, the first 200 of which cannot be signed, and one of B behind them. */
const stuck = () => ({
  entries: [
    ...Array.from(
      { length: 201 },
      (_, i) => ({ id: `a${i + 1}`, ws: "A", hash: "a".repeat(64) }),
    ),
    { id: "b1", ws: "B", hash: "b".repeat(64) },
  ],
  refused: new Set(Array.from({ length: 200 }, (_, i) => `a${i + 1}`)),
});

Deno.test("an entry that cannot be signed is marked, and the next run signs the one behind it", async () => {
  const { entries, refused } = stuck();
  const fake = database(entries, { refuseSign: refused });
  const first = await run(fake);
  assertEquals([first.signed, first.failed], [1, ["A"]]);
  assertEquals([...fake.signatures.keys()], ["b1"]);
  assertEquals(fake.tried, [...refused]);
  const second = await run(fake);
  assertEquals([second.signed, second.failed], [1, ["A"]]);
  assertEquals([...fake.signatures.keys()], ["b1", "a201"]);
  refused.clear();
  assertEquals((await run(fake)).signed, 200);
});

Deno.test("a mark that fails stops nothing: the run goes on as before there were marks", async () => {
  const { entries, refused } = stuck();
  const fake = database(entries, { refuseSign: refused, refuseMark: true });
  for (const signed of [1, 0]) {
    const out = await run(fake);
    assertEquals([out.signed, out.failed], [signed, ["A"]]);
  }
  assertEquals([...fake.signatures.keys()], ["b1"]);
});

Deno.test("a business without a key is no failure of its entries: none is marked", async () => {
  const fake = database([{ id: "a1", ws: "A", hash: "a".repeat(64) }, {
    id: "b1",
    ws: "B",
    hash: "b".repeat(64),
  }], { refuseKey: "A" });
  assertEquals((await run(fake)).failed, ["A"]);
  assertEquals(fake.tried, []);
  assertEquals([...fake.signatures.keys()], ["b1"]);
});

Deno.test("a stored key that cannot sign fails its business alone: the others are signed, nothing is marked", async () => {
  const fake = database([
    { id: "a1", ws: "A", hash: "a".repeat(64) },
    { id: "a2", ws: "A", hash: "a".repeat(64) },
    { id: "b1", ws: "B", hash: "b".repeat(64) },
  ]);
  fake.keys.set("A", { publicKey: "x", privateKey: "bm8ga2V5", keyId: "k-A" });
  const out = await run(fake);
  assertEquals([out.signed, out.failed], [1, ["A"]]);
  assertEquals([...fake.signatures.keys()], ["b1"]);
  assertEquals(fake.tried, []);
});

Deno.test("two runs provisioning at once sign with the key stored first", async () => {
  const fake = database([{ id: "e1", ws: "A", hash: "d".repeat(64) }], {
    raceKey: "A",
  });
  let calls = 0;
  const res = await handle(post({ [JOURNAL_SECRET_HEADER]: SECRET }), {
    ...deps(fake.db),
    now: () => (calls++ < 5 ? 0 : 1e9),
  });
  assertEquals((await res.json()).failed, []);
  const kept = fake.keys.get("A")!;
  assertEquals(kept.keyId, "first");
  const signed = fake.signatures.get("e1")!;
  assertEquals(signed.keyId, "first");
  assertEquals(
    await verifies(kept.publicKey, "d".repeat(64), signed.signature),
    true,
  );
});

Deno.test("a signature made with a key replaced meanwhile is not recorded; the next run signs it", async () => {
  const fake = database([{ id: "e1", ws: "A", hash: "e".repeat(64) }, {
    id: "e2",
    ws: "A",
    hash: "f".repeat(64),
  }]);
  const first = await newKeyPair(crypto.subtle);
  fake.keys.set("A", { keyId: "old", ...first });
  // the key is replaced after this run read it
  const rpc = fake.db.rpc;
  let replaced = false;
  const db = {
    rpc: async (fn: string, args: Row) => {
      const out = await rpc(fn, args);
      if (fn === "counter_journal_signing_key_v1" && !replaced) {
        replaced = true;
        const next = await newKeyPair(crypto.subtle);
        fake.keys.set("A", { keyId: "new", ...next });
      }
      return out;
    },
  };
  let calls = 0;
  const res = await handle(post({ [JOURNAL_SECRET_HEADER]: SECRET }), {
    ...deps(db),
    now: () => (calls++ < 5 ? 0 : 1e9),
  });
  assertEquals((await res.json()).failed, ["A"]);
  assertEquals(fake.signatures.size, 0);
  calls = 0;
  await handle(post({ [JOURNAL_SECRET_HEADER]: SECRET }), {
    ...deps(fake.db),
    now: () => (calls++ < 5 ? 0 : 1e9),
  });
  assertEquals(fake.signatures.get("e1")!.keyId, "new");
  assertEquals(
    await verifies(
      fake.keys.get("A")!.publicKey,
      "e".repeat(64),
      fake.signatures.get("e1")!.signature,
    ),
    true,
  );
});

Deno.test("only the job's secret or the service credential may sign", async () => {
  const fake = database([]);
  assertEquals((await handle(post({}), deps(fake.db))).status, 401);
  assertEquals(
    (await handle(post({ [JOURNAL_SECRET_HEADER]: "wrong" }), deps(fake.db)))
      .status,
    401,
  );
  assertEquals(
    (await handle(post({ authorization: `Bearer ${SERVICE}` }), deps(fake.db)))
      .status,
    200,
  );
});

Deno.test("a signature is base64 of r and s, as the app reads it", async () => {
  const pair = await crypto.subtle.generateKey(
    { name: "ECDSA", namedCurve: "P-256" },
    true,
    ["sign", "verify"],
  ) as CryptoKeyPair;
  const pkcs8 = b64(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  const sig = await signHash(crypto.subtle, pkcs8, "c".repeat(64));
  assertEquals(sig.length, 88);
  assertEquals(sig.endsWith("=="), true);
});
