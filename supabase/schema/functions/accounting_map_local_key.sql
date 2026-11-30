-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_map_local_key(p_workspace_id uuid, p_connection_id uuid, p_kind text, p_local_id uuid, p_on date)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_role text;
begin
  if p_kind in ('account', 'item') then
    select m.role into v_role from public.book_mappings m
      join public.accounting_connections c on c.id = p_connection_id
     where m.id = p_local_id and m.workspace_id = p_workspace_id and m.issuer_site_id = c.issuer_site_id;
    if v_role is null then
      raise exception 'no account of the chart is behind this role' using errcode = 'DKA04', detail = 'map_account_unknown';
    end if;
    return v_role;
  elsif p_kind = 'tax' then
    return public.accounting_tax_key_at(p_workspace_id, p_local_id, p_on);
  elsif p_kind = 'party' then
    if exists (select 1 from public.members m where m.id = p_local_id and m.workspace_id = p_workspace_id) then
      return 'member:' || p_local_id;
    elsif exists (select 1 from public.sites s where s.id = p_local_id and s.workspace_id = p_workspace_id) then
      return 'site:' || p_local_id;
    elsif exists (select 1 from public.suppliers s where s.id = p_local_id and s.workspace_id = p_workspace_id) then
      return 'supplier:' || p_local_id;
    end if;
    raise exception 'this party is not of this space' using errcode = 'DKA03';
  end if;
  raise exception 'not a map kind: %', p_kind using errcode = 'DKA03';
end;
$function$
