-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_email_state_v1(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_customer jsonb;
  v_recipient text;
  v_on boolean;
  v_sender boolean;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_invoice.id is null then raise exception 'unknown invoice' using errcode = '22023'; end if;
  v_on := public.feature_effective(p_workspace_id, 'invoiceEmail');
  v_sender := exists (select 1 from public.purchase_order_mail_settings m
                       where m.workspace_id = p_workspace_id and m.has_api_key);
  v_customer := public.invoice_customer_address(p_invoice_id);
  v_recipient := v_customer ->> 'address';
  return jsonb_build_object(
    'available', v_on and v_sender and v_recipient is not null and v_invoice.voided_at is null,
    'recipient', coalesce(v_recipient, ''),
    'reason', case
      when not v_on then 'feature_off'
      when v_invoice.voided_at is not null then 'voided'
      when v_recipient is null then 'no_address'
      when not v_sender then 'sender_not_configured'
      else '' end,
    'address_problem', coalesce(v_customer ->> 'problem', ''),
    'sends', coalesce((select jsonb_agg(public.invoice_email_send_json(s.id)
                                        order by s.created_datetime desc, s.id)
                         from public.invoice_email_sends s
                        where s.invoice_id = p_invoice_id), '[]'::jsonb));
end;
$function$
