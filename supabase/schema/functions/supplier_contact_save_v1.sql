-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_contact_save_v1(p_workspace_id uuid, p_request_id uuid, p_contact jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.supplier_contacts;
  v_supplier uuid;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  if p_contact is null or jsonb_typeof(p_contact) <> 'object' then
    raise exception 'a supplier contact is an object' using errcode = 'DKX02', detail = 'contact_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_contact::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_contact_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_contact ->> 'id', '') is not null then
    select * into v_row from public.supplier_contacts where id = (p_contact ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'unknown supplier contact' using errcode = 'DKX02', detail = 'contact_unknown';
    end if;
    v_supplier := v_row.supplier_id;
  else
    v_supplier := nullif(p_contact ->> 'supplier_id', '')::uuid;
  end if;
  v_out := public.supplier_contact_put(p_workspace_id, v_row, v_supplier, p_contact);
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_contact_save', v_digest, v_out);
end;
$function$
