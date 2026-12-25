-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_originals_v1(p_workspace_id uuid, p_after_table text DEFAULT NULL::text, p_after_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 500)
 RETURNS TABLE(record_table text, record_id uuid, kind text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'the originals are listed for whoever exports the data of the business' using errcode = 'DKN01';
  end if;
  return query
  select o.t, o.id, o.k
    from (select 'einvoice_deliveries' collate "C" as t, d.id, d.file_type as k from public.einvoice_deliveries d
           where d.workspace_id = p_workspace_id and d.source_bytes is not null
          union all
          select 'einvoice_inbox' collate "C", i.id, 'xml' from public.einvoice_inbox i where i.workspace_id = p_workspace_id and i.source_xml is not null) o
   where p_after_table is null or p_after_id is null or (o.t, o.id) > (p_after_table, p_after_id)
   order by o.t, o.id
   limit least(greatest(coalesce(p_limit, 500), 1), 1000);
end;
$function$
