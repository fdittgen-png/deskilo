// SPDX-License-Identifier: AGPL-3.0-or-later
//
// FCM fanout (#426): the 0084 events trigger POSTs {event_id} here; this
// function loads the event ITSELF with the service role and computes the
// recipients — the caller is never trusted with recipients or content, so
// only an authenticated database trigger or service caller may deliver. UnifiedPush
// endpoints are still POSTed directly from the trigger; this function
// handles the fcm:<token> rows, which need an OAuth2-signed FCM v1 call
// pg_net cannot make.
//
// Secrets: FCM_SERVICE_ACCOUNT — the Firebase service-account JSON
// (docs/guides/push-setup.md). Absent -> the function no-ops politely so
// the trigger never fails.

import { env as readEnv, KEYS } from "../_shared/config.ts";
import { mayTriggerPush } from "./push_caller.ts";
import { refuseDelegated } from "../_shared/delegated.ts";
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.121.0";
import { logLine } from "../_shared/log.ts";

// Built on first use (not at import), so the helpers can be tested.
let client: SupabaseClient | null = null;
const db = (): SupabaseClient =>
  client ??= createClient(
    readEnv(KEYS.supabaseUrl)!,
    readEnv(KEYS.supabaseServiceRoleKey)!,
  );

// #2559 C2 -- what a notification SHOWS: the app's name and a generic line
// per kind, in the recipient's own language. Never a name, an amount, a
// time, a place or a message's words (the 0012 privacy doctrine): the same
// text is what a locked screen, a watch or a notification log keeps.
export const SUPPORTED_LOCALES = ["en", "fr", "de", "es", "it"] as const;
export type Locale = typeof SUPPORTED_LOCALES[number];

const TITLE = "DesKilo";

/** The fallback for a kind this table does not know. */
export const GENERIC_KIND = "update";

