-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.level_site_record(p_workspace_id uuid, p_floor_id uuid, p_site_id uuid, p_named boolean, p_day date)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_before public.level_sites;
  v_on public.level_sites;
begin
  -- a business that is being deleted takes its floors and their past with it
  if p_site_id is null or not exists (select 1 from public.workspaces w where w.id = p_workspace_id) then return false; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_on from public.level_sites h
   where h.floor_id = p_floor_id and (h.starts_on is null or h.starts_on <= p_day)
   order by h.starts_on desc nulls last limit 1;
  if v_on.id is not null and v_on.belongs_to is null then
    -- there was no site at all until now, so the first one counts for the past as well
    update public.level_sites h set belongs_to = p_site_id, named = p_named where h.id = v_on.id;
    return true;
  end if;
  if (v_on.belongs_to, v_on.named) is not distinct from (p_site_id, p_named)
     and not exists (select 1 from public.level_sites h where h.floor_id = p_floor_id and h.starts_on > p_day) then
    return false;
  end if;
  delete from public.level_sites h where h.floor_id = p_floor_id and h.starts_on >= p_day;
  select * into v_before from public.level_sites h
   where h.floor_id = p_floor_id order by h.starts_on desc nulls last limit 1;
  if v_before.id is null or (v_before.belongs_to, v_before.named) is distinct from (p_site_id, p_named) then
    insert into public.level_sites (workspace_id, floor_id, starts_on, belongs_to, named)
    values (p_workspace_id, p_floor_id, case when v_before.id is not null then p_day end, p_site_id, p_named);
  end if;
  return true;
end;
$function$
