-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_supplier_terms_v2(p_workspace_id uuid, p_supplier_id uuid, p_request_id uuid, p_seen jsonb, p_changes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_columns constant text[] := array['order_currency', 'payment_term_profile_id', 'payment_term_days', 'order_lead_days'];
  v_digest text;
  v_done jsonb;
  v_row public.suppliers;
  v_held jsonb;
  v_was jsonb;
  v_will jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  perform public.seen_changes_check(p_seen, p_changes, v_columns, '{}'::jsonb, false);
  v_digest := md5(coalesce(p_supplier_id::text, '') || '|' || p_seen::text || '|' || p_changes::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_terms_save_seen', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  select * into v_row from public.suppliers s where s.id = p_supplier_id and s.workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'unknown supplier' using errcode = 'DKX02', detail = 'supplier_unknown';
  end if;
  v_held := to_jsonb(v_row);
  begin
    v_was := public.supplier_compared(v_held || p_seen);
    v_will := public.supplier_compared(v_held || p_changes);
  exception when data_exception then
    raise exception 'a term is not a number or an id' using errcode = 'DKX02', detail = 'value_malformed';
  end;
  perform public.moved_values_refuse(p_workspace_id, v_columns, '{}'::jsonb, v_held, v_was, v_will, public.supplier_compared(v_held),
    jsonb_build_object('payment_term_profile_id',
      (select coalesce(nullif(p.label, ''), p.code) from public.payment_term_profiles p where p.id = v_row.payment_term_profile_id)));
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_terms_save_seen', v_digest,
    public.supplier_terms_put(v_row, (select jsonb_object_agg(k, v_will -> k) from jsonb_object_keys(p_changes) k)));
end;
$function$
