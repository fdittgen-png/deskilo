-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_contact_save_v2(p_workspace_id uuid, p_contact_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_columns text[] := array['name', 'role_id', 'email', 'phone', 'note', 'preferred'];
  v_digest text;
  v_done jsonb;
  v_row public.supplier_contacts;
  v_supplier uuid;
  v_held jsonb;
  v_was jsonb;
  v_will jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  perform public.seen_changes_check(p_seen, p_changes, case when p_contact_id is null then v_columns || array['supplier_id'] else v_columns end,
                                    '{}'::jsonb, p_contact_id is null);
  v_digest := md5(coalesce(p_contact_id::text, '') || '|' || p_seen::text || '|' || p_changes::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_contact_save_seen', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  begin
    v_supplier := case when p_contact_id is null then nullif(p_changes ->> 'supplier_id', '')::uuid
      else (select c.supplier_id from public.supplier_contacts c where c.id = p_contact_id and c.workspace_id = p_workspace_id) end;
    v_was := public.supplier_contact_compared(p_seen);
    v_will := public.supplier_contact_compared(p_changes);
  exception when data_exception then
    raise exception 'a value of the contact is not valid' using errcode = 'DKX02', detail = 'value_malformed';
  end;
  -- the supplier first: which of its contacts is the preferred one is a value of all of them
  perform 1 from public.suppliers s where s.id = v_supplier and s.workspace_id = p_workspace_id for update;
  if p_contact_id is not null then
    select * into v_row from public.supplier_contacts c where c.id = p_contact_id and c.workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'unknown supplier contact' using errcode = 'DKX02', detail = 'contact_unknown';
    end if;
    v_held := to_jsonb(v_row);
    v_was := public.supplier_contact_compared(v_held || p_seen);
    v_will := public.supplier_contact_compared(v_held || p_changes);
    perform public.moved_values_refuse(p_workspace_id, v_columns, '{}'::jsonb, v_held, v_was, v_will, public.supplier_contact_compared(v_held),
      jsonb_build_object('role_id', (select coalesce(nullif(r.label, ''), r.code) from public.supplier_contact_roles r where r.id = v_row.role_id)));
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_contact_save_seen', v_digest,
    public.supplier_contact_put(p_workspace_id, v_row, v_supplier,
      (select jsonb_object_agg(k, v_will -> k) from jsonb_object_keys(p_changes) k where k <> 'supplier_id')));
end;
$function$
