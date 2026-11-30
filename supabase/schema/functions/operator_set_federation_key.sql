-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_set_federation_key(p_peer uuid, p_direction text, p_purpose text, p_key_id text, p_secret text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_replaced public.federation_keys;
  v_secret_id uuid;
  v_to_enrolled boolean;
begin
  perform pg_advisory_xact_lock(hashtextextended('federation_keys', 2562));
  if p_peer is null or p_peer = public.installation_id() then
    raise exception 'a federation key names another installation' using errcode = '22023';
  end if;
  if p_direction is null or p_direction not in ('outbound', 'inbound')
     or p_purpose is null or p_purpose not in ('identity_status', 'membership_fact') then
    raise exception 'a federation key is outbound or inbound, for identity_status or membership_fact'
      using errcode = '22023';
  end if;
  if p_key_id is null or p_key_id !~ '^[A-Za-z0-9._-]{1,64}$' then
    raise exception 'a key id is 1..64 letters, digits, dots, dashes or underscores'
      using errcode = '22023';
  end if;
  -- HMAC-SHA256 wants a key at least as long as its output.
  if p_secret is null or octet_length(p_secret) < 32 then
    raise exception 'a federation key has at least 32 bytes' using errcode = '22023';
  end if;
  -- The peer is an enrolled workspace installation when P talks to it:
  -- statuses out, facts in. Otherwise the peer is this installation's
  -- personal home: statuses in, facts out.
  v_to_enrolled := (p_purpose = 'identity_status') = (p_direction = 'outbound');
  if v_to_enrolled and not exists (
       select 1 from public.enrolled_installations
        where installation_id = p_peer and enabled) then
    raise exception 'this key is for an enrolled installation in force' using errcode = '55000';
  end if;
  if not v_to_enrolled and not exists (
       select 1 from public.identity_authority where kind = 'oidc') then
    raise exception 'this key is for the identity authority this installation trusts'
      using errcode = '55000';
  end if;
  if p_purpose = 'membership_fact' and p_direction = 'outbound' then
    if not exists (select 1 from public.installation_identity where personal_home_kind = 'endpoint') then
      raise exception 'membership facts go to a personal home this installation names'
        using errcode = '55000';
    end if;
    if exists (select 1 from public.federation_keys
                where direction = 'outbound' and purpose = 'membership_fact'
                  and retired_at is null and peer_installation_id <> p_peer) then
      raise exception 'membership facts go to one personal home: retire the other key first'
        using errcode = '55000';
    end if;
  end if;
  if exists (select 1 from public.federation_keys
              where peer_installation_id = p_peer and direction = p_direction
                and purpose = p_purpose and key_id = p_key_id) then
    raise exception 'key id % was used already: rotate to a new id', p_key_id
      using errcode = '23505';
  end if;
  update public.federation_keys set retired_at = now()
   where peer_installation_id = p_peer and direction = p_direction
     and purpose = p_purpose and retired_at is null
  returning * into v_replaced;
  if v_replaced.vault_secret_id is not null then
    delete from vault.secrets where id = v_replaced.vault_secret_id;
  end if;
  v_secret_id := vault.create_secret(p_secret,
    format('deskilo_federation_%s_%s_%s_%s', p_purpose, p_direction, p_peer, p_key_id),
    'DesKilo federation key');
  insert into public.federation_keys
    (peer_installation_id, direction, purpose, key_id, vault_secret_id)
  values (p_peer, p_direction, p_purpose, p_key_id, v_secret_id);
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'federation_key_set', 'operator',
          jsonb_build_object('peer_installation_id', p_peer, 'direction', p_direction,
            'purpose', p_purpose, 'key_id', p_key_id, 'replaced', v_replaced.key_id));
  return jsonb_build_object('key_id', p_key_id, 'replaced', v_replaced.key_id);
end;
$function$
