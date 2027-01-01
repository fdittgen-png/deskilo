// SPDX-License-Identifier: AGPL-3.0-or-later
//
// counter-journal-sign (#4371) -- the French till journal's signer. The database chains each entry (sha256, in the
// same transaction as the sale); this function signs each entry's hash with ECDSA P-256 / SHA-256 and the business's
// private key, so anyone holding the business's public key checks a kept archive without us.
//
// Who may call it: the database job, with the shared secret from Vault in `x-deskilo-journal-secret`
// (COUNTER_JOURNAL_SECRET here), or the exact service credential. Nothing else; a delegated token is refused first.
//
// One run reads what waits for a signature (counter_journal_unsigned_v1), oldest first, until none waits or the run's
// budget is spent. A business without a key gets one first: the pair is made here, the private key goes to Vault and
// the public key to its row (counter_journal_key_store_v1). Two runs provisioning at once store one key: the database
// keeps the first, so the key is read back (counter_journal_signing_key_v1, its id with its private key) before signing.
// A signature names the key it was made with and is written once (counter_journal_sign_v1); one made with a key
// replaced meanwhile is refused and signed again on the next run; a second run over the same entry changes nothing.
// An entry that could not be signed is marked (counter_journal_tried_v1): its next turn comes after those that wait. No
// signature depends on an earlier one, so a later entry may be signed first. A business without a usable key marks none.
import { createClient } from "npm:@supabase/supabase-js@2.121.0";
import { env as readEnv, KEYS } from "../_shared/config.ts";
import { refuseDelegated } from "../_shared/delegated.ts";
import { describeError, logLine } from "../_shared/log.ts";
import { ok, refuse } from "../_shared/respond.ts";
import { sameSecret } from "../_shared/same_secret.ts";
import { type Began, guardJob, notScheduled } from "../_shared/serve.ts";

const FN = "counter-journal-sign";

export const JOURNAL_SECRET_HEADER = "x-deskilo-journal-secret";
/** Entries read per batch. */
export const BATCH = 200; // not-mirrored: the signer's own page size
/** No batch is read once a run has lasted this long. */
export const RUN_BUDGET_MS = 50_000;

type Row = Record<string, unknown>;

export type Db = {
  rpc: (
    fn: string,
    args: Row,
  ) => PromiseLike<{ data: unknown; error: unknown }>;
};

export type Deps = {
  service: () => Db;
  env: (name: string) => string | undefined;
  now: () => number;
  crypto: SubtleCrypto;
};

const defaultDeps: Deps = {
  service: () =>
    createClient(
      readEnv(KEYS.supabaseUrl)!,
      readEnv(KEYS.supabaseServiceRoleKey)!,
    ) as unknown as Db,
  env: readEnv,
  now: () => Date.now(),
  crypto: crypto.subtle,
};

const ALGO = { name: "ECDSA", namedCurve: "P-256" } as const;
const SIGN = { name: "ECDSA", hash: "SHA-256" } as const;

export const b64 = (bytes: ArrayBuffer): string =>
  btoa(String.fromCharCode(...new Uint8Array(bytes)));
export const unb64 = (text: string): Uint8Array<ArrayBuffer> =>
  Uint8Array.from(atob(text), (c) => c.charCodeAt(0));

/** The database job's secret, or the exact service credential. */
export function maySign(
  req: Request,
  secret: string | undefined,
  serviceKey: string | undefined,
): boolean {
  const sent = req.headers.get(JOURNAL_SECRET_HEADER);
  if (secret && sent && sameSecret(sent, secret)) return true;
  const bearer = (req.headers.get("authorization") ?? "").match(
    /^Bearer\s+(.+)$/i,
  )?.[1];
  return !!(serviceKey && bearer && sameSecret(bearer, serviceKey));
}

/** A new key pair: the public key as WebCrypto's raw point, the private key as PKCS#8, both base64. */
export async function newKeyPair(
  subtle: SubtleCrypto,
): Promise<{ publicKey: string; privateKey: string }> {
  const pair = await subtle.generateKey(ALGO, true, [
    "sign",
    "verify",
  ]) as CryptoKeyPair;
  return {
    publicKey: b64(await subtle.exportKey("raw", pair.publicKey)),
    privateKey: b64(await subtle.exportKey("pkcs8", pair.privateKey)),
  };
}

/** The signature of an entry's hash: base64 of r‖s (64 bytes). */
export async function signHash(
  subtle: SubtleCrypto,
  privateKey: string,
  hash: string,
): Promise<string> {
  const key = await subtle.importKey("pkcs8", unb64(privateKey), ALGO, false, [
    "sign",
  ]);
  return b64(await subtle.sign(SIGN, key, new TextEncoder().encode(hash)));
}

