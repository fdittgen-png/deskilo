-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_customer_create_once(p_workspace uuid, p_party jsonb, p_request_id uuid, p_capacity text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
begin
  perform public.billing_manage_guard(p_workspace);
  if p_capacity is not null and not public.has_permission(p_workspace, 'issueInvoices') then
    raise exception 'setting the customer capacity needs the right to issue invoices' using errcode = 'DKN01';
  end if;
  v_done := public.command_request_begin(p_workspace, p_request_id, 'billing_customer_create',
    md5(jsonb_build_array(public.billing_party_clean(p_party), p_capacity)::text));
  if v_done is not null then return v_done; end if;
  if p_request_id::text is distinct from current_setting('deskilo.customer_from_file', true) then
    perform public.require_feature(p_workspace, 'billingCustomers');
  end if;
  return public.command_request_end(p_workspace, p_request_id,
    jsonb_build_object('id', public.billing_customer_create_v1(p_workspace, p_party, p_capacity)));
end;
$function$
