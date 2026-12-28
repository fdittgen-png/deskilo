-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_home_vat_records_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE'
     and not exists (select 1 from public.customer_quotes q where q.id = old.quote_id)
     and not exists (select 1 from public.customer_orders o where o.id = old.order_id) then
    return old;
  end if;
  raise exception 'what was said about the VAT of goods is never changed or deleted' using errcode = 'DKQ24', detail = 'append_only';
end
$function$
