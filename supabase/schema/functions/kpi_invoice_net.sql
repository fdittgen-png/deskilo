-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_invoice_net(p_vat_totals jsonb)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when jsonb_typeof(p_vat_totals) = 'array' and jsonb_array_length(p_vat_totals) > 0
     and not exists (
       select 1 from jsonb_array_elements(p_vat_totals) t
        where jsonb_typeof(t) is distinct from 'object'
           or jsonb_typeof(t -> 'net_cents') is distinct from 'number'
           or (t ->> 'net_cents') !~ '^-?[0-9]{1,15}$')
    then (select sum((t ->> 'net_cents')::bigint) from jsonb_array_elements(p_vat_totals) t)
  end;
$function$
