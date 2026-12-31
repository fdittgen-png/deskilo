// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business needs so that a message of Stripe can be read: the signing
// secret, which proves the message, and the key, which asks Stripe about it.

type Row = Record<string, unknown>;
type Env = (name: string) => string | undefined;

/** The signing secret and the key a business uses that stored [stored]: a part
 * it did not store is the installation's own. Empty where there is none. */
export const accessOf = (stored: Row | null, env: Env): { secret: string; key: string } => ({
  secret: String(stored?.webhook_secret ?? env("STRIPE_WEBHOOK_SECRET") ?? ""),
  key: String(stored?.secret_key ?? env("STRIPE_SECRET_KEY") ?? ""),
});

/** Whether a message that no secret signed may still be for a business here: one
 * of [businesses] has no signing secret, or nobody stored one and the
 * installation has none. */
export const secretMissing = (businesses: Array<{ config: Row | null }>, env: Env): boolean =>
  (businesses.length ? businesses.map((b) => b.config) : [null]).some((stored) => !accessOf(stored, env).secret);