const BODIES: Record<Locale, Record<string, string>> = {
  en: {
    pending_request: "Someone needs your confirmation.",
    reservation_cancelled: "A reservation was removed by an admin.",
    reservation_changed: "One of your bookings was changed.",
    member_note: "You have a new message.",
    business_moved: "A business you belong to has moved. Update the app and open it.",
    old_records_question: "A business that moved asks soon whether its old records here may be deleted. Open the app and confirm on the new server first.",
    old_records_goes: "The old records of a business that moved are deleted in seven days. Open the app and confirm on the new server before.",
    // #2216 -- someone named you in a group conversation.
    member_mention: "You were mentioned in a conversation.",
    // #726 -- automatic dunning: the subject member, nobody else.
    invoice_reminder: "A payment reminder is waiting for you.",
    // #3672 -- a new invoice: its customer, nobody else.
    invoice_issued: "A new invoice is waiting for you.",
    // #3639 -- what a person who booked a session is told: never the session, its time or its place.
    session_booked: "Your booking is confirmed.",
    session_reminder: "A session you booked starts soon.",
    session_place_offered: "A place is being held for you.",
    session_called_off: "A session you booked was called off.",
    // #3636 -- a booked session moved with its people by the planner.
    session_moved: "A session you booked has moved.",
    // What whoever teaches a session is told: never who, nor which session or when.
    session_booked_late: "Someone booked one of your sessions at short notice.",
    session_cancelled_late: "Someone cancelled a place in one of your sessions at short notice.",
    session_below_minimum: "One of your sessions was called off: too few people booked.",
    // A pass the person holds ends soon: never which pass, nor when.
    session_pass_ending: "Your pass ends soon.",
    // The decision on a request to join a class: never which class, nor why.
    session_request_accepted: "Your request to join a class was accepted.",
    session_request_declined: "Your request to join a class was not accepted.",
    // A room the business reserved or moved for a practitioner: never which room, when, nor its price.
    session_room_reserved: "A room was reserved for you.",
    session_room_moved: "Your room reservation was moved.",
    session_teacher_account: "Your account as a teacher has changed.",
    update: "You have an update.",
  },
  fr: {
    pending_request: "Quelqu'un attend votre confirmation.",
    reservation_cancelled: "Une réservation a été retirée par un admin.",
    reservation_changed: "Une de vos réservations a été modifiée.",
    member_note: "Vous avez un nouveau message.",
    business_moved: "Un établissement dont vous êtes membre a déménagé. Mettez l'application à jour et ouvrez-la.",
    old_records_question: "Un établissement qui a déménagé demandera bientôt si ses anciennes données peuvent être supprimées ici. Ouvrez l'application et confirmez d'abord sur le nouveau serveur.",
    old_records_goes: "Les anciennes données d'un établissement qui a déménagé seront supprimées dans sept jours. Ouvrez l'application et confirmez avant sur le nouveau serveur.",
    member_mention: "Vous avez été mentionné dans une conversation.",
    invoice_reminder: "Un rappel de paiement vous attend.",
    invoice_issued: "Une nouvelle facture vous attend.",
    session_booked: "Votre réservation est confirmée.",
    session_reminder: "Une séance réservée commence bientôt.",
    session_place_offered: "Une place vous est réservée.",
    session_called_off: "Une séance que vous aviez réservée est annulée.",
    session_moved: "Une séance que vous aviez réservée a été déplacée.",
    session_booked_late: "Quelqu'un a réservé une de vos séances au dernier moment.",
    session_cancelled_late: "Quelqu'un a annulé sa place dans une de vos séances au dernier moment.",
    session_below_minimum: "Une de vos séances est annulée : trop peu d'inscrits.",
    session_pass_ending: "Votre carte arrive bientôt à échéance.",
    session_request_accepted: "Votre demande de participation à un cours est acceptée.",
    session_request_declined: "Votre demande de participation à un cours n'a pas été acceptée.",
    session_room_reserved: "Une salle a été réservée pour vous.",
    session_room_moved: "Votre réservation de salle a été déplacée.",
    session_teacher_account: "Votre compte d'intervenant a changé.",
    update: "Vous avez du nouveau.",
  },
  de: {
    pending_request: "Jemand wartet auf Ihre Bestätigung.",
    reservation_cancelled: "Eine Reservierung wurde von einem Admin entfernt.",
    reservation_changed: "Eine Ihrer Buchungen wurde geändert.",
    member_note: "Sie haben eine neue Nachricht.",
    business_moved: "Ein Betrieb, zu dem Sie gehören, ist umgezogen. Aktualisieren Sie die App und öffnen Sie sie.",
    old_records_question: "Ein umgezogener Betrieb wird bald gefragt, ob seine alten Daten hier gelöscht werden dürfen. Öffnen Sie die App und melden Sie sich vorher auf dem neuen Server.",
    old_records_goes: "Die alten Daten eines umgezogenen Betriebs werden in sieben Tagen gelöscht. Öffnen Sie die App und melden Sie sich vorher auf dem neuen Server.",
    member_mention: "Sie wurden in einer Unterhaltung erwähnt.",
    invoice_reminder: "Eine Zahlungserinnerung wartet auf Sie.",
    invoice_issued: "Eine neue Rechnung wartet auf Sie.",
    session_booked: "Ihre Buchung ist bestätigt.",
    session_reminder: "Eine gebuchte Einheit beginnt bald.",
    session_place_offered: "Ein Platz wird für Sie freigehalten.",
    session_called_off: "Eine gebuchte Einheit wurde abgesagt.",
    session_moved: "Eine gebuchte Einheit wurde verlegt.",
    session_booked_late: "Jemand hat kurzfristig eine Ihrer Einheiten gebucht.",
    session_cancelled_late: "Jemand hat kurzfristig einen Platz in einer Ihrer Einheiten storniert.",
    session_below_minimum: "Eine Ihrer Einheiten wurde abgesagt: zu wenige Buchungen.",
    session_pass_ending: "Ihre Karte läuft bald ab.",
    session_request_accepted: "Ihre Anfrage zur Teilnahme an einem Kurs wurde angenommen.",
    session_request_declined: "Ihre Anfrage zur Teilnahme an einem Kurs wurde nicht angenommen.",
    session_room_reserved: "Ein Raum wurde für Sie reserviert.",
    session_room_moved: "Ihre Raumreservierung wurde verschoben.",
    session_teacher_account: "Ihr Konto als Fachkraft hat sich geändert.",
    update: "Es gibt etwas Neues für Sie.",
  },
  es: {
    pending_request: "Alguien necesita su confirmación.",
    reservation_cancelled: "Un admin eliminó una reserva.",
    reservation_changed: "Se ha cambiado una de sus reservas.",
    member_note: "Tiene un mensaje nuevo.",
    business_moved: "Un negocio al que pertenece se ha mudado. Actualice la aplicación y ábrala.",
    old_records_question: "Pronto se preguntará si los datos antiguos de un negocio que se ha mudado se pueden borrar aquí. Abra la aplicación y confirme antes en el nuevo servidor.",
    old_records_goes: "Los datos antiguos de un negocio que se ha mudado se borran dentro de siete días. Abra la aplicación y confirme antes en el nuevo servidor.",
    member_mention: "Le han mencionado en una conversación.",
    invoice_reminder: "Tiene un recordatorio de pago.",
    invoice_issued: "Tiene una factura nueva.",
    session_booked: "Su reserva está confirmada.",
    session_reminder: "Una sesión que reservó empieza pronto.",
    session_place_offered: "Le estamos guardando una plaza.",
    session_called_off: "Una sesión que reservó se ha cancelado.",
    session_moved: "Una sesión que reservó ha cambiado de hora o de lugar.",
    session_booked_late: "Alguien ha reservado una de sus sesiones con poca antelación.",
    session_cancelled_late: "Alguien ha cancelado su plaza en una de sus sesiones con poca antelación.",
    session_below_minimum: "Una de sus sesiones se ha cancelado: hay muy pocas reservas.",
    session_pass_ending: "Su bono caduca pronto.",
    session_request_accepted: "Su solicitud para unirse a una clase fue aceptada.",
    session_request_declined: "Su solicitud para unirse a una clase no fue aceptada.",
    session_room_reserved: "Se ha reservado una sala para usted.",
    session_room_moved: "Su reserva de sala se ha cambiado.",
    session_teacher_account: "Su cuenta como profesional ha cambiado.",
    update: "Tiene una novedad.",
  },
  it: {
    pending_request: "Qualcuno attende la sua conferma.",
    reservation_cancelled: "Una prenotazione è stata rimossa da un admin.",
    reservation_changed: "Una delle sue prenotazioni è stata modificata.",
    member_note: "Ha un nuovo messaggio.",
    business_moved: "Un'attività di cui fa parte si è trasferita. Aggiorni l'app e la apra.",
    old_records_question: "Presto si chiederà se i vecchi dati di un'attività trasferita si possono cancellare qui. Apra l'app e confermi prima sul nuovo server.",
    old_records_goes: "I vecchi dati di un'attività trasferita saranno cancellati tra sette giorni. Apra l'app e confermi prima sul nuovo server.",
    member_mention: "È stato menzionato in una conversazione.",
    invoice_reminder: "La attende un promemoria di pagamento.",
    invoice_issued: "La attende una nuova fattura.",
    session_booked: "La sua prenotazione è confermata.",
    session_reminder: "Una sessione prenotata inizia a breve.",
    session_place_offered: "Le teniamo un posto.",
    session_called_off: "Una sessione prenotata è stata annullata.",
    session_moved: "Una sessione prenotata è stata spostata.",
    session_booked_late: "Qualcuno ha prenotato una delle sue sessioni all'ultimo momento.",
    session_cancelled_late: "Qualcuno ha annullato il suo posto in una delle sue sessioni all'ultimo momento.",
    session_below_minimum: "Una delle sue sessioni è stata annullata: troppo poche prenotazioni.",
    session_pass_ending: "Il suo carnet sta per scadere.",
    session_request_accepted: "La sua richiesta di partecipare a un corso è stata accettata.",
    session_request_declined: "La sua richiesta di partecipare a un corso non è stata accettata.",
    session_room_reserved: "Una sala è stata riservata per lei.",
    session_room_moved: "La sua prenotazione della sala è stata spostata.",
    session_teacher_account: "Il suo account come professionista è cambiato.",
    update: "Ha una novità.",
  },
};

