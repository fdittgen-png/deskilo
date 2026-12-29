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
  v_first public.payment_adjustments;
begin
  select status into v_status from public.payment_intents where id = p_intent_id;
  select * into v_first from public.payment_adjustments
   where intent_id = p_intent_id and kind <> 'fee' and state in ('open', 'done', 'lost', 'ended')
   order by first_reported_at, id limit 1;
  if v_status = 'captured' and v_first.id is not null then
    update public.payment_intents
       set status = 'reversed', reversed_at = now(),
           -- its last two words are the amount and the currency: released apps read them there
           reversal_reason = coalesce(nullif(reversal_reason, ''), nullif(left(p_told, 200), ''),
             concat_ws(' ', case v_first.kind when 'dispute' then 'chargeback' else 'refund' end,
                       round(v_first.amount_cents / power(10::numeric, public.currency_minor_digits(v_first.currency)),
                             public.currency_minor_digits(v_first.currency))::text, v_first.currency))
     where id = p_intent_id
    returning status into v_status;
  elsif v_status = 'reversed' and v_first.id is null then
    update public.payment_intents set status = 'captured' where id = p_intent_id returning status into v_status;
  end if;
  return v_status;
end;
$function$
