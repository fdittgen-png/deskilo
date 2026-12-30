-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_follows_adjustments(p_intent_id uuid, p_told text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_status text;
  v_cause public.payment_adjustments;
begin
  select status into v_status from public.payment_intents where id = p_intent_id;
  -- Nothing holds money of a captured payment, so the one that does now is the cause; of several kept before the payment, the first.
  select * into v_cause from public.payment_adjustments
   where intent_id = p_intent_id and kind <> 'fee' and public.payment_adjustment_holds(state)
   order by first_reported_at, id limit 1;
  if v_status = 'captured' and v_cause.id is not null then
    update public.payment_intents
       set status = 'reversed', reversed_at = v_cause.last_reported_at, reversal_reviewed_at = null,
           -- its last two words are the amount and the currency: released apps read them there
           reversal_reason = coalesce(nullif(left(p_told, 200), ''),
             concat_ws(' ', case v_cause.kind when 'dispute' then 'chargeback' else 'refund' end,
                       round(v_cause.amount_cents / power(10::numeric, public.currency_minor_digits(v_cause.currency)),
                             public.currency_minor_digits(v_cause.currency))::text, v_cause.currency))
     where id = p_intent_id
    returning status into v_status;
  elsif v_status = 'reversed' and v_cause.id is null then
    update public.payment_intents set status = 'captured' where id = p_intent_id returning status into v_status;
  end if;
  -- a further refund or dispute waits for a person: released apps list the payment again
  perform public.payment_reversal_mark_follows(p_intent_id, false);
  return v_status;
end;
$function$