/** The kinds about an invoice: they reach the invoice's customer even when
 * that customer is who acted (the owner's own invoice; the sweep acts as the
 * owner) — #726 reminders, #3672 a new invoice. */
export const INVOICE_KINDS = new Set(["invoice_reminder", "invoice_issued"]);

/** #3639 -- the kinds of a session notice: each is an event type of its own
 * and a word of the app's EventType, and send-push is asked for them only
 * through a delivery of session_notice_deliveries, never by the events trigger. */
export const SESSION_KINDS = new Set([
  "session_booked",
  "session_reminder",
  "session_place_offered",
  "session_called_off",
  "session_moved",
  "session_booked_late",
  "session_cancelled_late",
  "session_below_minimum",
  "session_pass_ending",
  "session_request_accepted",
  "session_request_declined",
  "session_room_reserved",
  "session_room_moved",
  "session_teacher_account",
]);

/** What a session delivery's push reached, as the database reconciles it:
 * `sent` devices accepted, `unknown` with no answer (not resent), `retryable`
 * worth another attempt, `devices` the endpoints tried. */
export type DeliveryCounts = {
  devices: number;
  sent: number;
  unknown: number;
  retryable: number;
  rejected: number;
};

export function deliveryCounts(outcomes: Outcome[]): DeliveryCounts {
  const counts = { devices: outcomes.length, sent: 0, unknown: 0, retryable: 0, rejected: 0 };
  for (const o of outcomes) {
    if (o === "sent") counts.sent++;
    else if (o === "unknown") counts.unknown++;
    else if (o === "retryable") counts.retryable++;
    else counts.rejected++;
  }
  return counts;
}

