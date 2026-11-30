-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_mail_key_resolved(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_row public.purchase_order_mail_settings;
  v_key text;
begin
  select * into v_row from public.purchase_order_mail_settings where workspace_id = p_workspace_id;
  if v_row.workspace_id is null or not v_row.has_api_key then return null; end if;
  select decrypted_secret into v_key from vault.decrypted_secrets
   where name = public.purchase_order_mail_secret_name(p_workspace_id);
  if v_key is null then return null; end if;
  return jsonb_build_object('api_key', v_key, 'sender_email', v_row.sender_email,
                            'sender_name', v_row.sender_name);
end;
$function$
