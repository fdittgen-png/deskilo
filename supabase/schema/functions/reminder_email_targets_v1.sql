-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reminder_email_targets_v1(p_workspace_id uuid, p_invoice_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_on boolean;
  v_sender boolean;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  v_on := public.feature_effective(p_workspace_id, 'reminderEmail');
  v_sender := exists (select 1 from public.purchase_order_mail_settings m
                       where m.workspace_id = p_workspace_id and m.has_api_key);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'invoice_id', i.id,
             'available', v_on and v_sender and x.email is not null,
             'recipient', coalesce(x.email, ''),
             'reason', case
               when not v_on then 'feature_off'
               when x.email is null then 'no_address'
               when not v_sender then 'sender_not_configured'
               else '' end,
             'address_problem', coalesce(x.problem, ''),
             'last_send', (select public.reminder_email_send_json(s.id)
                             from public.reminder_email_sends s
                            where s.invoice_id = i.id
                            order by s.created_datetime desc, s.id
                            limit 1))
           order by i.id)
      from public.invoices i
      cross join lateral (select a.found ->> 'address' as email, a.found ->> 'problem' as problem
                            from (select public.invoice_customer_address(i.id) as found) a) x
     where i.workspace_id = p_workspace_id
       and i.id = any(coalesce(p_invoice_ids, '{}'::uuid[]))), '[]'::jsonb);
end;
$function$
