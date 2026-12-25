-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new tables, new functions; an app of the last release sees nothing of them: receiving is off until it is turned on)
--
-- The invoices of a business's suppliers arrive from its French platform by themselves (AFNOR XP Z12-013, Flow Service).
--
--   * einvoice_deliveries: one row per document the platform handed over, with the original bytes as received and the
--     server's own SHA-256 over them, and beside a PDF the invoice's XML found inside it or made of it by the platform.
--     It waits, is filed in einvoice_inbox, is set aside, or cannot be read; the reason is a fixed key. No client writes
--     it, and the bytes and the XML come only through einvoice_delivery_file_v1.
--   * einvoice_receive_states: the job's state per business: the switch, the account it read, how far it has read, the
--     search it has not finished, its lease, failures and next attempt. No client reads or writes it.
--   * set_einvoice_receiving_v1 turns receiving on or off, einvoice_receiving_v1 says how it stands.
--   * An account serves one business: set_einvoice_credentials and set_einvoice_receiving_v1 refuse (DKI15) an account whose
--     address, client id and client secret another business of this installation is connected with.
--   * einvoice_receive_claim_v1, _known_v1, _opening_v1, _store_v1, _page_v1 and _finish_v1 serve the function
--     receive-e-invoice (the service role only). Whatever is written needs the live lease.
--   * record_einvoice_lookup_v1 keeps what the platform says of a sent document beside the receipt of its upload.
--   * einvoice_receive_tick is what the schedule runs, hourly at :13. While no business has receiving on it does nothing
--     at all; without the functions URL or the shared secret it does nothing and says so.
--
-- Operator, before the schedule does anything on a project: set the Edge secret EINVOICE_RECEIVE_SECRET and the Vault
-- secret deskilo_einvoice_receive_secret to the same value, and deploy receive-e-invoice.

-- ── the documents ───────────────────────────────────────────────────────────────────────────────────────

create table public.einvoice_deliveries (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  provider text not null check (provider in ('fr_pa')),
  account_hash text not null check (account_hash ~ '^[0-9a-f]{64}$'),
  flow_id text not null check (char_length(flow_id) between 1 and 64),
  document_hash text check (document_hash ~ '^[0-9a-f]{64}$'),
  file_name text not null default '' check (char_length(file_name) <= 255),
  file_type text check (file_type in ('xml', 'pdf')),
  source_bytes bytea check (octet_length(source_bytes) between 1 and 10485760),
  source_xml text check (char_length(source_xml) between 1 and 5000000),
  arrived_at timestamptz not null default now(),
  flow_updated_at timestamptz,
  state text not null default 'waiting' check (state in ('waiting', 'filed', 'set_aside', 'unreadable')),
  reason text check (reason ~ '^[a-z][a-z_]{0,39}$'),
  inbox_id uuid references public.einvoice_inbox(id),
  -- a flow id is the account's own: another platform may give the same one to another document
  unique (workspace_id, provider, account_hash, flow_id),
  -- the hash is of the bytes: both, or neither
  constraint einvoice_deliveries_hash_of_bytes check ((document_hash is null) = (source_bytes is null)),
  constraint einvoice_deliveries_filed_in_inbox check ((state = 'filed') = (inbox_id is not null)),
  constraint einvoice_deliveries_reason_given check ((state in ('set_aside', 'unreadable')) = (reason is not null)),
  constraint einvoice_deliveries_bytes_or_unreadable check (source_bytes is not null or state = 'unreadable'),
  -- an XML is its own data; a PDF waits only with what was found of its data
  constraint einvoice_deliveries_data_of_pdf check (source_xml is null or (file_type is not null and file_type = 'pdf')),
  constraint einvoice_deliveries_pdf_waits_with_data check (state <> 'waiting' or file_type is distinct from 'pdf' or source_xml is not null)
);
select public.ensure_system_columns('einvoice_deliveries');
select public.ensure_table_guards('public.einvoice_deliveries', array['viewFinances']);
create index einvoice_deliveries_waiting on public.einvoice_deliveries (workspace_id, state, arrived_at);
create index einvoice_deliveries_inbox on public.einvoice_deliveries (inbox_id) where inbox_id is not null;

