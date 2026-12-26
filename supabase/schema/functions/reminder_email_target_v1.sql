-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reminder_email_target_v1(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_customer jsonb;
  v_recipient text;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_invoice.id is null then raise exception 'unknown invoice' using errcode = '22023'; end if;
  v_customer := public.invoice_customer_address(p_invoice_id);
  v_recipient := v_customer ->> 'address';
  return jsonb_build_object(
    'available', public.feature_effective(p_workspace_id, 'reminderEmail')
                 and v_recipient is not null
                 and exists (select 1 from public.purchase_order_mail_settings m
                              where m.workspace_id = p_workspace_id and m.has_api_key),
    'recipient', coalesce(v_recipient, ''),
    'reason', case
      when not public.feature_effective(p_workspace_id, 'reminderEmail') then 'feature_off'
      when v_recipient is null then 'no_address'
      when not exists (select 1 from public.purchase_order_mail_settings m
                        where m.workspace_id = p_workspace_id and m.has_api_key) then 'sender_not_configured'
      else '' end,
    'address_problem', coalesce(v_customer ->> 'problem', ''));
end;
$function$
