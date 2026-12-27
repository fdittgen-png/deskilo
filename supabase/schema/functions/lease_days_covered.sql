-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_days_covered(p_lease premises_leases, p_ids uuid[])
 RETURNS datemultirange
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(range_agg(daterange(p.covered_from, e.last, '[]')), '{}')
    from public.premises_leases l
    join public.lease_places p on p.lease_id = l.id
   cross join lateral (select least(p.covered_to, case when l.id = p_lease.id then p_lease.effective_end else l.effective_end end) as last) e
   where l.workspace_id = p_lease.workspace_id and l.status <> 'draft' and p.place_id = any(p_ids)
     and p.covered_from <= coalesce(e.last, 'infinity');
$function$