-- A client reads every column but the files and the account's hash: a list of documents never carries their content.
revoke select on public.einvoice_deliveries from authenticated;
grant select (id, workspace_id, provider, flow_id, document_hash, file_name, file_type, arrived_at, flow_updated_at, state,
              reason, inbox_id, created_datetime, modified_datetime, company_id, site_id, created_by_user, modified_by_user)
  on public.einvoice_deliveries to authenticated;

comment on table public.einvoice_deliveries is
  'The documents a business''s e-invoicing platform handed over, each once, with the original as received. Written by the service role only.';
comment on column public.einvoice_deliveries.source_bytes is
  'The original as received; read through einvoice_delivery_file_v1. Null where nothing usable came: the state is then unreadable.';
comment on column public.einvoice_deliveries.source_xml is
  'The invoice''s XML of a PDF: attached to it, or made of it by the platform; read through einvoice_delivery_file_v1. Null for an XML, whose bytes are the invoice.';
comment on column public.einvoice_deliveries.account_hash is
  'SHA-256 of the base URL and the client id of the account the flow id belongs to, as in einvoice_receive_states.';
comment on column public.einvoice_deliveries.flow_updated_at is 'When the platform last changed the flow, by its own clock.';
comment on column public.einvoice_deliveries.reason is 'Why the document is set aside or unreadable: a fixed key the app puts in words.';

-- ── the job's state ─────────────────────────────────────────────────────────────────────────────────────

create table public.einvoice_receive_states (
  workspace_id uuid primary key references public.workspaces(id) on delete cascade,
  receiving boolean not null default false,
  receiving_since timestamptz,
  account_hash text check (account_hash ~ '^[0-9a-f]{64}$'),
  read_position timestamptz,
  search_cursor text check (char_length(search_cursor) between 1 and 2000),
  search_highest timestamptz,
  undelivered jsonb not null default '{}'::jsonb check (jsonb_typeof(undelivered) = 'object'),
  lease_token uuid,
  lease_until timestamptz,
  last_run uuid,
  last_attempt_at timestamptz,
  last_success_at timestamptz,
  failures integer not null default 0 check (failures >= 0),
  next_attempt_at timestamptz,
  last_error jsonb,
  last_result jsonb
);
select public.ensure_system_columns('einvoice_receive_states');
select public.ensure_table_guards('public.einvoice_receive_states', array['manageIntegrations']);
-- The policy above admits nobody by itself: no client role holds a privilege on the table.
revoke all on public.einvoice_receive_states from public, anon, authenticated;

comment on table public.einvoice_receive_states is
  'How receiving suppliers'' invoices stands per business: the switch, how far the account was read, the lease, failures and next attempt. Read through einvoice_receiving_v1.';
comment on column public.einvoice_receive_states.receiving_since is
  'When receiving was turned on last: of two businesses on one account, the one that had it first is read.';
comment on column public.einvoice_receive_states.account_hash is
  'SHA-256 of the base URL and the client id the position belongs to; another account starts from the beginning.';
comment on column public.einvoice_receive_states.undelivered is
  'Per flow id, in how many rounds the platform did not hand the document over, or its reading was begun and not ended.';

-- ── who may receive ─────────────────────────────────────────────────────────────────────────────────────

-- What keeps a business from receiving: 'feature_off', 'provider' (not the standard interface), 'incomplete' (one of its
-- four fields is missing), or null when nothing does. The switch, the claim and the schedule all ask this.
create or replace function public.einvoice_receive_obstacle(p_workspace_id uuid)
returns text language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_provider text;
  v_config jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'einvoiceCustomerDelivery') then return 'feature_off'; end if;
  select c.provider, c.config into v_provider, v_config from public.einvoice_credentials c
   where c.workspace_id = p_workspace_id;
  if v_provider is distinct from 'fr_pa' then return 'provider'; end if;
  if exists (select 1 from unnest(array['base_url', 'token_url', 'client_id', 'client_secret']) f(key)
              where btrim(coalesce(v_config ->> f.key, '')) = '') then
    return 'incomplete';
  end if;
  return null;
end;
$fn$;
revoke execute on function public.einvoice_receive_obstacle(uuid) from public, anon, authenticated;

