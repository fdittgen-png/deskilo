-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_retire_federation_key(p_peer uuid, p_direction text, p_purpose text, p_key_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_key public.federation_keys;
begin
  perform pg_advisory_xact_lock(hashtextextended('federation_keys', 2562));
  select * into v_key from public.federation_keys
   where peer_installation_id = p_peer and direction = p_direction
     and purpose = p_purpose and key_id = p_key_id;
  if v_key.key_id is null then
    raise exception 'no such federation key' using errcode = 'P0002';
  end if;
  if v_key.retired_at is not null then
    return jsonb_build_object('key_id', p_key_id, 'unchanged', true);
  end if;
  update public.federation_keys set retired_at = now()
   where peer_installation_id = p_peer and direction = p_direction
     and purpose = p_purpose and key_id = p_key_id;
  delete from vault.secrets where id = v_key.vault_secret_id;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'federation_key_retired', 'operator',
          jsonb_build_object('peer_installation_id', p_peer, 'direction', p_direction,
            'purpose', p_purpose, 'key_id', p_key_id));
  return jsonb_build_object('key_id', p_key_id, 'unchanged', false);
end;
$function$