type Waiting = { entry_id: string; workspace_id: string; hash: string };

/** The key a business signs with: its id and its private key, read together. */
export type SigningKey = { keyId: string; privateKey: string };

function signingKey(data: unknown): SigningKey | null {
  const row = data as Row | null;
  const keyId = row?.key_id;
  const privateKey = row?.private_key;
  return typeof keyId === "string" && typeof privateKey === "string" &&
      privateKey !== ""
    ? { keyId, privateKey }
    : null;
}

/** The business's signing key, made and stored first when it has none; the stored one when another run stored first. */
async function keyOf(
  db: Db,
  subtle: SubtleCrypto,
  workspace: string,
): Promise<SigningKey | null> {
  const read = () =>
    db.rpc("counter_journal_signing_key_v1", { p_workspace_id: workspace });
  const got = await read();
  if (got.error) return null;
  const known = signingKey(got.data);
  if (known) return known;
  const pair = await newKeyPair(subtle);
  const stored = await db.rpc("counter_journal_key_store_v1", {
    p_workspace_id: workspace,
    p_public_key: pair.publicKey,
    p_private_key: pair.privateKey,
  });
  if (stored.error) return null;
  const again = await read();
  return again.error ? null : signingKey(again.data);
}

/** Marks an entry that could not be signed. A mark that fails is logged and stops nothing: the entry keeps its place. */
async function markTried(db: Db, entry: Waiting): Promise<void> {
  const marked = await db.rpc("counter_journal_tried_v1", {
    p_entry_id: entry.entry_id,
  });
  if (marked.error) {
    logLine("error", FN, "mark_failed", {
      workspace: entry.workspace_id,
      error: describeError(marked.error),
    });
  }
}

/** One run: signs what waits, batch by batch, and answers how many it signed and for which businesses it could not. */
export async function handle(
  req: Request,
  deps: Deps = defaultDeps,
  began: Began = notScheduled,
): Promise<Response> {
  if (req.method !== "POST") return refuse("method_not_allowed", 405);
  const delegated = refuseDelegated(req);
  if (delegated) return delegated;
  if (
    !maySign(
      req,
      deps.env("COUNTER_JOURNAL_SECRET"),
      deps.env("SUPABASE_SERVICE_ROLE_KEY"),
    )
  ) {
    return refuse("not allowed", 401);
  }
  const requestId = began("deskilo-counter-journal-sign");
  const db = deps.service();
  const started = deps.now();
  const keys = new Map<string, SigningKey | null>();
  let signed = 0;
  const failed = new Set<string>();
  while (deps.now() - started < RUN_BUDGET_MS) {
    const waiting = await db.rpc("counter_journal_unsigned_v1", {
      p_limit: BATCH,
      p_skip: [...failed],
    });
    if (waiting.error) {
      logLine("error", FN, "read_failed", {
        error: describeError(waiting.error),
      }, requestId);
      return refuse("read_failed", 500, undefined, { signed });
    }
    // the database leaves out the businesses this run could not sign for: one never holds the others back
    const batch = (waiting.data ?? []) as Waiting[];
    if (batch.length === 0) break;
    for (const w of batch) {
      if (!keys.has(w.workspace_id)) {
        keys.set(w.workspace_id, await keyOf(db, deps.crypto, w.workspace_id));
      }
      const key = keys.get(w.workspace_id);
      if (!key) {
        failed.add(w.workspace_id);
        logLine("error", FN, "no_key", { workspace: w.workspace_id });
        continue;
      }
      let signature: string;
      try {
        signature = await signHash(deps.crypto, key.privateKey, w.hash);
      } catch (e) {
        // the key is unusable, not the entry: the business is left out as one without a key is, and the others are signed
        keys.set(w.workspace_id, null);
        failed.add(w.workspace_id);
        logLine("error", FN, "key_unusable", {
          workspace: w.workspace_id,
          error: describeError(e),
        });
        continue;
      }
      const done = await db.rpc("counter_journal_sign_v1", {
        p_entry_id: w.entry_id,
        p_signature: signature,
        p_key_id: key.keyId,
      });
      if (done.error) {
        failed.add(w.workspace_id);
        logLine("error", FN, "sign_failed", {
          workspace: w.workspace_id,
          error: describeError(done.error),
        });
        await markTried(db, w);
        continue;
      }
      signed++;
    }
  }
  return ok({ signed, failed: [...failed] });
}

/** The function as it is served: whatever [handle] throws is the envelope (#4412). */
export const serve = (deps: Deps = defaultDeps) =>
  guardJob(FN, deps.service, (req, began) => handle(req, deps, began));

if (import.meta.main) Deno.serve(serve());
