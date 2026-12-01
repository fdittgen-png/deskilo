-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_no_send_in_flight(p_order_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.purchase_order_sends s
              where s.order_id = p_order_id and s.state in ('pending', 'unconfirmed')) then
    raise exception 'an e-mail of this order may be on its way: decide it first'
      using errcode = '55000';
  end if;
end;
$function$
