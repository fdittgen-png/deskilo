-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_place_spot(p_workspace_id uuid, p_kind text, p_id uuid, OUT ids uuid[], OUT names text[], OUT spot text[])
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_kind text := p_kind;
  v_at uuid := p_id;
  v_name text;
  v_rank text;
  v_up uuid;
begin
  while v_at is not null loop
    case v_kind
      when 'seat' then
        select s.name, lpad(s.y::text, 10, '0') || lpad(s.x::text, 10, '0'), s.desk_id into v_name, v_rank, v_up
          from public.seats s where s.id = v_at and s.workspace_id = p_workspace_id;
      when 'desk' then
        select d.name, lpad(d.y::text, 10, '0') || lpad(d.x::text, 10, '0'), d.office_id into v_name, v_rank, v_up
          from public.desks d where d.id = v_at and d.workspace_id = p_workspace_id;
      when 'office' then
        select o.name, lpad(o.y::text, 10, '0') || lpad(o.x::text, 10, '0'), o.level_id into v_name, v_rank, v_up
          from public.offices o where o.id = v_at and o.workspace_id = p_workspace_id;
      when 'level' then
        -- a sort order may be negative
        select l.name, lpad((l.sort_order + 2147483648)::text, 10, '0'), coalesce(l.site_id, (public.default_site(p_workspace_id)).id)
          into v_name, v_rank, v_up from public.levels l where l.id = v_at and l.workspace_id = p_workspace_id;
      when 'site' then
        select s.name, case when s.is_default then '0' else '1' end || lpad((s.sort_order + 2147483648)::text, 10, '0') || s.name, null
          into v_name, v_rank, v_up from public.sites s where s.id = v_at and s.workspace_id = p_workspace_id;
      else
        return;
    end case;
    if v_name is null then return; end if;
    ids := v_at || ids;
    names := v_name || names;
    spot := (v_rank || v_at::text) || spot;
    v_at := v_up;
    v_kind := case v_kind when 'seat' then 'desk' when 'desk' then 'office' when 'office' then 'level' else 'site' end;
  end loop;
end;
$function$
