-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.write_account_audience(p_user uuid, p_field text, p_audience text, p_workspaces uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refs text[];
begin
  if p_user is null or p_user is distinct from auth.uid() then
    raise exception 'not authenticated';
  end if;
  perform public.account_visibility_lock(p_user);
  if p_audience = 'chosen_spaces' and coalesce(cardinality(p_workspaces), 0) > 0 then
    select array_agg(w.network_id order by w.network_id) into v_refs
      from public.workspaces w
     where w.id in (select x from unnest(p_workspaces) x);
    if coalesce(cardinality(v_refs), 0)
       <> (select count(distinct x) from unnest(p_workspaces) x where x is not null) then
      raise exception 'unknown workspace' using errcode = '22023';
    end if;
  end if;
  perform public.write_account_audience_refs(p_user, p_field, p_audience, v_refs);
end;
$function$