-- ── one account, one business ───────────────────────────────────────────────────────────────────────────

-- The address of an account in one spelling: the host in small letters, without the port that https has anyway, without a
-- slash at the end. The path keeps its letters.
create or replace function public.einvoice_account_address(p_base_url text)
returns text language sql immutable set search_path = '' as $fn$
  select regexp_replace(lower(coalesce(substring(u from '^[^/]*//[^/]*'), '')), '^(https://.*):443$', '\1')
         || rtrim(coalesce(substring(u from '^[^/]*//[^/]*(/.*)$'), ''), '/')
    from btrim(p_base_url) u;
$fn$;
revoke execute on function public.einvoice_account_address(text) from public, anon, authenticated;

-- The other businesses connected to this account of the standard interface: the same address, client id and client secret,
-- all three. Their stored keys are resolved to compare them; nothing of a secret is kept.
create or replace function public.einvoice_same_account(p_workspace_id uuid, p_base_url text, p_client_id text, p_client_secret text)
returns setof uuid language sql stable security definer set search_path = '' as $fn$
  with near as materialized (
    select c.workspace_id from public.einvoice_credentials c
     where c.provider = 'fr_pa' and c.workspace_id <> p_workspace_id
       and btrim(c.config ->> 'client_id') = btrim(p_client_id)
       and public.einvoice_account_address(c.config ->> 'base_url') = public.einvoice_account_address(p_base_url))
  select n.workspace_id from near n
   where btrim(public.einvoice_credentials_resolved(n.workspace_id) -> 'config' ->> 'client_secret') = nullif(btrim(p_client_secret), '');
$fn$;
revoke execute on function public.einvoice_same_account(uuid, text, text, text) from public, anon, authenticated;

-- Refuses (DKI15) when, with p_config and p_provider saved over what is stored, the business would be connected to an
-- account another one is connected to. All three keys must be the same, so only somebody who holds them meets the
-- refusal, and it does not say which business it is. Writes nothing; two saves of one account wait for each other.
create or replace function public.einvoice_require_own_account(p_workspace_id uuid, p_provider text, p_config jsonb)
returns void language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_old jsonb;
  v_provider text;
  v_after jsonb;
begin
  select c.config, c.provider into v_old, v_provider from public.einvoice_credentials c
   where c.workspace_id = p_workspace_id for update;
  if coalesce(p_provider, v_provider) is distinct from 'fr_pa' then return; end if;
  v_after := coalesce(v_old, '{}'::jsonb) || p_config;
  -- a stored secret stays only while the connection stays at its addresses, as set_einvoice_credentials keeps it
  if not p_config ? 'client_secret' and v_after ? 'client_secret' and not exists (
       select 1 from jsonb_each(p_config) n
        where n.key ~ '^(customer_)?(endpoint|base_url|token_url|login_url)(_uat|_dev)?$' and n.value is distinct from v_old -> n.key) then
    v_after := v_after || jsonb_build_object('client_secret',
      public.einvoice_credentials_resolved(p_workspace_id) -> 'config' ->> 'client_secret');
  elsif not p_config ? 'client_secret' then
    return;
  end if;
  -- before the look: whoever saves the same account at this moment is seen, or waits until this save stands
  perform pg_advisory_xact_lock(hashtextextended('einvoice-account:' || coalesce(
    public.einvoice_account_address(v_after ->> 'base_url') || E'\n' || btrim(v_after ->> 'client_id'), ''), 0));
  if exists (select 1 from public.einvoice_same_account(
               p_workspace_id, v_after ->> 'base_url', v_after ->> 'client_id', v_after ->> 'client_secret')) then
    raise exception 'this account already serves another business' using errcode = 'DKI15', detail = 'account_taken';
  end if;
end;
$fn$;
revoke execute on function public.einvoice_require_own_account(uuid, text, jsonb) from public, anon, authenticated;

