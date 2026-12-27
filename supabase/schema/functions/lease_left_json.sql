-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_left_json(p_lease premises_leases, p_before jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_left jsonb;
begin
  if p_lease.status = 'draft' then return '{}'; end if;
  select jsonb_agg(jsonb_build_object('kind', h.kind, 'id', h.id, 'last', lower(g.gone) - 1)) into v_left
    from (select x.kind, x.id, range_agg(daterange(x."from", x."to", '[]')) as days
            from jsonb_to_recordset(p_before) as x(kind text, id uuid, "from" date, "to" date) group by x.kind, x.id) h
    left join (select p.place_id, range_agg(daterange(p.covered_from, p.covered_to, '[]')) as days
                 from public.lease_places p where p.lease_id = p_lease.id group by p.place_id) n on n.place_id = h.id
   cross join lateral (select h.days * datemultirange(daterange(public.workspace_today(p_lease.workspace_id), null))
                              - coalesce(n.days, '{}') as gone) g
   where not isempty(g.gone);
  return case when v_left is null then '{}' else jsonb_build_object('after', public.lease_after_json(p_lease, v_left)) end;
end;
$function$
