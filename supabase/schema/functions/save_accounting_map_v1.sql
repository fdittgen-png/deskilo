-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_accounting_map_v1(p_connection_id uuid, p_kind text, p_key text, p_remote_id text, p_remote_code text, p_remote_name text, p_local_id uuid DEFAULT NULL::uuid, p_on date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.accounting_connections;
  v_key text := btrim(coalesce(p_key, ''));
  v_local uuid := p_local_id;
  v_party uuid;
begin
  select * into c from public.accounting_connections where id = p_connection_id;
  if c.id is null then raise exception 'unknown connection' using errcode = 'P0002'; end if;
  perform public.accounting_connector_actor(c.workspace_id, 'manageBilling');
  if c.revoked_at is not null then raise exception 'this connection was revoked' using errcode = 'DKA02'; end if;
  if p_kind not in ('account', 'tax', 'party', 'item') then
    raise exception 'not a map kind: %', p_kind using errcode = 'DKA03';
  end if;
  if v_local is not null then
    -- the record is picked: the key is derived from it, never typed
    v_key := public.accounting_map_local_key(c.workspace_id, c.id, p_kind, v_local, p_on);
  else
    -- COMPATIBILITY (dropped with the next major version): a typed key
    if not public.accounting_map_key_valid(p_kind, v_key) then
      raise exception 'not a % key: %', p_kind, v_key using errcode = 'DKA03';
    end if;
    if p_kind in ('account', 'item') then
      select m.id into v_local from public.book_mappings m
       where m.workspace_id = c.workspace_id and m.issuer_site_id = c.issuer_site_id and m.role = v_key order by m.effective_from desc limit 1;
      if v_local is null then
        raise exception 'no account of the chart is behind this role' using errcode = 'DKA04', detail = 'map_account_unknown';
      end if;
    elsif p_kind = 'party' then
      v_party := split_part(v_key, ':', 2)::uuid;
      if not (exists (select 1 from public.members m where m.id = v_party and m.workspace_id = c.workspace_id)
              or exists (select 1 from public.sites s where s.id = v_party and s.workspace_id = c.workspace_id)
              or exists (select 1 from public.suppliers s where s.id = v_party and s.workspace_id = c.workspace_id)) then
        raise exception 'this party is not of this space' using errcode = 'DKA03';
      end if;
      v_local := v_party;
    end if;
  end if;
  if btrim(coalesce(p_remote_id, '')) = '' and btrim(coalesce(p_remote_code, '')) = '' then
    raise exception 'name the remote account, code or id' using errcode = 'DKA03';
  end if;
  insert into public.accounting_maps
    (workspace_id, connection_id, map_kind, map_key, remote_id, remote_code, remote_name, local_id)
  values (c.workspace_id, c.id, p_kind, v_key, btrim(coalesce(p_remote_id, '')),
          btrim(coalesce(p_remote_code, '')), btrim(coalesce(p_remote_name, '')), v_local)
  on conflict (connection_id, map_kind, map_key) do update
    set remote_id = excluded.remote_id, remote_code = excluded.remote_code, remote_name = excluded.remote_name, local_id = excluded.local_id;
  select * into c from public.accounting_connections where id = c.id;
  return public.accounting_connection_json(c);
end;
$function$
