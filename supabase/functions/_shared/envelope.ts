// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the functions that take a signed message of another server share: the headers of the envelope and the raw bytes, both
// handed to the database as they came. The database checks the signature; nothing is decided here.

/** The headers of the envelope; every other header stays in the function. */
export const ENVELOPE_HEADERS = [
  "x-deskilo-protocol",
  "x-deskilo-purpose",
  "x-deskilo-source",
  "x-deskilo-target",
  "x-deskilo-event",
  "x-deskilo-timestamp",
  "x-deskilo-digest",
  "x-deskilo-key",
  "x-deskilo-signature",
] as const;

/** The envelope of [req], by header name. */
export function envelopeOf(req: Request): Record<string, string> {
  const envelope: Record<string, string> = {};
  for (const name of ENVELOPE_HEADERS) {
    const value = req.headers.get(name);
    if (value !== null) envelope[name] = value;
  }
  return envelope;
}

/** The function's own path, which is what the sender signed, wherever the gateway mounts it. */
export function signedPath(req: Request): string {
  return "/" + new URL(req.url).pathname.split("/").filter((s) => s !== "").pop();
}

/** [bytes] in base64, byte for byte. */
export function base64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}
