-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_floors_check(p_workspace_id uuid, p_levels uuid[], p_from date DEFAULT NULL::date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare l public.premises_leases;
begin
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  for l in
    select x.* from public.premises_leases x
     where x.workspace_id = p_workspace_id
       and (x.status in ('active', 'notice_given') or (x.status = 'ended' and x.effective_end >= p_from))
       and exists (select 1 from public.lease_places p
                    cross join lateral public.lease_place_spot(p.workspace_id, p.kind, p.place_id) s
                    where p.lease_id = x.id and s.ids && p_levels)
     order by x.starts_on, x.id loop
    begin
      perform public.lease_places_check(l, p_from);
    exception when sqlstate 'DKG11' then
      if public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'manageLease') then raise; end if;
      -- the refusal names the other lease and its lessor, which this person does not read
      perform public.refuse('DKG11', '{"field": "site_id", "reason": "covered"}'::jsonb,
        'this floor cannot belong to that site while a lease runs; ask somebody who reads the leases');
    end;
  end loop;
end;
$function$
