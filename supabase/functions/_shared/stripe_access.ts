// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business needs so that a message of Stripe about money that moved can
// be read: the signing secret, which proves the message, and the key, which asks
// Stripe about it. A secret and a key count together, from one source: both
// stored by the business, or both the installation's own. Half an access is a
// missing access.

type Row = Record<string, unknown>;
type Env = (name: string) => string | undefined;

/** A signing secret and a key from one source; a part that is missing is empty. */
export type Access = { secret: string; key: string };

/** What a business stored itself, as [stored]. */
export const ownAccess = (stored: Row | null): Access => ({
  secret: String(stored?.webhook_secret ?? ""),
  key: String(stored?.secret_key ?? ""),
});

/** The installation's own access. */
export const installationAccess = (env: Env): Access => ({
  secret: env("STRIPE_WEBHOOK_SECRET") ?? "",
  key: env("STRIPE_SECRET_KEY") ?? "",
});

/** Whether a business that stored [stored] has an access of its own, be it half
 * a one. One that stored nothing uses the installation's as a whole. */
export function storesAccess(stored: Row | null): boolean {
  const { secret, key } = ownAccess(stored);
  return !!secret || !!key;
}

/** The access a business uses that stored [stored]. */
export const accessOf = (stored: Row | null, env: Env): Access => storesAccess(stored) ? ownAccess(stored) : installationAccess(env);

/** Whether a message that no secret signed may still be for a business here: one
 * of [businesses] has no signing secret, or nobody stored one and the
 * installation has none. */
export const secretMissing = (businesses: Array<{ config: Row | null }>, env: Env): boolean =>
  (businesses.length ? businesses.map((b) => b.config) : [null]).some((stored) => !accessOf(stored, env).secret);
