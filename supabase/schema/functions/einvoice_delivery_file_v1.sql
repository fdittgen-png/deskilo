-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_delivery_file_v1(p_delivery_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_doc public.einvoice_deliveries;
begin
  select * into v_doc from public.einvoice_deliveries where id = p_delivery_id;
  if v_doc.id is null or public.mcp_is_delegated() or not public.has_permission(v_doc.workspace_id, 'viewFinances') then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  -- encode breaks its lines, and a strict base64 reader refuses a line break
  return jsonb_build_object('file_name', v_doc.file_name, 'file_type', v_doc.file_type,
    'content_base64', translate(encode(v_doc.source_bytes, 'base64'), E'\n', ''), 'source_xml', v_doc.source_xml);
end;
$function$
