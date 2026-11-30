-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (accounting_maps.local_id; a backfill of it; save_accounting_map_v1 restated with the record's id; accounting_connection_json restated)
--
-- #4531 (FIN-07, #4500 package 4) -- the local side of an accounting map is a record of the business, and the stored key is derived from it.
--   * accounting_maps.local_id names the record a map stands for: for an account or an item map the book mapping (book_mappings.id) whose
--     role is the key; for a tax map the VAT rate (vat_rates.id); for a party map the member, site or supplier. It is no foreign key (it
--     points at four tables); the connection's JSON says what became of it (local_state): ok, retired (the rate is inactive, the member
--     is no longer active), gone (the record no longer exists), or unlinked (a map made before this file or by the typed-key door that no
--     record could be matched to). A map whose record is retired stays readable and is flagged until it is mapped again.
--   * save_accounting_map_v1 takes p_local_id: the server derives map_key from the record (accounting_map_local_key) and refuses a record
--     that is not the business's (DKA03) or a book mapping the business's chart does not carry (DKA04, map_account_unknown): a map must point
--     at an account, an incomplete map never sits silently. The tax key is `VAT|<country>|<treatment>|<percent>|<version>`: the country of the
--     business, the treatment of the rate's category, its percent without trailing zeros, and the year its rate row starts in; for the rate in
--     force on p_on, following the rate's versions (supersedes_id), so a rate whose percent changes keeps its map (accounting_tax_key_at).
--   * COMPATIBILITY, dropped with the next major version: a typed p_key (an app that has not been updated) is still accepted where it can be
--     checked -- an account or item key only where the business's chart carries that role, a party key where the party is the business's, a
--     tax key by its shape -- and the record is matched from it. An account or item key that no book mapping carries is DKA04.
--   * Existing maps are matched to the record their key names; the others are left unlinked. Nothing stored is rewritten but local_id.
-- A refusal carries DKA03 (a key or record that is not the business's) or DKA04 (no account behind the role).

-- audience: all row readers
alter table public.accounting_maps add column if not exists local_id uuid;
-- a compiled form of the stamp function cached earlier in the session rebuilds a row without the new column
alter function public.system_columns_stamp() cost 100;

-- ── the tax key of a rate, at a day ─────────────────────────────────────────────────────────────────────
-- The rate row of the lineage of [p_rate_id] (its versions, linked by supersedes_id) in force on [p_on], else the row itself.
create or replace function public.accounting_tax_rate_at(p_rate_id uuid, p_on date)
returns public.vat_rates language sql stable security definer set search_path = public as $fn$
  with recursive lineage(id) as (
    select r.id from public.vat_rates r where r.id = p_rate_id
    union
    select r.id from public.vat_rates r join lineage l on r.supersedes_id = l.id or r.id = (select x.supersedes_id from public.vat_rates x where x.id = l.id)
  )
  select v.* from public.vat_rates v
   where v.id in (select id from lineage)
     and (p_on is null or (v.valid_from <= p_on and (v.valid_to is null or p_on <= v.valid_to)))
   order by (v.id = p_rate_id) desc, v.valid_from desc
   limit 1;
$fn$;
revoke execute on function public.accounting_tax_rate_at(uuid, date) from public, anon, authenticated;

create or replace function public.accounting_tax_key_at(p_workspace_id uuid, p_rate_id uuid, p_on date)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  r public.vat_rates;
  v_country text;
  v_treatment text;
  v_percent text;
begin
  select * into r from public.accounting_tax_rate_at(p_rate_id, p_on);
  if r.id is null or r.workspace_id <> p_workspace_id then
    raise exception 'this rate is not of this space' using errcode = 'DKA03';
  end if;
  select upper(w.country_code) into v_country from public.workspaces w where w.id = p_workspace_id;
  v_treatment := case r.category
    when 'S' then case when r.percent > 0 then 'taxed' else 'zeroRated' end
    when 'Z' then 'zeroRated'
    when 'E' then 'exempt'
    else 'outOfScope' end;
  v_percent := case when v_treatment = 'taxed' then regexp_replace(regexp_replace(r.percent::text, '(\.[0-9]*?)0+$', '\1'), '\.$', '') else '0' end;
  return 'VAT|' || v_country || '|' || v_treatment || '|' || v_percent || '|' || extract(year from r.valid_from)::int::text;
end;
$fn$;
revoke execute on function public.accounting_tax_key_at(uuid, uuid, date) from public, anon, authenticated;

-- ── the key of a local record ────────────────────────────────────────────────────────────────────────────
-- account and item: the book mapping's role; tax: the rate's component key on [p_on]; party: the record's kind and id.
create or replace function public.accounting_map_local_key(p_workspace_id uuid, p_connection_id uuid, p_kind text, p_local_id uuid, p_on date)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_role text;
begin
  if p_kind in ('account', 'item') then
    select m.role into v_role from public.book_mappings m
      join public.accounting_connections c on c.id = p_connection_id
     where m.id = p_local_id and m.workspace_id = p_workspace_id and m.issuer_site_id = c.issuer_site_id;
    if v_role is null then
      raise exception 'no account of the chart is behind this role' using errcode = 'DKA04', detail = 'map_account_unknown';
    end if;
    return v_role;
  elsif p_kind = 'tax' then
    return public.accounting_tax_key_at(p_workspace_id, p_local_id, p_on);
  elsif p_kind = 'party' then
    if exists (select 1 from public.members m where m.id = p_local_id and m.workspace_id = p_workspace_id) then
      return 'member:' || p_local_id;
    elsif exists (select 1 from public.sites s where s.id = p_local_id and s.workspace_id = p_workspace_id) then
      return 'site:' || p_local_id;
    elsif exists (select 1 from public.suppliers s where s.id = p_local_id and s.workspace_id = p_workspace_id) then
      return 'supplier:' || p_local_id;
    end if;
    raise exception 'this party is not of this space' using errcode = 'DKA03';
  end if;
  raise exception 'not a map kind: %', p_kind using errcode = 'DKA03';
end;
$fn$;
revoke execute on function public.accounting_map_local_key(uuid, uuid, text, uuid, date) from public, anon, authenticated;

-- ── what became of the record a map stands for ───────────────────────────────────────────────────────────
create or replace function public.accounting_map_local_state(p_workspace_id uuid, p_kind text, p_local_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select case
    when p_local_id is null then 'unlinked'
    when p_kind in ('account', 'item') then
      case when exists (select 1 from public.book_mappings m where m.id = p_local_id and m.workspace_id = p_workspace_id) then 'ok' else 'gone' end
    when p_kind = 'tax' then
      coalesce((select case when v.active then 'ok' else 'retired' end from public.vat_rates v where v.id = p_local_id and v.workspace_id = p_workspace_id), 'gone')
    when p_kind = 'party' then
      coalesce(
        (select case when m.status = 'active' then 'ok' else 'retired' end from public.members m where m.id = p_local_id and m.workspace_id = p_workspace_id),
        (select 'ok' from public.sites s where s.id = p_local_id and s.workspace_id = p_workspace_id),
        (select 'ok' from public.suppliers s where s.id = p_local_id and s.workspace_id = p_workspace_id),
        'gone')
    else 'unlinked' end;
$fn$;
revoke execute on function public.accounting_map_local_state(uuid, text, uuid) from public, anon, authenticated;

-- restates 0644 (accounting_connection_json): each map says which record it stands for and what became of it
do $json$
declare
  v_def text := pg_get_functiondef('public.accounting_connection_json(public.accounting_connections)'::regprocedure);
  v_old text := $a$'remote_code', m.remote_code, 'remote_name', m.remote_name)$a$;
begin
  if length(v_def) - length(replace(v_def, v_old, '')) <> length(v_old) then
    raise exception '1029: the map columns are not found exactly once' using errcode = 'P0001';
  end if;
  v_def := replace(v_def, v_old,
    $a$'remote_code', m.remote_code, 'remote_name', m.remote_name,
                         'local_id', m.local_id, 'local_state', public.accounting_map_local_state(m.workspace_id, m.map_kind, m.local_id))$a$);
  execute v_def;
