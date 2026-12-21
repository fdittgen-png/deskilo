-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_origin_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if old.origin_quote_id is not null and new.origin_quote_id is distinct from old.origin_quote_id then
    raise exception 'an order keeps the quote it was made from' using errcode = 'DKQ05';
  end if;
  return new;
end
$function$
