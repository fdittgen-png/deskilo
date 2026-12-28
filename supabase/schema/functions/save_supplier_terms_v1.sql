-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_supplier_terms_v1(p_workspace_id uuid, p_request_id uuid, p_supplier_id uuid, p_terms jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.suppliers;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  if p_terms is null or jsonb_typeof(p_terms) <> 'object' then
    raise exception 'the terms of a supplier are an object' using errcode = 'DKX02', detail = 'terms_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_supplier_id::text, '') || '|' || p_terms::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_terms_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.suppliers where id = p_supplier_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'unknown supplier' using errcode = 'DKX02', detail = 'supplier_unknown';
  end if;
  v_out := public.supplier_terms_put(v_row, p_terms);
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_terms_save', v_digest, v_out);
end;
$function$
