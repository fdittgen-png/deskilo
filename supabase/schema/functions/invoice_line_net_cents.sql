-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_line_net_cents(p_line jsonb)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when jsonb_typeof(p_line -> 'commercial') = 'object'
     and p_line -> 'commercial' ->> 'version' = '1'
     and coalesce(p_line -> 'commercial' -> 'amounts' ->> 'net_minor', '') ~ '^-?[0-9]{1,15}$'
      then (p_line -> 'commercial' -> 'amounts' ->> 'net_minor')::bigint
    else public.vat_split_net((p_line ->> 'amount_cents')::numeric::bigint,
                              coalesce((p_line ->> 'vat_percent')::numeric, 0))
  end;
$function$
