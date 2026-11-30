-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_contact_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.supplier_contacts;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_contact_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.supplier_contacts where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'unknown supplier contact' using errcode = 'DKX02', detail = 'contact_unknown';
  end if;
  -- a retired contact is no longer the preferred one; bringing it back does not make it so
  update public.supplier_contacts
     set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end,
         preferred = case when coalesce(p_retired, true) then false else preferred end
   where id = v_row.id returning * into v_row;
  v_out := jsonb_build_object('id', v_row.id, 'retired', v_row.retired_at is not null, 'preferred', v_row.preferred);
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_contact_retire', v_digest, v_out);
end;
$function$