/** Who an event's push is for, among the workspace's active members other
 * than its actor: a removed reservation tells its subject and the admins and
 * owners; every other kind its subject only, and an invoice kind its
 * customer even when the customer is the actor. */
export function eventRecipients(
  kind: string,
  members: { id: string; is_admin?: boolean; is_owner?: boolean }[],
  subject: string,
): { id: string }[] {
  const chosen = members.filter((m) =>
    kind === "reservation_cancelled"
      ? m.id === subject || m.is_admin || m.is_owner
      : m.id === subject
  );
  if (INVOICE_KINDS.has(kind) && chosen.length === 0) return [{ id: subject }];
  return chosen;
}

/** What stands before the line of a notification from a test side. */
const TEST_SIDE: Record<Locale, string> = {
  en: "Test: ",
  fr: "Test\u{a0}: ",
  de: "Test: ",
  es: "Prueba: ",
  it: "Prova: ",
};

/** The visible text of [kind] in [locale]: generic, whatever the kind. From
 * a [testSide] it says first that it is one: the same people belong to both
 * sides, and the line alone would read as real. */
export function notificationText(
  kind: string,
  locale: Locale,
  testSide = false,
): { title: string; body: string } {
  const bodies = BODIES[locale] ?? BODIES.en;
  const line = bodies[kind] ?? bodies[GENERIC_KIND];
  return { title: TITLE, body: testSide ? (TEST_SIDE[locale] ?? TEST_SIDE.en) + line : line };
}

/** The first supported language among the member's own override, their
 * profile's language and the workspace's language; English otherwise. */
export function recipientLocale(...candidates: (string | null | undefined)[]): Locale {
  for (const c of candidates) {
    const code = (c ?? "").trim().slice(0, 2).toLowerCase();
    if ((SUPPORTED_LOCALES as readonly string[]).includes(code)) return code as Locale;
  }
  return "en";
}

/** Each recipient's language, and whether the business is a test side. A read
 * that fails leaves English and no word about the side: the text is generic
 * either way, and a lost notification is worse than an English one. */
export async function recipientWording(
  // deno-lint-ignore no-explicit-any
  supabase: any,
  memberIds: string[],
  workspaceId: string,
): Promise<{ locales: Map<string, Locale>; testSide: boolean }> {
  const out = new Map<string, Locale>();
  let testSide = false;
  try {
    const { data: ws } = await supabase
      .from("workspaces")
      .select("default_locale, environment")
      .eq("id", workspaceId)
      .maybeSingle();
    testSide = ws?.environment === "dev";
    const members: { id: string; user_id: string | null; preferred_locale_override: string | null }[] = [];
    for (const ids of chunked([...new Set(memberIds)])) {
      const { data } = await supabase
        .from("members")
        .select("id, user_id, preferred_locale_override")
        .in("id", ids);
      members.push(...(data ?? []));
    }
    const userIds = [...new Set(members.map((m) => m.user_id).filter((u): u is string => !!u))];
    const profileLocale = new Map<string, string>();
    for (const ids of chunked(userIds)) {
      const { data } = await supabase
        .from("profiles")
        .select("id, preferred_locale")
        .in("id", ids);
      for (const p of (data ?? []) as { id: string; preferred_locale: string }[]) {
        profileLocale.set(p.id, p.preferred_locale);
      }
    }
    for (const m of members) {
      out.set(
        m.id,
        recipientLocale(
          m.preferred_locale_override,
          m.user_id ? profileLocale.get(m.user_id) : null,
          ws?.default_locale,
        ),
      );
    }
  } catch {
    // English below.
  }
  return { locales: out, testSide };
}

/** #2559 C2 -- what a notification CARRIES: an opaque, qualified reference
 * to the record it is about (which installation, which workspace there,
 * which kind of record, its id), never the record's content, a bearer, an
 * invitation secret or a signed document address. The app resolves it
 * against its own verified contexts before it opens anything. */
