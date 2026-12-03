// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 (CS7, slice 2) -- fiskaly SIGN DE, version 2 (API reference 2.2.3), as this function speaks to it: an access
// token from the business's API key and secret, the TSS's admin login to register a till's client, and the
// transaction written by `PUT /tss/{tss_id}/tx/{tx_id}?tx_revision=n` -- started ACTIVE at revision 1, finished
// FINISHED at revision 2 with the receipt to sign. A PUT sent again with the same body changes nothing (the ids are
// ours), and a lost answer is read back with `GET /tss/{tss_id}/tx/{tx_id}`. Every call is bounded in time; an
// answer is `ok`, `refused` (the provider said no, with its error code) or `unreachable` (no answer). No secret is
// ever logged or answered.

export const FISKALY_BASE = "https://kassensichv-middleware.fiskaly.com/api/v2";

/** How long one call may take before it is no answer. */
export const CALL_TIMEOUT_MS = 10_000;

export type Answer<T> =
  | { kind: "ok"; body: T }
  | { kind: "refused"; status: number; code: string }
  | { kind: "unreachable" };

/** A finished transaction as the TSE answers it: what the receipt carries (AEAO zu § 146a Nr. 2.4.4). */
export type FiskalyTx = {
  state: string;
  number?: number;
  time_start?: number;
  time_end?: number;
  latest_revision?: number;
  tss_serial_number?: string;
  client_serial_number?: string;
  qr_code_data?: string;
  signature?: { value?: string; algorithm?: string; counter?: number; public_key?: string };
};

export type Credentials = { api_key: string; api_secret: string; admin_pin: string; tss_id: string };

/** One business's session at fiskaly: its token, and the calls this function makes. */
export class Fiskaly {
  constructor(
    private readonly fetchImpl: typeof fetch,
    private readonly creds: Credentials,
    private readonly base = FISKALY_BASE,
  ) {}

  private token = "";

  private async call<T>(method: string, path: string, body?: unknown): Promise<Answer<T>> {
    let res: Response;
    try {
      res = await this.fetchImpl(`${this.base}${path}`, {
        method,
        headers: {
          "content-type": "application/json",
          ...(this.token ? { authorization: `Bearer ${this.token}` } : {}),
        },
        body: body === undefined ? undefined : JSON.stringify(body),
        signal: AbortSignal.timeout(CALL_TIMEOUT_MS),
      });
    } catch (_) { // handled: no answer (refused connection, timeout) is the TSE out of reach, said by the caller
      return { kind: "unreachable" };
    }
    if (res.status >= 500) {
      await res.body?.cancel();
      return { kind: "unreachable" };
    }
    let parsed: unknown = null;
    try {
      parsed = await res.json();
    } catch (_) { // handled: a body that is not JSON is read as none; the status still decides
      parsed = null;
    }
    if (!res.ok) {
      const code = typeof (parsed as { code?: unknown })?.code === "string" ? (parsed as { code: string }).code : `HTTP_${res.status}`;
      return { kind: "refused", status: res.status, code };
    }
    return { kind: "ok", body: parsed as T };
  }

  /** The access token from the business's API key and secret. */
  async auth(): Promise<Answer<{ access_token: string }>> {
    const a = await this.call<{ access_token: string }>("POST", "/auth", {
      api_key: this.creds.api_key,
      api_secret: this.creds.api_secret,
    });
    if (a.kind === "ok") this.token = a.body.access_token;
    return a;
  }

  /** A till's client, registered under the TSS with the admin PIN: its serial number. */
  async registerClient(clientId: string, serial: string): Promise<Answer<{ serial_number?: string }>> {
    const admin = await this.call("POST", `/tss/${this.creds.tss_id}/admin/auth`, { admin_pin: this.creds.admin_pin });
    if (admin.kind !== "ok") return admin as Answer<{ serial_number?: string }>;
    const client = await this.call<{ serial_number?: string }>(
      "PUT",
      `/tss/${this.creds.tss_id}/client/${clientId}`,
      { serial_number: serial },
    );
    await this.call("POST", `/tss/${this.creds.tss_id}/admin/logout`, {});
    return client;
  }

  /** The transaction written at [revision]: ACTIVE to start, FINISHED with [schema] to sign. */
  putTx(txId: string, revision: number, body: Record<string, unknown>): Promise<Answer<FiskalyTx>> {
    return this.call<FiskalyTx>("PUT", `/tss/${this.creds.tss_id}/tx/${txId}?tx_revision=${revision}`, body);
  }

  /** The transaction as the TSE holds it: how a lost answer is read back. */
  getTx(txId: string): Promise<Answer<FiskalyTx>> {
    return this.call<FiskalyTx>("GET", `/tss/${this.creds.tss_id}/tx/${txId}`);
  }
}

/** What the database records of a finished transaction (counter_tse_record_v1's answer). */
export function signedAnswer(tx: FiskalyTx): Record<string, unknown> {
  return {
    number: tx.number,
    time_start: tx.time_start,
    time_end: tx.time_end,
    signature: {
      value: tx.signature?.value,
      algorithm: tx.signature?.algorithm,
      counter: tx.signature?.counter,
      public_key: tx.signature?.public_key,
    },
    tss_serial_number: tx.tss_serial_number,
    client_serial_number: tx.client_serial_number,
    qr_code_data: tx.qr_code_data,
  };
}

/** Whether [tx] is signed: finished, with its number, end and signature. */
export function isSigned(tx: FiskalyTx): boolean {
  return tx.state === "FINISHED" && typeof tx.number === "number" && typeof tx.time_end === "number" &&
    typeof tx.signature?.value === "string";
}
