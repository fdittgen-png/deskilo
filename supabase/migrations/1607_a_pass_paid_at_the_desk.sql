-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release asks as before and is answered as before; the invoice it then reads is settled)
--
-- A guest pass paid at the desk settles its invoice.
--
-- sell_guest_pass made the invoice and recorded the payment, and nobody put the two together. Now the money is taken on the invoice, by
-- the function that the app calls when a payment is recorded on an open invoice (take_invoice_payment_v1):
--   * a payment that is confirmed at once settles the invoice in the same transaction;
--   * a payment that a second person has to decide names the invoice, and settles it when that person says yes.
-- The payment is what the invoice asks for, read from the invoice itself, so the two agree to the cent whatever the tax.
--
-- That yes failed for a customer without an account: the match was written in the name of the payer's profile, and there is none.
-- match_invoice_part now writes the name the business gave such a customer.
--
-- Should the payment not settle the invoice, the whole sale is refused: no guest, no booking, no invoice stays behind.
--
-- A pass that is not paid at the desk keeps its open invoice. Passes sold before this file are left as they are.

-- a definition with the one place a pattern finds replaced; null when the pattern does not find exactly one place
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text) returns text language plpgsql as $fn$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$fn$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

do $do$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.sell_guest_pass(uuid, uuid, jsonb, uuid, timestamptz, timestamptz, uuid, boolean, text, integer)'::regprocedure),
    'v_payment\s*:=\s*public\.record_payment\([^;]*;',
    $new$-- Taken on the invoice, for what it asks: confirmed, it settles the invoice here; waiting for a second person, it
      -- names the invoice and settles it when that person says yes. Refused, it takes the whole sale back.
      v_taken := public.take_invoice_payment_v1(p_workspace_id, v_invoice, public.invoice_still_due_cents(v_invoice)::int,
                                                coalesce(p_method, ''), null, v_offer.name, p_request_id);
      -- a booked payment is told by its credit; one that waits by its own request
      v_payment := coalesce((select l.event_id from public.ledger_entries l where l.id = (v_taken ->> 'payment_id')::uuid),
                            (v_taken ->> 'waiting_event_id')::uuid);$new$);
  v_def := pg_temp.place_replace(v_def, 'v_payment\s+uuid;', E'\\&\n  v_taken jsonb;');
  if v_def is null then
    raise exception '1607: the payment in sell_guest_pass is not found exactly once' using errcode = 'DKG11';
  end if;
  execute v_def;

  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.match_invoice_part(public.members, uuid, uuid, text, text, integer, uuid)'::regprocedure),
    'into\s+v_actor_name\s+from\s+public\.profiles\s+where\s+id\s*=\s*v_actor\.user_id;',
    E'\\&\n  -- a customer without an account has no profile: the name the business gave them\n'
    '  v_actor_name := coalesce(v_actor_name, v_actor.managed_name, '''');');
  if v_def is null then
    raise exception '1607: the name in match_invoice_part is not found exactly once' using errcode = 'DKG11';
  end if;
  execute v_def;
end
$do$;

select public.set_deskilo_schema_version(1607);
