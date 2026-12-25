-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_inbox_file_v1(p_inbox_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_entry public.einvoice_inbox;
begin
  select * into v_entry from public.einvoice_inbox where id = p_inbox_id;
  if v_entry.id is null or v_entry.source_xml is null or not public.einvoice_may_read_original(v_entry.workspace_id) then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('kind', 'xml', 'syntax', v_entry.syntax, 'source_xml', v_entry.source_xml);
end;
$function$