export const REFERENCE_VERSION = "1";

export type NotificationReference = {
  installationId: string;
  workspaceId: string;
  objectKind: "event" | "note";
  objectId: string;
  /** #2556 -- the workspace conversation a message belongs to, by id: the
   * app opens it in the messenger once that workspace lists it. */
  conversationId?: string | null;
};

export function referenceData(
  kind: string,
  ref: NotificationReference | null,
): Record<string, string> {
  if (!ref) return { v: REFERENCE_VERSION, kind };
  return {
    v: REFERENCE_VERSION,
    kind,
    src: "w",
    inst: ref.installationId,
    ws: ref.workspaceId,
    ref_kind: ref.objectKind,
    ref_id: ref.objectId,
    ...(ref.conversationId ? { conv: ref.conversationId } : {}),
  };
}

/** One FCM v1 message: generic visible text and the reference as data.
 * Nothing else reaches the device. #5193 — no icon number either: the app
 * writes the inbox's number, which counts with seen marks kept on the
 * device, so no count made here could equal it. */
export function buildMessage(input: {
  token: string;
  kind: string;
  locale: Locale;
  testSide?: boolean;
  reference: NotificationReference | null;
}): { message: Record<string, unknown> } {
  const text = notificationText(input.kind, input.locale, input.testSide);
  return {
    message: {
      token: input.token,
      notification: { title: text.title, body: text.body },
      data: referenceData(input.kind, input.reference),
    },
  };
}

/** This installation's own id (0269). Unreadable -> no reference: the
 * notification still rings and its tap opens a neutral landing. */
export async function installationId(
  // deno-lint-ignore no-explicit-any
  supabase: any,
): Promise<string | null> {
  try {
    const { data } = await supabase
      .from("installation_identity")
      .select("installation_id")
      .limit(1)
      .maybeSingle();
    const id = data?.installation_id;
    return typeof id === "string" && id.length > 0 ? id : null;
  } catch {
    return null;
  }
}

/** #2020 — every request to Google has a deadline that covers the body
 * too (the abort also ends a stalled body read). */
export const FETCH_DEADLINE_MS = 10_000;

/** #2020 — FCM v1 says a registration is gone with the structured
 * `UNREGISTERED` error code. Only that prunes an endpoint: a bare 404 or
 * 410 can be a wrong project or route, and must not wipe valid tokens. */
export function isUnregistered(status: number, body: unknown): boolean {
  if (status !== 404 && status !== 410 && status !== 400) return false;
  const details = (body as { error?: { details?: unknown[] } })?.error?.details;
  return Array.isArray(details) &&
    details.some((d) => (d as { errorCode?: string })?.errorCode === "UNREGISTERED");
}

/** #2020 — a read that is complete whatever the server's row cap: pages
 * of [PAGE] rows until an EMPTY page (a short page can be the cap, not
 * the end). A failed page throws — recipients are unknown, never none. */
export const PAGE = 1000;

export async function readAll<T>(
  page: (from: number, to: number) => PromiseLike<{ data: T[] | null; error: unknown }>,
): Promise<T[]> {
  const out: T[] = [];
  // The next page starts after what was RECEIVED, so a cap below PAGE
  // skips nothing.
  for (;;) {
    const from = out.length;
    const { data, error } = await page(from, from + PAGE - 1);
    if (error) throw new Error("recipient query failed");
    if (!data || data.length === 0) return out;
    out.push(...data);
  }
}

/** Who still rings once the people who muted the conversation are left out. */
export function dropMuted<T extends { id: string }>(
  recipients: T[],
  mutedIds: Iterable<string>,
): T[] {
  const muted = new Set(mutedIds);
  return recipients.filter((r) => !muted.has(r.id));
}

/** #2216 — the muted who still ring: a mention reaches its person even
 * in a conversation they muted, which is what a mention is for. */
export function mutedExceptMentioned(
  mutedIds: Iterable<string>,
  mentionedIds: Iterable<string>,
): string[] {
  const mentioned = new Set(mentionedIds);
  return [...mutedIds].filter((id) => !mentioned.has(id));
}

export function chunked<T>(items: T[], size = 100): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}

/** #2020 — one finite outcome per endpoint. No response (deadline,
 * network) is unknown: FCM may have delivered it, so it is not resent. */
export type Outcome = "sent" | "unregistered" | "retryable" | "rejected" | "unknown";

