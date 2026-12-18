-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_key_store_v1(p_workspace_id uuid, p_public_key text, p_private_key text, p_rotate boolean DEFAULT false)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
declare
  v_id uuid;
  v_secret uuid;
  v_name text := public.counter_journal_key_secret_name(p_workspace_id);
begin
  perform pg_advisory_xact_lock(hashtextextended('counter_journal_key:' || p_workspace_id::text, 0));
  -- two first provisionings at once: the first key stays, the second is answered with it
  select k.id into v_id from public.counter_journal_keys k where k.workspace_id = p_workspace_id and k.retired_at is null;
  if v_id is not null and not coalesce(p_rotate, false) then
    return v_id;
  end if;
  -- a replaced key keeps its public row for ever: what it signed stays verifiable. The clock, not the transaction's
  -- start, dates both: a key's rank follows its creation even when two are made in one transaction.
  update public.counter_journal_keys set retired_at = clock_timestamp() where workspace_id = p_workspace_id and retired_at is null;
  insert into public.counter_journal_keys (workspace_id, public_key, fingerprint, created_at)
  values (p_workspace_id, p_public_key, encode(extensions.digest(decode(p_public_key, 'base64'), 'sha256'), 'hex'), clock_timestamp())
  returning id into v_id;
  select id into v_secret from vault.secrets where name = v_name;
  if v_secret is null then
    perform vault.create_secret(p_private_key, v_name, 'DesKilo till journal signing key');
  else
    perform vault.update_secret(v_secret, p_private_key);
  end if;
  return v_id;
end;
$function$
