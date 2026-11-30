-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_mail_sender_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_row public.purchase_order_mail_settings;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'manageBilling')
             or public.has_permission(p_workspace_id, 'managePurchases')
             or public.has_permission(p_workspace_id, 'issueInvoices')) then
    raise exception 'not allowed to read this business''s e-mail sender' using errcode = '42501';
  end if;
  select * into v_row from public.purchase_order_mail_settings where workspace_id = p_workspace_id;
  if v_row.workspace_id is null then return null; end if;
  return jsonb_build_object('sender_email', v_row.sender_email, 'sender_name', v_row.sender_name,
                            'has_api_key', v_row.has_api_key, 'revision', v_row.revision);
end;
$function$