end
$json$;

-- ── saving a map ────────────────────────────────────────────────────────────────────────────────────────
-- restates 0595 (save_accounting_map_v1): the record's id, from which the key is derived; the typed key stays as the compatibility door
drop function if exists public.save_accounting_map_v1(uuid, text, text, text, text, text);
create or replace function public.save_accounting_map_v1(
  p_connection_id uuid, p_kind text, p_key text, p_remote_id text, p_remote_code text, p_remote_name text,
  p_local_id uuid default null, p_on date default null
) returns jsonb language plpgsql security definer set search_path = public as $fn$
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
$fn$;
revoke execute on function public.save_accounting_map_v1(uuid, text, text, text, text, text, uuid, date) from public, anon;
grant execute on function public.save_accounting_map_v1(uuid, text, text, text, text, text, uuid, date) to authenticated;

-- ── the maps that exist are matched to their record ───────────────────────────────────────────────────
-- party: the key carries the id. account and item: the book mapping of the connection's issuer whose role is the key (the latest one). tax: the
-- rate of the business whose key, on the day the map was made, is the map's (the active one, the latest).
update public.accounting_maps m
   set local_id = split_part(m.map_key, ':', 2)::uuid
 where m.map_kind = 'party' and m.local_id is null
   and (exists (select 1 from public.members x where x.id = split_part(m.map_key, ':', 2)::uuid and x.workspace_id = m.workspace_id)
        or exists (select 1 from public.sites x where x.id = split_part(m.map_key, ':', 2)::uuid and x.workspace_id = m.workspace_id)
        or exists (select 1 from public.suppliers x where x.id = split_part(m.map_key, ':', 2)::uuid and x.workspace_id = m.workspace_id));

update public.accounting_maps m
   set local_id = (select x.id from public.book_mappings x
                    where x.workspace_id = m.workspace_id and x.role = m.map_key
                      and x.issuer_site_id = (select c.issuer_site_id from public.accounting_connections c where c.id = m.connection_id)
                    order by x.effective_from desc limit 1)
 where m.map_kind in ('account', 'item') and m.local_id is null;

update public.accounting_maps m
   set local_id = r.id
  from (select distinct on (mm.id) mm.id as map_id, v.id
          from public.accounting_maps mm
          join public.vat_rates v on v.workspace_id = mm.workspace_id
         where mm.map_kind = 'tax' and mm.local_id is null
           and public.accounting_tax_key_at(mm.workspace_id, v.id, mm.created_datetime::date) = mm.map_key
         order by mm.id, v.active desc, v.valid_from desc) r
 where r.map_id = m.id;

select public.set_deskilo_schema_version(1029);
