// SPDX-License-Identifier: AGPL-3.0-or-later
//
// base64url without padding (RFC 7515) and the question whether a value is a plain object: used by me-api and by maintenance.

export const base64url = (bytes: ArrayBuffer | Uint8Array): string =>
  btoa(Array.from(new Uint8Array(bytes), (b) => String.fromCharCode(b)).join("")).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
/** Reads base64 and base64url; throws when it is neither. */
export const unbase64 = (s: string) => Uint8Array.from(atob(s.replaceAll("-", "+").replaceAll("_", "/")), (c) => c.charCodeAt(0));
export const isObject = (v: unknown): v is Record<string, unknown> => v !== null && typeof v === "object" && !Array.isArray(v);
