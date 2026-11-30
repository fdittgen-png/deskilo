-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_payment_reversed(p_provider text, p_order_id text, p_reason text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_status text;
begin
  update public.payment_intents
     set status = 'reversed', reversed_at = now(), reversal_reason = left(coalesce(p_reason, ''), 200)
   where provider = p_provider and order_id = p_order_id and status = 'captured'
  returning status into v_status;
  if v_status is null then
    select status into v_status from public.payment_intents
     where provider = p_provider and order_id = p_order_id;
  end if;
  return v_status;
end;
$function$