export function classify(status: number | null, body: unknown): Outcome {
  if (status === null) return "unknown";
  if (status >= 200 && status < 300) return "sent";
  if (isUnregistered(status, body)) return "unregistered";
  if (status === 429 || status >= 500) return "retryable";
  return "rejected";
}

/** #2020 — at most one retry, and only when the wait fits the call:
 * Retry-After in seconds (default 1 s), capped at [MAX_RETRY_WAIT_MS];
 * a longer wait is reported retryable instead of slept through. */
export const MAX_RETRY_WAIT_MS = 5_000; // not-mirrored: a network wait of the function

export function retryWaitMs(retryAfter: string | null): number | null {
  const s = retryAfter === null ? 1 : Number(retryAfter);
  if (!Number.isFinite(s) || s < 0) return null;
  const ms = s * 1000;
  return ms <= MAX_RETRY_WAIT_MS ? ms : null;
}

/** #2020 — sends to every endpoint, [CONCURRENCY] at a time. */
export const CONCURRENCY = 10;

export async function deliverAll<E>(
  endpoints: E[],
  send: (ep: E) => Promise<{ status: number | null; body: unknown; retryAfter: string | null }>,
  sleep: (ms: number) => Promise<void> = (ms) => new Promise((r) => setTimeout(r, ms)),
): Promise<{ ep: E; outcome: Outcome }[]> {
  const out: { ep: E; outcome: Outcome }[] = [];
  for (const batch of chunked(endpoints, CONCURRENCY)) {
    out.push(...await Promise.all(batch.map(async (ep) => {
      let r = await send(ep);
      let outcome = classify(r.status, r.body);
      const wait = outcome === "retryable" ? retryWaitMs(r.retryAfter) : null;
      if (wait !== null) {
        await sleep(wait);
        r = await send(ep);
        outcome = classify(r.status, r.body);
      }
      return { ep, outcome };
    })));
  }
  return out;
}

/** #2020 — the OAuth token, reused within this worker until a minute
 * before it expires; concurrent callers share one refresh. Keyed by the
 * service account, so a rotated credential never reuses the old token. */
const tokenCache = new Map<string, Promise<{ token: string; expiresAt: number }>>();

export async function cachedAccessToken(
  sa: { client_email: string; private_key: string; project_id?: string },
  mint: typeof fcmAccessToken = fcmAccessToken,
  nowS: () => number = () => Date.now() / 1000,
): Promise<string> {
  const key = `${sa.project_id ?? ""}|${sa.client_email}|${sa.private_key.length}`;
  const cached = tokenCache.get(key);
  if (cached) {
    try {
      const { token, expiresAt } = await cached;
      if (expiresAt - 60 > nowS()) return token;
    } catch {
      // A failed refresh is retried below, not reused.
    }
  }
  const pending = mint(sa).then((token) => ({ token, expiresAt: nowS() + 3500 }));
  tokenCache.set(key, pending);
  try {
    return (await pending).token;
  } catch (e) {
    tokenCache.delete(key);
    throw e;
  }
}

export function resetTokenCacheForTests() {
  tokenCache.clear();
}