-- Whether another business that receives has the account of this one, and had receiving on before it.
create or replace function public.einvoice_read_by_another(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = '' cost 1000 as $fn$
  select exists (
    select 1
      from (select public.einvoice_credentials_resolved(p_workspace_id) -> 'config' as config) mine
     cross join lateral public.einvoice_same_account(
             p_workspace_id, mine.config ->> 'base_url', mine.config ->> 'client_id', mine.config ->> 'client_secret') o(id)
      join public.einvoice_receive_states other on other.workspace_id = o.id and other.receiving
      join public.einvoice_receive_states own on own.workspace_id = p_workspace_id
     where (other.receiving_since, other.workspace_id) < (own.receiving_since, own.workspace_id)
       and public.einvoice_receive_obstacle(o.id) is null);
$fn$;
revoke execute on function public.einvoice_read_by_another(uuid) from public, anon, authenticated;

-- Turns receiving on or off, for whoever manages the integrations. Off keeps how far the account was read and ends a
-- round under way: its lease is gone, so it writes nothing more.
create or replace function public.set_einvoice_receiving_v1(p_workspace_id uuid, p_on boolean)
returns void language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_obstacle text;
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageIntegrations') then
    raise exception 'only someone who manages the integrations turns receiving on or off' using errcode = 'DKN01';
  end if;
  if coalesce(p_on, false) then
    v_obstacle := public.einvoice_receive_obstacle(p_workspace_id);
    if v_obstacle is not null then
      raise exception 'suppliers'' invoices cannot be received yet' using errcode = 'DKI14', detail = v_obstacle;
    end if;
    -- two businesses can have been connected to one account before that was refused
    perform public.einvoice_require_own_account(p_workspace_id, null, '{}'::jsonb);
    -- turned on again: the next round comes now, not after the wait of an old failure
    insert into public.einvoice_receive_states as s (workspace_id, receiving, receiving_since) values (p_workspace_id, true, now())
    on conflict (workspace_id) do update set receiving = true, receiving_since = now(), failures = 0, next_attempt_at = null, last_error = null
      where not s.receiving;
  else
    update public.einvoice_receive_states set receiving = false, lease_token = null, lease_until = null
     where workspace_id = p_workspace_id;
  end if;
end;
$fn$;
revoke execute on function public.set_einvoice_receiving_v1(uuid, boolean) from public, anon;
grant execute on function public.set_einvoice_receiving_v1(uuid, boolean) to authenticated;

-- How receiving stands: {receiving, last_success_at, last_error: null | {kind, status}}, for whoever manages the
-- integrations or sees the finances.
create or replace function public.einvoice_receiving_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_state public.einvoice_receive_states;
begin
  if public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'manageIntegrations') or public.has_permission(p_workspace_id, 'viewFinances')) then
    raise exception 'how receiving stands is for whoever manages the integrations or sees the finances' using errcode = 'DKN01';
  end if;
  select * into v_state from public.einvoice_receive_states where workspace_id = p_workspace_id;
  return jsonb_build_object('receiving', coalesce(v_state.receiving, false), 'last_success_at', v_state.last_success_at,
                            'last_error', v_state.last_error);
end;
$fn$;
revoke execute on function public.einvoice_receiving_v1(uuid) from public, anon;
grant execute on function public.einvoice_receiving_v1(uuid) to authenticated;

