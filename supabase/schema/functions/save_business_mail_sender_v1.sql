-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_business_mail_sender_v1(p_workspace_id uuid, p_sender_email text, p_sender_name text, p_api_key text, p_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_email text := btrim(coalesce(p_sender_email, ''));
  v_name text := btrim(coalesce(p_sender_name, ''));
  v_key text := nullif(btrim(coalesce(p_api_key, '')), '');
  v_row public.purchase_order_mail_settings;
  v_secret uuid;
  v_secret_name text := public.purchase_order_mail_secret_name(p_workspace_id);
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'not allowed to configure how this business sends its e-mail' using errcode = '42501';
  end if;
  if not (public.feature_effective(p_workspace_id, 'purchaseOrders')
          or public.feature_effective(p_workspace_id, 'reminderEmail')
          or public.feature_effective(p_workspace_id, 'invoiceEmail')) then
    raise exception 'nothing in this business sends e-mail' using errcode = '42501';
  end if;
  if v_email !~ '^[^\s@<>",;()\[\]\\]+@[^\s@<>",;()\[\]\\]+\.[^\s@<>",;()\[\]\\]+$' or v_email ~ '[\r\n]' or char_length(v_email) > 254 then
    raise exception 'the sender is not an e-mail address' using errcode = '22023';
  end if;
  if v_name ~ '[\r\n<>"]' or char_length(v_name) > 120 then
    raise exception 'the sender''s name holds characters a mail header cannot carry' using errcode = '22023';
  end if;
  if v_key is not null and (v_key !~ '^[A-Za-z0-9_\-]{8,200}$') then
    raise exception 'this is not an API key' using errcode = '22023';
  end if;
  select * into v_row from public.purchase_order_mail_settings
   where workspace_id = p_workspace_id for update;
  if v_row.workspace_id is not null and v_row.revision <> coalesce(p_revision, -1) then
    raise exception 'stale revision' using errcode = '40001';
  end if;
  if v_row.workspace_id is null and v_key is null then
    raise exception 'the first configuration brings its API key' using errcode = '22023';
  end if;
  if v_key is not null then
    select id into v_secret from vault.secrets where name = v_secret_name;
    if v_secret is null then
      perform vault.create_secret(v_key, v_secret_name, 'DesKilo business mail API key');
    else
      perform vault.update_secret(v_secret, v_key);
    end if;
  end if;
  insert into public.purchase_order_mail_settings (workspace_id, sender_email, sender_name, has_api_key)
  values (p_workspace_id, v_email, v_name, true)
  on conflict (workspace_id) do update
    set sender_email = excluded.sender_email, sender_name = excluded.sender_name,
        has_api_key = true, revision = public.purchase_order_mail_settings.revision + 1
  returning * into v_row;
  return jsonb_build_object('sender_email', v_row.sender_email, 'sender_name', v_row.sender_name,
                            'has_api_key', v_row.has_api_key, 'revision', v_row.revision);
end;
$function$