export async function fcmAccessToken(sa: {
  client_email: string;
  private_key: string;
}): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "RS256", typ: "JWT" };
  const claims = {
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };
  const enc = (o: unknown) =>
    btoa(JSON.stringify(o)).replace(/\+/g, "-").replace(/\//g, "_")
      .replace(/=+$/, "");
  const unsigned = `${enc(header)}.${enc(claims)}`;
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const sigB64 = btoa(String.fromCharCode(...new Uint8Array(sig)))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=${unsigned}.${sigB64}`,
    signal: AbortSignal.timeout(FETCH_DEADLINE_MS),
  });
  // The body is not logged: it can echo credential details.
  if (!res.ok) throw new Error(`token exchange failed: HTTP ${res.status}`);
  return (await res.json()).access_token as string;
}

export async function handle(
  req: Request,
  supabase?: SupabaseClient,
): Promise<Response> {
  const delegated = refuseDelegated(req);
  if (delegated) return delegated;
  if (!mayTriggerPush(req, readEnv(KEYS.pushSharedSecret),
      readEnv(KEYS.supabaseServiceRoleKey))) {
    return Response.json({ error: "unauthorized" }, { status: 401 });
  }
  const body = await req.json().catch(() => ({}));
  // #3639 -- a session delivery asks for what its push reached: the database
  // reconciles the counts (an unknown delivery and one with no device answer
  // alike); a failure before any device was tried is worth another attempt.
  const session = typeof body?.session_delivery_id === "string";
  try {
    const outcomes = await deliver(body, supabase ?? db());
    if (session) return Response.json(deliveryCounts(outcomes ?? []), { status: 200 });
  } catch {
    // Delivery diagnostics belong in private logs, never an identifier oracle.
    logLine("error", "send-push", "delivery_failed");
    if (session) return Response.json({ error: "delivery_failed" }, { status: 503 });
  }
  return Response.json({ accepted: true }, { status: 202 });
}

async function deliver(
  // deno-lint-ignore no-explicit-any
  body: any,
  supabase: SupabaseClient,
): Promise<Outcome[] | null> {
  const saRaw = readEnv(KEYS.fcmServiceAccount);
  if (!saRaw) {
    return null;
  }
  const sa = JSON.parse(saRaw);

  const { event_id, note_id, session_delivery_id, departure_id, about } = body ?? {};
  if (!event_id && !note_id && !session_delivery_id && !departure_id) {
    return null;
  }

  let kind: string;
  let recipients: { id: string }[];
  // #2559 C2 -- the record the notification is about, by id only.
  let workspaceId: string;
  let object: { kind: "event" | "note"; id: string; conversation?: string };
  // #2216 — the members a group message mentions (0391; empty while the
  // workspace has messageMentions off).
  let mentioned = new Set<string>();
  if (session_delivery_id) {
    // #3639 -- a session notice's push: the delivery names its one recipient,
    // its kind and the account entry it leads to; nothing comes from the caller.
    const { data: delivery } = await supabase
      .from("session_notice_deliveries")
      .select("id, workspace_id, member_id, kind, channel, event_id")
      .eq("id", session_delivery_id)
      .maybeSingle();
    if (!delivery || delivery.channel !== "push" || !SESSION_KINDS.has(delivery.kind)) return null;
    kind = delivery.kind;
    workspaceId = delivery.workspace_id;
    object = { kind: "event", id: delivery.event_id ?? delivery.id };
    recipients = [{ id: delivery.member_id }];
  } else if (departure_id) {
    // A business this server has let go: the database gives its members out once for each message, so a repeated call tells nobody again.
    const { data: moved } = about
      ? await supabase.rpc("business_old_records_recipients_v1", { p_departure: departure_id, p_about: about })
      : await supabase.rpc("business_moved_recipients_v1", { p_departure: departure_id });
    if (!moved) return null;
    kind = about ? `old_records_${about}` : "business_moved";
    workspaceId = moved.workspace_id;
    object = { kind: "event", id: departure_id };
    recipients = (moved.members as string[]).map((id) => ({ id }));
  } else if (note_id) {
    // Member note (#456): load it ourselves — recipient is the target;
    // a GROUP message (#1822) goes to the conversation's current
    // participants except the sender, never to the admins; only the
    // legacy broadcast (no conversation, no target) fans out to every
    // active admin/owner except the sender.
    const { data: note } = await supabase
      .from("member_notes")
      .select("id, workspace_id, from_member_id, to_member_id, conversation_id")
      .eq("id", note_id)
      .maybeSingle();
    if (!note) return null;
    kind = "member_note";
    workspaceId = note.workspace_id;
    object = {
      kind: "note",
      id: note.id,
      conversation: note.conversation_id ?? undefined,
    };
    if (note.to_member_id) {
      recipients = [{ id: note.to_member_id }];
    } else if (note.conversation_id) {
      const participants = await readAll<{ member_id: string }>((from, to) =>
        supabase
          .from("conversation_participants")
          .select("member_id")
          .eq("conversation_id", note.conversation_id)
          .is("left_at", null)
          .neq("member_id", note.from_member_id)
          .order("member_id")
          .range(from, to)
      );
      recipients = participants.map((p) => ({ id: p.member_id }));
    } else {
      const admins = await readAll<{ id: string; is_admin: boolean; is_owner: boolean }>(
        (from, to) =>
          supabase
            .from("members")
            .select("id, is_admin, is_owner")
            .eq("workspace_id", note.workspace_id)
            .eq("status", "active")
            .neq("id", note.from_member_id)
            .order("id")
            .range(from, to),
      );
      recipients = admins.filter((m) => m.is_admin || m.is_owner);
    }
    if (note.conversation_id) {
      const { data: ids } = await supabase.rpc("note_push_mentions", { p_note: note.id });
      mentioned = new Set((ids ?? []) as string[]);
    }
    // A conversation someone muted (0146, #2216) does not ring for them: the
    // message is still delivered and counted, only the push is silent —
    // unless the message mentions them.
    if (note.conversation_id && recipients.length > 0) {
      const { data: muted } = await supabase
        .from("conversation_participants")
        .select("member_id")
        .eq("conversation_id", note.conversation_id)
        .eq("muted", true)
        .is("left_at", null);
      recipients = dropMuted(
        recipients,
        mutedExceptMentioned(
          (muted ?? []).map((m: { member_id: string }) => m.member_id),
          mentioned,
        ),
      );
    }
  } else {
    // Load the event ourselves — never trust the caller's content.
    const { data: event } = await supabase
      .from("events")
      .select("id, workspace_id, type, action, status, actor_member_id, subject_member_id, payload")
      .eq("id", event_id)
      .maybeSingle();
    if (!event) return null;

    const eventKind = event.status === "pending"
      ? "pending_request"
      : event.type === "reservation" && event.action === "cancelled"
      ? "reservation_cancelled"
      // the desk changed somebody's booking: only such a change says where and when it stood
      : event.type === "reservation" && event.action === "modified" && event.payload?.moved_from
      ? "reservation_changed"
      : event.type === "invoice_reminder"
      ? "invoice_reminder"
      : event.type === "invoice_issued"
      ? "invoice_issued"
      : null;
    if (!eventKind) return null;
    kind = eventKind;
    workspaceId = event.workspace_id;
    object = { kind: "event", id: event.id };

    // Recipients — the 0082 rules, re-derived here for fcm rows.
    const members = await readAll<{ id: string; is_admin: boolean; is_owner: boolean }>(
      (from, to) =>
        supabase
          .from("members")
          .select("id, is_admin, is_owner")
          .eq("workspace_id", event.workspace_id)
          .eq("status", "active")
          .neq("id", event.actor_member_id)
          .order("id")
          .range(from, to),
    );
    recipients = eventRecipients(kind, members, event.subject_member_id);
  }
  if (recipients.length === 0) return [];

  const endpoints: { member_id: string; endpoint: string }[] = [];
  for (const ids of chunked(recipients.map((m) => m.id))) {
    endpoints.push(
      ...await readAll<{ member_id: string; endpoint: string }>((from, to) =>
        supabase
          .from("push_endpoints")
          .select("member_id, endpoint")
          .in("member_id", ids)
          .like("endpoint", "fcm:%")
          .order("endpoint")
          .range(from, to)
      ),
    );
  }
  if (endpoints.length === 0) return [];

  const token = await cachedAccessToken(sa);

  const { locales, testSide } = await recipientWording(
    supabase,
    endpoints.map((ep) => ep.member_id),
    workspaceId,
  );
  const installation = await installationId(supabase);
  const reference: NotificationReference | null = installation
    ? {
      installationId: installation,
      workspaceId,
      objectKind: object.kind,
      objectId: object.id,
      conversationId: object.conversation ?? null,
    }
    : null;
  const results = await deliverAll(endpoints, async (ep) => {
    const message = buildMessage({
      token: ep.endpoint.slice(4),
      kind: mentioned.has(ep.member_id) ? "member_mention" : kind,
      locale: locales.get(ep.member_id) ?? "en",
      testSide,
      reference,
    });
    try {
      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
        {
          method: "POST",
          headers: {
            authorization: `Bearer ${token}`,
            "content-type": "application/json",
          },
          body: JSON.stringify(message),
          signal: AbortSignal.timeout(FETCH_DEADLINE_MS),
        },
      );
      // The same signal bounds the body read: a stalled body is unknown.
      const body = await res.json().catch(() => null);
      return { status: res.status, body, retryAfter: res.headers.get("retry-after") };
    } catch {
      return { status: null, body: null, retryAfter: null };
    }
  });
  const tally: Record<Outcome, number> = {
    sent: 0,
    unregistered: 0,
    retryable: 0,
    rejected: 0,
    unknown: 0,
  };
  for (const { ep, outcome } of results) {
    tally[outcome]++;
    // A registration FCM says is gone: prune exactly that endpoint.
    if (outcome === "unregistered") {
      await supabase.from("push_endpoints").delete().eq("endpoint", ep.endpoint);
    }
  }
  logLine("info", "send-push", "delivery_outcomes", { ...tally });
  return results.map((r) => r.outcome);
}

if (import.meta.main) Deno.serve((req) => handle(req));