-- The original of one document: {file_name, file_type, content_base64 (null when nothing usable came), source_xml (the
-- invoice's XML of a PDF, else null)}, for whoever sees the finances of its business. Any other caller hears what an unknown id hears.
create or replace function public.einvoice_delivery_file_v1(p_delivery_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_doc public.einvoice_deliveries;
begin
  select * into v_doc from public.einvoice_deliveries where id = p_delivery_id;
  if v_doc.id is null or public.mcp_is_delegated() or not public.has_permission(v_doc.workspace_id, 'viewFinances') then
    raise exception 'unknown document' using errcode = 'DKN01';
  end if;
  -- encode breaks its lines, and a strict base64 reader refuses a line break
  return jsonb_build_object('file_name', v_doc.file_name, 'file_type', v_doc.file_type,
    'content_base64', translate(encode(v_doc.source_bytes, 'base64'), E'\n', ''), 'source_xml', v_doc.source_xml);
end;
$fn$;
revoke execute on function public.einvoice_delivery_file_v1(uuid) from public, anon;
grant execute on function public.einvoice_delivery_file_v1(uuid) to authenticated;

-- ── the round of one business (the service role only) ───────────────────────────────────────────────────

-- The next business due, leased to the caller for p_lease_seconds, with its account and where to read on. p_run names
-- the caller's run: a business it already read is not claimed by it again. server_now is this database's clock.
create or replace function public.einvoice_receive_claim_v1(p_run uuid, p_lease_seconds integer)
returns table (workspace_id uuid, lease_token uuid, config jsonb, read_position timestamptz, search_cursor text,
               undelivered jsonb, server_now timestamptz)
language plpgsql volatile security definer set search_path = '' as $fn$
#variable_conflict use_column
declare
  v_state public.einvoice_receive_states;
  v_config jsonb;
  v_account text;
begin
  if p_run is null or p_lease_seconds is null or p_lease_seconds < 1 then
    raise exception 'a run and a lease are required' using errcode = 'DK409';
  end if;
  select s.* into v_state
    from public.einvoice_receive_states s
    left join public.einvoice_credentials c on c.workspace_id = s.workspace_id
   where s.receiving
     and (s.lease_until is null or s.lease_until < now())
     -- keys saved after the last attempt end the wait: the failure may be repaired
     and (s.next_attempt_at is null or s.next_attempt_at <= now() or c.updated_at > s.last_attempt_at)
     and s.last_run is distinct from p_run
     and public.einvoice_receive_obstacle(s.workspace_id) is null
     and not public.einvoice_read_by_another(s.workspace_id)
   order by s.last_attempt_at nulls first, s.workspace_id
   limit 1
   for update of s skip locked;
  if v_state.workspace_id is null then return; end if;
  v_config := public.einvoice_credentials_resolved(v_state.workspace_id) -> 'config';
  v_account := encode(sha256(convert_to((v_config ->> 'base_url') || E'\n' || (v_config ->> 'client_id'), 'UTF8')), 'hex');
  return query
  update public.einvoice_receive_states s
     set lease_token = gen_random_uuid(),
         lease_until = now() + make_interval(secs => p_lease_seconds),
         last_run = p_run,
         last_attempt_at = now(),
         account_hash = v_account,
         -- another account: nothing of what was read before says how far this one is read
         read_position = case when s.account_hash = v_account then s.read_position end,
         search_cursor = case when s.account_hash = v_account then s.search_cursor end,
         search_highest = case when s.account_hash = v_account then s.search_highest end,
         undelivered = case when s.account_hash = v_account then s.undelivered else '{}'::jsonb end
   where s.workspace_id = v_state.workspace_id
  returning s.workspace_id, s.lease_token, v_config, s.read_position, s.search_cursor, s.undelivered, now();
end;
$fn$;
revoke execute on function public.einvoice_receive_claim_v1(uuid, integer) from public, anon, authenticated;
grant execute on function public.einvoice_receive_claim_v1(uuid, integer) to service_role;

-- Which of these flows of the lease's account are stored already: their documents are not fetched again. None without
-- the lease: the store that follows says that it is lost.
create or replace function public.einvoice_receive_known_v1(p_workspace_id uuid, p_lease_token uuid, p_flow_ids text[])
returns text[] language sql stable security definer set search_path = '' as $fn$
  select coalesce(array_agg(d.flow_id order by d.flow_id collate "C"), '{}'::text[])
    from public.einvoice_receive_states s
    join public.einvoice_deliveries d on d.workspace_id = s.workspace_id and d.account_hash = s.account_hash
   where s.workspace_id = p_workspace_id and s.lease_token = p_lease_token
     and d.provider = 'fr_pa' and d.flow_id = any (p_flow_ids);
$fn$;
revoke execute on function public.einvoice_receive_known_v1(uuid, uuid, text[]) from public, anon, authenticated;
grant execute on function public.einvoice_receive_known_v1(uuid, uuid, text[]) to service_role;

-- Whether the caller holds the business's live lease; the state's row stays locked until the caller's transaction ends.
create or replace function public.einvoice_receive_leased(p_workspace_id uuid, p_lease_token uuid)
returns boolean language plpgsql volatile security definer set search_path = '' as $fn$
begin
  perform 1 from public.einvoice_receive_states s
   where s.workspace_id = p_workspace_id and s.lease_token = p_lease_token and s.lease_until > now()
   for update;
  return found;
end;
$fn$;
revoke execute on function public.einvoice_receive_leased(uuid, uuid) from public, anon, authenticated;

-- One more reading of a PDF is about to begin. It is counted before, in the same place as the rounds in which a document
-- was not handed over: a file that stops the function leaves nobody to count it afterwards. Storing the document clears
-- the count, and the round's end sets it to what the round found. False, and nothing written, without the live lease.
create or replace function public.einvoice_receive_opening_v1(p_workspace_id uuid, p_lease_token uuid, p_flow_id text)
returns boolean language plpgsql volatile security definer set search_path = '' as $fn$
begin
  if not public.einvoice_receive_leased(p_workspace_id, p_lease_token) then return false; end if;
  update public.einvoice_receive_states
     set undelivered = undelivered || jsonb_build_object(p_flow_id, coalesce((undelivered ->> p_flow_id)::integer, 0) + 1)
   where workspace_id = p_workspace_id;
  return true;
end;
$fn$;
revoke execute on function public.einvoice_receive_opening_v1(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.einvoice_receive_opening_v1(uuid, uuid, text) to service_role;

-- One document: 'stored', 'known' when its flow is stored already (the row stays as it is), or 'lease_lost' when nothing
-- was written. p_content is the original in base64, null when nothing usable came; p_source_xml is the invoice's XML of a
-- PDF; a reason makes it unreadable.
create or replace function public.einvoice_receive_store_v1(
  p_workspace_id uuid, p_lease_token uuid, p_flow_id text, p_file_name text, p_file_type text, p_content text,
  p_source_xml text, p_reason text, p_flow_updated_at timestamptz)
returns text language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_bytes bytea := decode(p_content, 'base64');
begin
  if p_reason is not null
     and p_reason not in ('too_large', 'empty', 'not_available', 'not_delivered', 'unknown_type', 'no_data',
                          'not_processed') then
    raise exception 'unknown reason' using errcode = 'DK409';
  end if;
  if not public.einvoice_receive_leased(p_workspace_id, p_lease_token) then return 'lease_lost'; end if;
  update public.einvoice_receive_states set undelivered = undelivered - p_flow_id
   where workspace_id = p_workspace_id and undelivered ? p_flow_id;
  insert into public.einvoice_deliveries
    (workspace_id, provider, account_hash, flow_id, document_hash, file_name, file_type, source_bytes, source_xml,
     flow_updated_at, state, reason)
  -- the account of the lease, whatever the connection says by now
  select p_workspace_id, 'fr_pa', s.account_hash, p_flow_id, encode(sha256(v_bytes), 'hex'), coalesce(p_file_name, ''),
         p_file_type, v_bytes, p_source_xml, p_flow_updated_at, case when p_reason is null then 'waiting' else 'unreadable' end, p_reason
    from public.einvoice_receive_states s where s.workspace_id = p_workspace_id
  on conflict (workspace_id, provider, account_hash, flow_id) do nothing;
  return case when found then 'stored' else 'known' end;
end;
$fn$;
revoke execute on function public.einvoice_receive_store_v1(uuid, uuid, text, text, text, text, text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.einvoice_receive_store_v1(uuid, uuid, text, text, text, text, text, text, timestamptz) to service_role;

-- One page is done, each of its flows stored. p_step: 'next' keeps the cursor of the following page and the highest time
-- seen; 'end' moves the position to the highest time of the whole search; 'restart' drops the search, the position
-- unchanged. False, and nothing written, without the live lease.
create or replace function public.einvoice_receive_page_v1(
  p_workspace_id uuid, p_lease_token uuid, p_step text, p_cursor text, p_highest timestamptz)
returns boolean language plpgsql volatile security definer set search_path = '' as $fn$
declare
  -- A time this far ahead of the clock here is not the time of a flow that exists: it would skip those that come next.
  c_ahead constant interval := make_interval(days => 1);
  v_highest timestamptz := case when p_highest <= now() + c_ahead then p_highest end;
begin
  if p_step is null or p_step not in ('next', 'end', 'restart') or (p_step = 'next') <> (p_cursor is not null) then
    raise exception 'unknown step' using errcode = 'DK409';
  end if;
  if not public.einvoice_receive_leased(p_workspace_id, p_lease_token) then return false; end if;
  -- greatest() passes over a null: a page without a usable time leaves the highest as it was
  update public.einvoice_receive_states
     set read_position = case when p_step = 'end' then greatest(read_position, search_highest, v_highest) else read_position end,
         search_cursor = p_cursor,
         search_highest = case when p_step = 'next' then greatest(search_highest, v_highest) end
   where workspace_id = p_workspace_id;
  return true;
end;
$fn$;
revoke execute on function public.einvoice_receive_page_v1(uuid, uuid, text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.einvoice_receive_page_v1(uuid, uuid, text, text, timestamptz) to service_role;

-- The round's end, from the lease's holder only (false otherwise, nothing written). p_result: {pages, stored, known,
-- unreadable, skipped, complete, undelivered: {flow id: rounds}, failure: null | {kind, status}}. What is kept is read
-- field by field, so nothing else of an answer can be stored.
create or replace function public.einvoice_receive_finish_v1(p_workspace_id uuid, p_lease_token uuid, p_result jsonb)
returns boolean language plpgsql volatile security definer set search_path = '' as $fn$
declare
  -- A refused key stays refused until someone changes it.
  c_after_refusal constant interval := make_interval(hours => 24);
  -- A transient failure: the first retry, doubled per failure in a row, up to the bound.
  c_first_retry constant interval := make_interval(mins => 5);
  c_longest_retry constant interval := make_interval(hours => 6);
  v_kind text := p_result -> 'failure' ->> 'kind';
begin
  if p_result is null or jsonb_typeof(p_result) <> 'object'
     or (v_kind is not null and v_kind not in ('refused', 'unreachable', 'address_refused', 'record_failed')) then
    raise exception 'unknown result' using errcode = 'DK409';
  end if;
  perform 1 from public.einvoice_receive_states s
   where s.workspace_id = p_workspace_id and s.lease_token = p_lease_token for update;
  if not found then return false; end if;
  update public.einvoice_receive_states
     set lease_token = null,
         lease_until = null,
         undelivered = coalesce(p_result -> 'undelivered', '{}'::jsonb),
         failures = case when v_kind is null then 0 else failures + 1 end,
         last_success_at = case when v_kind is null then now() else last_success_at end,
         last_error = case when v_kind is not null then
           jsonb_build_object('kind', v_kind, 'status', (p_result -> 'failure' ->> 'status')::integer) end,
         last_result = jsonb_build_object(
           'complete', coalesce((p_result ->> 'complete')::boolean, false),
           'pages', coalesce((p_result ->> 'pages')::integer, 0),
           'stored', coalesce((p_result ->> 'stored')::integer, 0),
           'known', coalesce((p_result ->> 'known')::integer, 0),
           'unreadable', coalesce((p_result ->> 'unreadable')::integer, 0),
           'skipped', coalesce((p_result ->> 'skipped')::integer, 0)),
         next_attempt_at = case
           when v_kind is null then null
           when v_kind = 'refused' then now() + c_after_refusal
           else now() + least(c_longest_retry, c_first_retry * power(2, least(failures, 16))::integer)
         end
   where workspace_id = p_workspace_id;
  return true;
end;
$fn$;
revoke execute on function public.einvoice_receive_finish_v1(uuid, uuid, jsonb) from public, anon, authenticated;
grant execute on function public.einvoice_receive_finish_v1(uuid, uuid, jsonb) to service_role;

-- ── the schedule ────────────────────────────────────────────────────────────────────────────────────────

-- What the schedule runs: 'idle' while no business has receiving on and everything it needs, 'not_configured' without
-- the functions URL or the shared secret, else one post to receive-e-invoice ('posted').
create or replace function public.einvoice_receive_tick()
returns text language plpgsql volatile security definer set search_path = '' as $fn$
declare
  v_cfg public.push_config;
  v_secret text;
begin
  if not exists (select 1 from public.einvoice_receive_states s
                  where s.receiving and public.einvoice_receive_obstacle(s.workspace_id) is null) then
    return 'idle';
  end if;
  select * into v_cfg from public.push_config where id;
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'deskilo_einvoice_receive_secret';
  if v_cfg.functions_url is null or nullif(v_secret, '') is null then return 'not_configured'; end if;
  perform net.http_post(
    url := v_cfg.functions_url || '/receive-e-invoice',
    headers := jsonb_build_object(
      'Authorization', 'Bearer ' || v_cfg.anon_key,
      'Content-Type', 'application/json',
      'x-deskilo-receive-secret', v_secret),
    body := '{}'::jsonb);
  return 'posted';
end;
$fn$;
revoke execute on function public.einvoice_receive_tick() from public, anon, authenticated;
grant execute on function public.einvoice_receive_tick() to service_role;

do $cron$
begin
  create extension if not exists pg_cron;
  perform cron.unschedule('deskilo-einvoice-receive')
    where exists (select 1 from cron.job where jobname = 'deskilo-einvoice-receive');
  perform cron.schedule('deskilo-einvoice-receive', '13 * * * *', $job$select public.einvoice_receive_tick()$job$);
exception when others then
  raise notice 'pg_cron unavailable (%): an operator runs einvoice_receive_tick() instead', sqlerrm;
end
$cron$;

-- ── what exists already ─────────────────────────────────────────────────────────────────────────────────

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if position(p_old in p_def) = 0 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $migration$
declare
  v_def text;
begin
  -- Clearing the connection turns receiving off: there is no account left to read. Before the delete, whose FOUND the
  -- function reads afterwards.
  -- restates 0796
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.clear_einvoice_credentials(uuid)'::regprocedure),
    $o$delete from public.einvoice_credentials where workspace_id = p_workspace_id;$o$,
    $n$update public.einvoice_receive_states set receiving = false, lease_token = null, lease_until = null
   where workspace_id = p_workspace_id;
  delete from public.einvoice_credentials where workspace_id = p_workspace_id;$n$);
  if v_def is null then raise exception 'clear_einvoice_credentials: the delete is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;

  -- A save is refused before it writes a secret or a row when another business is connected to the account.
  -- restates 0796
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.set_einvoice_credentials(uuid, jsonb)'::regprocedure),
    $o$  for v_entry in select key, value from jsonb_each(v_clean) loop$o$,
    $n$  perform public.einvoice_require_own_account(p_workspace_id, v_provider, v_clean);
  for v_entry in select key, value from jsonb_each(v_clean) loop$n$);
  if v_def is null then raise exception 'set_einvoice_credentials: the loop over the fields is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;

  -- The receipt of an upload stays as it was given. What a platform says of the document later stands beside it under the
  -- key "acknowledgement", the last answer in place of the one before: a refusal without its reasons helps nobody.
  -- restates 0689
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.record_einvoice_lookup_v1(uuid, text, text, jsonb, jsonb, text)'::regprocedure),
    $o$when phase = 'accepted' and receipt <> '{}'::jsonb then receipt$o$,
    $n$when phase = 'accepted' and receipt <> '{}'::jsonb
          then receipt || jsonb_strip_nulls(jsonb_build_object('acknowledgement', p_receipt -> 'acknowledgement'))$n$);
  if v_def is null then raise exception 'record_einvoice_lookup_v1: the receipt that stays is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;

  -- The workbook leaves the original bytes out, as it leaves out source_xml: a file is not one cell of a sheet.
  -- restates 1048
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.export_workspace_records(uuid)'::regprocedure),
    $o$array['workspace_id', 'source_xml']$o$,
    $n$array['workspace_id', 'source_xml', 'source_bytes']$n$);
  if v_def is null then raise exception 'export_workspace_records: the columns left out are not where they were' using errcode = 'DKG07'; end if;
  execute v_def;
end;
$migration$;
revoke execute on function public.clear_einvoice_credentials(uuid) from public, anon;
revoke execute on function public.set_einvoice_credentials(uuid, jsonb) from public, anon;
revoke execute on function public.export_workspace_records(uuid) from public, anon;
revoke execute on function public.record_einvoice_lookup_v1(uuid, text, text, jsonb, jsonb, text) from public, anon, authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('einvoice_deliveries', null);
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1369);
