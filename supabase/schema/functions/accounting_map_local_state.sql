-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_map_local_state(p_workspace_id uuid, p_kind text, p_local_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when p_local_id is null then 'unlinked'
    when p_kind in ('account', 'item') then
      case when exists (select 1 from public.book_mappings m where m.id = p_local_id and m.workspace_id = p_workspace_id) then 'ok' else 'gone' end
    when p_kind = 'tax' then
      coalesce((select case when v.active then 'ok' else 'retired' end from public.vat_rates v where v.id = p_local_id and v.workspace_id = p_workspace_id), 'gone')
    when p_kind = 'party' then
      coalesce(
        (select case when m.status = 'active' then 'ok' else 'retired' end from public.members m where m.id = p_local_id and m.workspace_id = p_workspace_id),
        (select 'ok' from public.sites s where s.id = p_local_id and s.workspace_id = p_workspace_id),
        (select 'ok' from public.suppliers s where s.id = p_local_id and s.workspace_id = p_workspace_id),
        'gone')
    else 'unlinked' end;
$function$
