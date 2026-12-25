// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the functions that speak to an e-invoicing platform share: the shapes,
// the address joined, the JSON read, bytes as base64, and the short-lived
// token of OAuth 2.0 client credentials. Each takes its `fetch` as a
// parameter, so a test answers for the platform. A function is deployed with
// its own folder and _shared only: what two of them need stands here.

/** A connection's fields by name, secrets resolved. */
export type Config = Record<string, string>;
export type Fetch = typeof fetch;

/** [bytes] in base64, without line breaks. */
export function toBase64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}

/** Joins a configured base URL and a path without doubling the slash. */
export const join = (base: string, path: string): string =>
  `${base.replace(/\/+$/, "")}/${path.replace(/^\/+/, "")}`;

/** Parses JSON when there is some; an empty or non-JSON body is `{}`. */
export function parseJson(text: string): Record<string, unknown> {
  try {
    const value = JSON.parse(text);
    return value && typeof value === "object"
      ? value as Record<string, unknown>
      : {};
  } catch {
    // handled: text that is no JSON is read as an empty answer, which each caller refuses for what it lacks
    return {};
  }
}

/** OAuth 2.0 client credentials: one short-lived token per use. */
export async function clientCredentialsToken(
  cfg: Config,
  fetchImpl: Fetch,
): Promise<string | Response> {
  const body = new URLSearchParams({
    grant_type: "client_credentials",
    client_id: cfg.client_id,
    client_secret: cfg.client_secret,
  });
  if (cfg.scope) body.set("scope", cfg.scope);
  const res = await fetchImpl(cfg.token_url, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body,
  });
  if (!res.ok) return res;
  const token = parseJson(await res.text()).access_token;
  return typeof token === "string" ? token : res;
}
