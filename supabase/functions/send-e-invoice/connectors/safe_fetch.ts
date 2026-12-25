// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The checked fetch lives in _shared/safe_fetch.ts, which every function that
// calls a provider's address can reach; here is what only the sending knows:
// which words of an outcome the client may read.

export * from "../../_shared/safe_fetch.ts";

/** What the client may read of an outcome (#3090): the provider's own words
 * stay in the server log and the transmission row, never in the answer. */
export function clientDetail(
  status: "accepted" | "rejected" | "failed" | string,
  detail: string,
): string {
  if (status === "accepted") return "";
  if (
    detail === "destination_not_allowed" || detail === "redirect_refused" ||
    // #3932 -- fixed keys of the certificate channel, never its material
    detail === "certificate_unreadable" || detail === "mtls_unavailable"
  ) {
    return detail;
  }
  return status === "rejected" ? "provider_rejected" : "provider_unreachable";
}
