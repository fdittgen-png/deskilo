-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_charge_split(p_total bigint, p_shares jsonb)
 RETURNS TABLE(vat_rate_id uuid, units bigint)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  with share as (
    select (s ->> 'vat_rate_id')::uuid as rate, (s ->> 'line_no')::integer as line_no, (s ->> 'net')::numeric as net,
           row_number() over (order by (s ->> 'net')::numeric desc, (s ->> 'line_no')::integer) as rank,
           sum((s ->> 'net')::numeric) over () as whole
      from jsonb_array_elements(p_shares) s),
  -- div and not a division: a quotient rounded up to the next unit would give away one unit too many
  part as (select *, case when whole > 0 then div(p_total * net, whole) else 0 end as units from share)
  select p.rate, (p.units + case when p.rank = 1 then p_total - sum(p.units) over () else 0 end)::bigint
    from part p
   where p.rank = 1 or (p_total is not null and p.units > 0)
   order by p.line_no;
$function$
