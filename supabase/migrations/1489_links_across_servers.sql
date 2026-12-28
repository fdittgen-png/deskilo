-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release knows none of this: the function is off by default and nothing it calls has changed)
--
-- Two businesses on different servers connect: the link, its keys and the messages between the two servers.
--   instance.linked_servers      which other servers the businesses of this one may connect with; empty = none.
--   trade_businesses             the lasting id a business gets at its first link.
--   remote_link_invitations      an invitation for one use; its ticket is shown once and kept in Vault until then.
--   remote_business_links        the link, one row on each server under the same id, with one key for each direction in Vault.
--   remote_link_handshakes       what is under way until both have agreed: ticket, random number, new keys, the other's card.
--   business_outbox, _inbox      the messages, exactly as signed, sent until answered and taken once. General: orders use them too.
-- The way of a link: A invites. B opens the invitation (reads A's card), chooses its own supplier or customer and claims the
-- link. A sees B's card and agrees. Only when B's server has answered that signed message is the link active on A.
-- Messages are signed as those between servers are (federation_signing_input), with the key of the link instead of the key of a
-- pair of servers. Nothing here is matched by name, e-mail or tax number.
-- New keys for a link go the same way, under the same id with the next generation: a new invitation, claim and agreement. Until
-- the inviting side agrees the old keys go on; then they open nothing any more and what waits is signed with the new ones. Only
-- that agreement stores another address, for a business that moved.

-- ── settings ─────────────────────────────────────────────────────────────────
-- the list is not editable among the other settings: those ask for no second factor
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('instance.linked_servers', 'text', '""'::jsonb, null, 8000, '', 'diagnostics', array['platform'], 'workspaceSettings', null, false, null, 'decided for the link of two businesses on different servers', 'The other servers the businesses of this server may connect with: https addresses with a space between them, none when empty. Changed by the installation''s operator with the second factor, on the Diagnostics page.'),
('instance.link_invitation_days', 'int', '7'::jsonb, 1, 30, 'days', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'decided for the link of two businesses on different servers', 'How many days an invitation to a business on another server can be used.'),
('instance.link_tell_after_days', 'int', '14'::jsonb, 1, 60, 'days', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'decided for the link of two businesses on different servers', 'After how many days without an answer from the other server a person is told that a message did not arrive.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── addresses ────────────────────────────────────────────────────────────────
-- Whether [p_origin] is an exact address of another server: https, a name in lower case, no port, path, user or number.
create function public.server_origin_valid(p_origin text)
returns boolean language sql immutable set search_path = '' as $fn$
  select coalesce(length(p_origin) <= 261
    and p_origin ~ '^https://([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]([a-z0-9-]{0,61}[a-z0-9])$'
    and p_origin !~ '\.(local|internal|localhost)$', false)
$fn$;
revoke execute on function public.server_origin_valid(text) from public, anon, authenticated;

-- The address of this server, read from where its functions are reached; null when nobody has set that.
create function public.instance_own_origin()
returns text language sql stable security definer set search_path = '' as $fn$
  select case when public.server_origin_valid(o.origin) then o.origin end
    from (select lower(substring(c.functions_url from '^(https://[^/?#@[:space:]]+)')) as origin
            from public.push_config c where c.id) o
$fn$;
revoke execute on function public.instance_own_origin() from public, anon, authenticated;

-- The other servers the businesses of this one may connect with.
create function public.instance_linked_servers()
returns text[] language sql stable security definer set search_path = '' as $fn$
  select coalesce(array_agg(x order by x), '{}')
    from unnest(string_to_array(public.setting_value(null, 'instance.linked_servers') #>> '{}', ' ')) x where x <> ''
$fn$;
revoke execute on function public.instance_linked_servers() from public, anon, authenticated;

-- The list for the operator, with this server's own address, which the operator of the other server needs.
create function public.instance_linked_servers_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.instance_operator_require(false);
  return jsonb_build_object('own_origin', public.instance_own_origin(), 'origins', to_jsonb(public.instance_linked_servers()));
end;
$fn$;
revoke execute on function public.instance_linked_servers_v1() from public, anon;
grant execute on function public.instance_linked_servers_v1() to authenticated;

-- The operator names the other servers, whole list at once, with the second factor.
create function public.instance_linked_servers_set_v1(p_origins text[])
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_origin text;
  v_value jsonb;
begin
  perform public.instance_operator_require(true);
  foreach v_origin in array coalesce(p_origins, '{}') loop
    if not public.server_origin_valid(v_origin) then
      perform public.refuse('DKS02', jsonb_build_object('reason', 'server_address', 'value', left(v_origin, 100)),
                            'instance.linked_servers: an address is https:// and a name, nothing else');
    elsif v_origin = public.instance_own_origin() then
      perform public.refuse('DKS02', jsonb_build_object('reason', 'own_server'), 'instance.linked_servers: that is this server');
    end if;
  end loop;
  select to_jsonb(coalesce(string_agg(distinct x, ' '), '')) into v_value from unnest(p_origins) x;
  if public.setting_value_problem('text', v_value, null,
       (select d.max_value from public.setting_definitions d where d.key = 'instance.linked_servers'), null, null) is not null then
    perform public.refuse('DKS02', jsonb_build_object('reason', 'too_many'), 'instance.linked_servers: too many servers');
  end if;
  if public.store_setting(null, 'instance.linked_servers', v_value, '', auth.uid()) then
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'setting_set', 'instance_operator:' || auth.uid(),
            jsonb_build_object('key', 'instance.linked_servers', 'workspace_id', null, 'value', v_value));
  end if;
  return public.instance_linked_servers_v1();
end;
$fn$;
revoke execute on function public.instance_linked_servers_set_v1(text[]) from public, anon;
grant execute on function public.instance_linked_servers_set_v1(text[]) to authenticated;

-- ── tables ───────────────────────────────────────────────────────────────────
create table public.trade_businesses (
  workspace_id uuid primary key references public.workspaces(id) on delete cascade,
  trade_business_id uuid not null unique default gen_random_uuid()
);
comment on table public.trade_businesses is
  'The lasting id of a business towards businesses on other servers, made at its first link. A copy or a test twin never takes it along.';

create table public.remote_link_invitations (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  link_id uuid not null,
  generation integer not null check (generation >= 1),
  side text not null check (side in ('buyer', 'seller')),
  supplier_id uuid,
  member_id uuid,
  request_id uuid not null,
  ticket_secret_id uuid,
  created_by uuid,
  expires_at timestamptz not null,
  used_at timestamptz,
  revoked_at timestamptz,
  check ((side = 'buyer') = (supplier_id is not null) and (side = 'seller') = (member_id is not null)),
  unique (link_id, generation),
  unique (workspace_id, request_id),
  foreign key (workspace_id, supplier_id) references public.suppliers(workspace_id, id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members(workspace_id, id) on delete cascade,
  foreign key (workspace_id, created_by) references public.members(workspace_id, id) on delete set null (created_by)
);
comment on table public.remote_link_invitations is
  'An invitation to a business on another server, for one use. Its link_id is the id of the link on both servers; a later generation brings new keys.';

create table public.remote_business_links (
  link_id uuid primary key,
  -- the id by which joining two records names a row that moved
  id uuid not null unique default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  generation integer not null default 1 check (generation >= 1),
  inviting boolean not null,
  side text not null check (side in ('buyer', 'seller')),
  supplier_id uuid,
  member_id uuid,
  state text not null check (state in ('waiting_us', 'waiting_them', 'active', 'paused_us', 'paused_them', 'ended')),
  request_id uuid,
  peer_origin text not null,
  peer_trade_business_id uuid,
  peer_installation_id uuid,
  peer_name text,
  peer_country text check (peer_country is null or public.country_code_ok(peer_country, false)),
  peer_tax_number text,
  peer_environment text check (peer_environment in ('live', 'test')),
  method text not null default 'hmac-sha256-v1',
  keys_since timestamptz,
  out_key_id text,
  out_secret_id uuid,
  in_key_id text,
  in_secret_id uuid,
  agreed_by uuid,
  agreed_at timestamptz,
  active_at timestamptz,
  we_paused_at timestamptz,
  they_paused_at timestamptz,
  ended_at timestamptz,
  ended_by_us boolean,
  sequence_out bigint not null default 0,
  sequence_in bigint not null default 0,
  attention text,
  attention_at timestamptz,
  check ((side = 'buyer') = (supplier_id is not null) and (side = 'seller') = (member_id is not null)),
  unique (workspace_id, link_id),
  unique (workspace_id, request_id),
  foreign key (workspace_id, supplier_id) references public.suppliers(workspace_id, id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members(workspace_id, id) on delete cascade,
  foreign key (workspace_id, agreed_by) references public.members(workspace_id, id) on delete set null (agreed_by)
);
create unique index remote_business_links_one_supplier on public.remote_business_links (workspace_id, supplier_id) where state <> 'ended';
create unique index remote_business_links_one_customer on public.remote_business_links (workspace_id, member_id) where state <> 'ended';
comment on table public.remote_business_links is
  'A link of a supplier or a customer to a business on another server; the other server holds its own row under the same id.';

create table public.remote_link_handshakes (
  link_id uuid primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  generation integer check (generation >= 1),
  inviting boolean not null,
  method text not null default 'hmac-sha256-v1',
  peer_origin text not null,
  peer_card jsonb,
  peer_sequence bigint,
  own_nonce text not null,
  request_id uuid,
  claim_event_id uuid,
  ticket_secret_id uuid,
  claim_secret_id uuid,
  out_key_id text,
  out_secret_id uuid,
  in_key_id text,
  in_secret_id uuid,
  foreign key (workspace_id, link_id) references public.remote_business_links(workspace_id, link_id) on delete cascade
);
comment on table public.remote_link_handshakes is
  'What two servers have exchanged for the next keys of a link, until both businesses agreed; at most one for a link.';

create table public.business_outbox (
  event_id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  link_id uuid not null,
  generation integer not null,
  kind text not null,
  body text not null check (octet_length(body) <= 262144),
  sequence bigint not null,
  state text not null default 'pending' check (state in ('pending', 'sending', 'delivered', 'refused', 'cancelled')),
  attempts integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  lease_until timestamptz,
  lease_token uuid,
  outcome text,
  settled_at timestamptz,
  constraint business_outbox_lease check ((state = 'sending') = (lease_token is not null and lease_until is not null)),
  unique (link_id, sequence),
  foreign key (workspace_id, link_id) references public.remote_business_links(workspace_id, link_id) on delete cascade
);
create index business_outbox_due on public.business_outbox (next_attempt_at) where state in ('pending', 'sending');
comment on table public.business_outbox is
  'Messages to businesses on other servers, each exactly as it is signed; sent again under the same id until the other server answered.';

create table public.business_inbox (
  link_id uuid not null,
  event_id uuid not null,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  generation integer not null,
  kind text not null,
  digest text not null,
  body text not null,
  outcome text not null,
  answer jsonb,
  conflict_digest text,
  conflict_body text,
  conflict_at timestamptz,
  primary key (link_id, event_id),
  foreign key (workspace_id, link_id) references public.remote_business_links(workspace_id, link_id) on delete cascade
);
comment on table public.business_inbox is
  'Messages taken from businesses on other servers, once by their id. The same id with other content is kept beside it for a person and never applied.';

-- Closed to every client: the commands below answer for them, and none names a secret.
select public.ensure_system_columns('trade_businesses');
select public.ensure_system_columns('remote_link_invitations');
select public.ensure_system_columns('remote_business_links');
select public.ensure_system_columns('remote_link_handshakes');
select public.ensure_system_columns('business_outbox');
select public.ensure_system_columns('business_inbox');
select public.ensure_table_guards('public.trade_businesses', array['workspaceSettings']);
select public.ensure_table_guards('public.remote_link_invitations', array['workspaceSettings']);
select public.ensure_table_guards('public.remote_business_links', array['workspaceSettings']);
select public.ensure_table_guards('public.remote_link_handshakes', array['workspaceSettings']);
select public.ensure_table_guards('public.business_outbox', array['workspaceSettings']);
select public.ensure_table_guards('public.business_inbox', array['workspaceSettings']);
drop policy trade_businesses_select on public.trade_businesses;
drop policy remote_link_invitations_select on public.remote_link_invitations;
drop policy remote_business_links_select on public.remote_business_links;
drop policy remote_link_handshakes_select on public.remote_link_handshakes;
drop policy business_outbox_select on public.business_outbox;
drop policy business_inbox_select on public.business_inbox;
revoke all on public.trade_businesses, public.remote_link_invitations, public.remote_business_links, public.remote_link_handshakes,
  public.business_outbox, public.business_inbox from authenticated;

-- What joining two records of a customer does with these: a link that has not ended, and an invitation that can still be used,
-- go to the record that stays. Where both records have one of the two, somebody ends or withdraws one first.
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('remote_link_invitations', 'created_by', 'stays', null, 'says who did it, not whose it is'),
('remote_business_links', 'agreed_by', 'stays', null, 'says who did it, not whose it is');
-- BEGIN MEMBER COLUMN ROWS
insert into public.member_column_decisions (table_name, column_name, decision, kind, moves_when, reason, stops_when, stops_for, stops_side) values
('remote_business_links', 'member_id', 'moves', 'remote_links',
 't.state <> ''ended''', 'the other business goes on with the customer who stays',
 't.state <> ''ended'' and (exists (select 1 from public.remote_business_links o where o.member_id = $2 and o.state <> ''ended'')
  or exists (select 1 from public.remote_link_invitations o where o.member_id = $2 and o.used_at is null and o.revoked_at is null and o.expires_at > now()))', 'both_connected', 'goes'),
('remote_link_invitations', 'member_id', 'moves', 'remote_invitations',
 't.used_at is null and t.revoked_at is null and t.expires_at > now()', 'who opens the invitation is connected with the customer who stays',
 't.used_at is null and t.revoked_at is null and t.expires_at > now() and (exists (select 1 from public.remote_business_links o where o.member_id = $2 and o.state <> ''ended'')
  or exists (select 1 from public.remote_link_invitations o where o.member_id = $2 and o.used_at is null and o.revoked_at is null and o.expires_at > now()))', 'both_connected', 'goes');
-- END MEMBER COLUMN ROWS
select public.member_column_guards_set();

-- ── secrets and signatures ───────────────────────────────────────────────────
-- Keeps a secret of a link in Vault and answers its id.
create function public.remote_link_secret_put(p_value text)
returns uuid language sql security definer set search_path = '' as $fn$
  select vault.create_secret(p_value, 'deskilo_remote_link_' || gen_random_uuid(), 'DesKilo link of two businesses on different servers')
$fn$;
revoke execute on function public.remote_link_secret_put(text) from public, anon, authenticated;

-- When a link or an invitation lets a secret go, or goes itself, the secret leaves Vault too.
create function public.remote_link_secrets_go()
returns trigger language plpgsql security definer set search_path = '' as $fn$
declare
  v_kept jsonb := case when tg_op = 'DELETE' then '{}'::jsonb else to_jsonb(new) end;
begin
  delete from vault.secrets s
   using jsonb_each_text(to_jsonb(old)) o
   where o.key like '%\_secret\_id' and o.value is not null and v_kept ->> o.key is distinct from o.value and s.id = o.value::uuid
     -- keys both agreed to have passed from the handshake to the link
     and not exists (select 1 from public.remote_business_links l where s.id in (l.out_secret_id, l.in_secret_id));
  return null;
end;
$fn$;
revoke execute on function public.remote_link_secrets_go() from public, anon, authenticated;
create trigger remote_link_secrets_go after update or delete on public.remote_link_invitations
  for each row execute function public.remote_link_secrets_go();
create trigger remote_link_secrets_go after update or delete on public.remote_business_links
  for each row execute function public.remote_link_secrets_go();
create trigger remote_link_secrets_go after update or delete on public.remote_link_handshakes
  for each row execute function public.remote_link_secrets_go();

-- The ways of signing this server knows. Each message names its own inside what is signed; another one is refused.
create function public.business_message_methods()
returns text[] language sql immutable set search_path = '' as $fn$ select array['hmac-sha256-v1'] $fn$;
revoke execute on function public.business_message_methods() from public, anon, authenticated;

-- A key made of the ticket: 64 hexadecimal digits, used as they are written, like the keys between two servers.
create function public.remote_link_key(p_ticket text, p_text text)
returns text language sql immutable set search_path = '' as $fn$
  select encode(extensions.hmac(convert_to(p_text, 'UTF8'), decode(p_ticket, 'hex'), 'sha256'), 'hex')
$fn$;
revoke execute on function public.remote_link_key(text, text) from public, anon, authenticated;

-- The two keys of a link, by what each is for; both servers come to the same two and none of them travels.
create function public.remote_link_keys(p_ticket text, p_link_id uuid, p_generation integer, p_inviting_nonce text, p_accepting_nonce text)
returns jsonb language sql immutable set search_path = '' as $fn$
  select jsonb_object_agg(d, public.remote_link_key(p_ticket,
           concat_ws('|', 'deskilo-link-v1', d, p_link_id, p_generation, p_inviting_nonce, p_accepting_nonce)))
    from unnest(array['inviting-to-accepting', 'accepting-to-inviting']) d
$fn$;
revoke execute on function public.remote_link_keys(text, uuid, integer, text, text) from public, anon, authenticated;

-- The headers of one message, signed now. [p_target] is the other installation, or zeros while only the ticket names the server.
create function public.business_message_headers(p_key_id text, p_key text, p_target uuid, p_event uuid, p_body text)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_source uuid := public.installation_id();
  v_target uuid := coalesce(p_target, '00000000-0000-0000-0000-000000000000');
  v_digest text := encode(extensions.digest(convert_to(p_body, 'UTF8'), 'sha256'), 'hex');
  v_ts bigint := floor(extract(epoch from now()))::bigint;
begin
  return jsonb_build_object(
    'x-deskilo-protocol', '1', 'x-deskilo-purpose', 'business_link', 'x-deskilo-source', v_source, 'x-deskilo-target', v_target,
    'x-deskilo-event', p_event, 'x-deskilo-timestamp', v_ts::text, 'x-deskilo-digest', v_digest, 'x-deskilo-key', p_key_id,
    'x-deskilo-signature', encode(extensions.hmac(
      convert_to(public.federation_signing_input('POST', '/business-inbox', 'business_link', v_source, v_target, p_event, v_ts,
                                                 v_digest, p_key_id), 'UTF8'),
      convert_to(p_key, 'UTF8'), 'sha256'), 'hex'));
end;
$fn$;
revoke execute on function public.business_message_headers(text, text, uuid, uuid, text) from public, anon, authenticated;

-- How far the clocks of two servers may differ, in seconds. A repeat is told by its id, so the time only bounds an old copy.
create function public.business_clock_tolerance()
returns integer language sql immutable set search_path = '' as $fn$ select 900 $fn$;
revoke execute on function public.business_clock_tolerance() from public, anon, authenticated;

-- Checks what a server sent: the link its key belongs to and whether the key is the ticket's ('claim'),
-- the link's ('link') or the one both agree on next ('next').
-- Without a valid signature the answer is always the same one, whatever exists here.
create function public.business_message_verify(p_method text, p_path text, p_headers jsonb, p_raw bytea)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  h jsonb := coalesce(p_headers, '{}'::jsonb);
  v_key_id text := h ->> 'x-deskilo-key';
  v_digest text := lower(h ->> 'x-deskilo-digest');
  v_source uuid;
  v_target uuid;
  v_event uuid;
  v_link uuid;
  v_ts bigint;
  v_given bytea;
  v_key text;
  v_nonce bytea := extensions.gen_random_bytes(32);
  v_claim boolean := v_key_id like 'claim:%';
  v_next boolean := false;
begin
  begin
    v_source := (h ->> 'x-deskilo-source')::uuid;
    v_target := (h ->> 'x-deskilo-target')::uuid;
    v_event := (h ->> 'x-deskilo-event')::uuid;
    v_ts := (h ->> 'x-deskilo-timestamp')::bigint;
    v_given := decode(h ->> 'x-deskilo-signature', 'hex');
    v_link := split_part(v_key_id, ':', 2)::uuid;
  exception when data_exception or statement_too_complex then
    return jsonb_build_object('outcome', 'malformed');
  end;
  if h ->> 'x-deskilo-protocol' is distinct from '1' or h ->> 'x-deskilo-purpose' is distinct from 'business_link'
     or v_source is null or v_target is null or v_event is null or v_ts is null or v_given is null or v_link is null
     or coalesce(v_digest, '') !~ '^[0-9a-f]{64}$' then
    return jsonb_build_object('outcome', 'malformed');
  end if;
  if v_claim then
    select coalesce(
      (select public.remote_link_key(s.decrypted_secret, 'deskilo-claim-v1|' || i.link_id)
         from public.remote_link_invitations i join vault.decrypted_secrets s on s.id = i.ticket_secret_id where i.link_id = v_link
        order by i.generation desc limit 1),
      (select s.decrypted_secret from public.remote_link_handshakes k join vault.decrypted_secrets s on s.id = k.claim_secret_id
        where k.link_id = v_link and k.inviting))
      into v_key;
  elsif v_target = public.installation_id() then
    select s.decrypted_secret into v_key
      from public.remote_business_links l join vault.decrypted_secrets s on s.id = l.in_secret_id
     where l.link_id = v_link and l.in_key_id = v_key_id and l.peer_installation_id = v_source;
    if v_key is null then
      -- the next keys of the link: only the side that claimed waits for them, and their use says that the inviting side agreed
      select s.decrypted_secret into v_key
        from public.remote_link_handshakes k join vault.decrypted_secrets s on s.id = k.in_secret_id
       where k.link_id = v_link and k.in_key_id = v_key_id and not k.inviting and (k.peer_card ->> 'installation_id')::uuid = v_source;
      v_next := v_key is not null;
    end if;
  end if;
  -- without a key the same work is done with a random one, so the time tells nothing either
  if extensions.hmac(extensions.hmac(convert_to(public.federation_signing_input(p_method, p_path, 'business_link', v_source, v_target,
         v_event, v_ts, v_digest, v_key_id), 'UTF8'), convert_to(coalesce(v_key, encode(v_nonce, 'hex')), 'UTF8'), 'sha256'), v_nonce, 'sha256')
     <> extensions.hmac(v_given, v_nonce, 'sha256') or v_key is null then
    return jsonb_build_object('outcome', 'unauthorized');
  end if;
  if encode(extensions.digest(p_raw, 'sha256'), 'hex') <> v_digest then
    return jsonb_build_object('outcome', 'bad_digest');
  end if;
  if abs(v_ts - extract(epoch from now())) > public.business_clock_tolerance() then
    return jsonb_build_object('outcome', 'clock_differs');
  end if;
  return jsonb_build_object('outcome', 'verified', 'by', case when v_claim then 'claim' when v_next then 'next' else 'link' end, 'link_id', v_link,
                            'source', v_source, 'event', v_event, 'digest', v_digest);
end;
$fn$;
revoke execute on function public.business_message_verify(text, text, jsonb, bytea) from public, anon, authenticated;

-- ── what a business says of itself ───────────────────────────────────────────
-- Whether a business is real ('live') or a trial ('test'), as businesses_share_environment tells them apart.
create function public.business_environment(p_workspace_id uuid)
returns text language sql stable security definer set search_path = '' as $fn$
  select case when w.environment = 'dev' then 'test' else 'live' end from public.workspaces w where w.id = p_workspace_id
$fn$;
revoke execute on function public.business_environment(uuid) from public, anon, authenticated;

-- The card of a business for a business on another server: what stands on every invoice, and the address of this server.
create function public.remote_link_card(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_build_object('name', c.card ->> 'legal_name', 'country', c.card ->> 'country_code',
           'tax_number', coalesce(nullif(c.card ->> 'vat_id', ''), c.card ->> 'legal_id'),
           'environment', public.business_environment(p_workspace_id), 'origin', public.instance_own_origin(),
           'installation_id', public.installation_id(),
           'trade_business_id', (select t.trade_business_id from public.trade_businesses t where t.workspace_id = p_workspace_id))
    from (select public.business_card_of(p_workspace_id) as card) c
$fn$;
revoke execute on function public.remote_link_card(uuid) from public, anon, authenticated;

-- Why the business of [p_card] cannot be linked with this one, or null: its server, live with test, the same business. Who only
-- looks at an invitation says no name, country or lasting id yet; who claims it ([p_claims]) says them.
create function public.remote_link_card_problem(p_workspace_id uuid, p_card jsonb, p_claims boolean)
returns text language plpgsql stable security definer set search_path = '' as $fn$
begin
  if jsonb_typeof(p_card) is distinct from 'object' or length(p_card ->> 'tax_number') > 60
     or (p_claims and (coalesce(length(p_card ->> 'name'), 0) not between 1 and 300
                       or not public.country_code_ok(coalesce(p_card ->> 'country', ''), true)))
     or coalesce(p_card ->> 'environment', '') not in ('live', 'test') or not public.server_origin_valid(p_card ->> 'origin')
     or not pg_input_is_valid(coalesce(p_card ->> 'installation_id', ''), 'uuid')
     or (p_claims and not pg_input_is_valid(coalesce(p_card ->> 'trade_business_id', ''), 'uuid')) then
    return 'malformed';
  end if;
  return case
    when (p_card ->> 'installation_id')::uuid = public.installation_id()
      or (p_card ->> 'trade_business_id')::uuid = (select t.trade_business_id from public.trade_businesses t where t.workspace_id = p_workspace_id)
      then 'same_business'
    when p_card ->> 'origin' <> all (public.instance_linked_servers()) then 'server_not_allowed'
    when p_card ->> 'environment' <> public.business_environment(p_workspace_id) then 'environment_differs'
  end;
end;
$fn$;
revoke execute on function public.remote_link_card_problem(uuid, jsonb, boolean) from public, anon, authenticated;

-- ── the outgoing list ────────────────────────────────────────────────────────
-- Writes one message of a link into the outgoing list; what is sent is this text, byte for byte.
create function public.business_outbox_put(p_link_id uuid, p_kind text, p_content jsonb default '{}')
returns uuid language plpgsql security definer set search_path = '' as $fn$
declare
  l public.remote_business_links;
  v_event uuid;
begin
  update public.remote_business_links set sequence_out = sequence_out + 1 where link_id = p_link_id returning * into l;
  insert into public.business_outbox (workspace_id, link_id, generation, kind, sequence, body)
  values (l.workspace_id, l.link_id, l.generation, p_kind, l.sequence_out,
          (p_content || jsonb_build_object('method', 'hmac-sha256-v1', 'kind', p_kind, 'link_id', l.link_id, 'generation', l.generation, 'sequence', l.sequence_out))::text)
  returning event_id into v_event;
  return v_event;
end;
$fn$;
revoke execute on function public.business_outbox_put(uuid, text, jsonb) from public, anon, authenticated;

-- What the schedule runs, and each step of a link at once: calls the server function that sends, when something is due.
create function public.business_outbox_tick()
returns text language plpgsql security definer set search_path = '' as $fn$
declare
  v_cfg public.push_config;
  v_secret text;
begin
  if not exists (select 1 from public.business_outbox o where o.next_attempt_at <= now()
                    and (o.state = 'pending' or (o.state = 'sending' and o.lease_until < now()))) then
    return 'idle';
  end if;
  select * into v_cfg from public.push_config where id;
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'deskilo_business_outbox_secret';
  if v_cfg.functions_url is null or nullif(v_secret, '') is null then
    return 'not_configured';
  end if;
  perform net.http_post(
    url := v_cfg.functions_url || '/business-outbox',
    headers := jsonb_build_object('Authorization', 'Bearer ' || v_cfg.anon_key, 'Content-Type', 'application/json',
                                  'x-deskilo-outbox-secret', v_secret),
    body := '{}'::jsonb);
  return 'posted';
end;
$fn$;
revoke execute on function public.business_outbox_tick() from public, anon, authenticated;
grant execute on function public.business_outbox_tick() to service_role;

-- Where a message goes: a claim to the server in the invitation, every other one to the address the link holds.
create function public.business_outbox_origin(o public.business_outbox)
returns text language sql stable security definer set search_path = '' as $fn$
  select coalesce((select h.peer_origin from public.remote_link_handshakes h where h.link_id = o.link_id and o.kind = 'link.claim'),
                  (select l.peer_origin from public.remote_business_links l where l.link_id = o.link_id))
$fn$;
revoke execute on function public.business_outbox_origin(public.business_outbox) from public, anon, authenticated;

-- Hands out one message that is due, signed, under a lease; [p_event_id] asks for that one only. Of one link never a later
-- message before an earlier one, and of one server never more than two at a time: a silent server holds up nobody else.
create function public.business_outbox_take(p_lease_seconds integer, p_event_id uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  o public.business_outbox;
  l public.remote_business_links;
  v_key text;
begin
  perform pg_advisory_xact_lock(hashtextextended('business_outbox_take', 0));
  -- a server the operator took off the list gets nothing; its messages wait
  update public.business_outbox b set outcome = 'server_not_allowed', state = 'pending', lease_token = null, lease_until = null,
         next_attempt_at = now() + make_interval(hours => 1)
   where public.business_outbox_origin(b) <> all (public.instance_linked_servers()) and b.next_attempt_at <= now()
     and (b.state = 'pending' or (b.state = 'sending' and b.lease_until < now()));
  select b.* into o from public.business_outbox b join public.remote_business_links k on k.link_id = b.link_id
   where b.next_attempt_at <= now() and (b.state = 'pending' or (b.state = 'sending' and b.lease_until < now()))
     and (p_event_id is null or b.event_id = p_event_id)
     and (b.kind like 'link.%' or k.state = 'active')
     -- a claim and an agreement go first; the rest in its order, once there are keys and the agreement has been answered
     and (b.kind in ('link.claim', 'link.agreed')
          or (k.out_secret_id is not null
              and not exists (select 1 from public.business_outbox e where e.link_id = b.link_id and e.state in ('pending', 'sending')
                                 and (e.kind = 'link.agreed' or (e.kind <> 'link.claim' and e.sequence < b.sequence)))))
     and (select count(*) from public.business_outbox s
           where s.state = 'sending' and s.lease_until >= now() and public.business_outbox_origin(s) = public.business_outbox_origin(b)) < 2
   order by b.next_attempt_at, b.event_id limit 1 for update of b;
  if o.event_id is null then
    return null;
  end if;
  update public.business_outbox set state = 'sending', attempts = attempts + 1, lease_token = gen_random_uuid(),
         lease_until = now() + make_interval(secs => p_lease_seconds)
   where event_id = o.event_id returning * into o;
  select * into l from public.remote_business_links where link_id = o.link_id;
  if o.kind = 'link.claim' then
    -- only the ticket names the server that made it
    l.peer_installation_id := null;
    select public.remote_link_key(s.decrypted_secret, 'deskilo-claim-v1|' || h.link_id) into v_key
      from public.remote_link_handshakes h join vault.decrypted_secrets s on s.id = h.ticket_secret_id where h.link_id = o.link_id;
  else
    select s.decrypted_secret into v_key from vault.decrypted_secrets s where s.id = l.out_secret_id;
  end if;
  return jsonb_build_object('event_id', o.event_id, 'lease_token', o.lease_token, 'origin', public.business_outbox_origin(o),
    'url', public.business_outbox_origin(o) || '/functions/v1/business-inbox', 'body', o.body,
    'headers', public.business_message_headers(case when o.kind = 'link.claim' then 'claim:' || l.link_id else l.out_key_id end,
                                               v_key, l.peer_installation_id, o.event_id, o.body));
end;
$fn$;
revoke execute on function public.business_outbox_take(integer, uuid) from public, anon, authenticated;
grant execute on function public.business_outbox_take(integer, uuid) to service_role;

-- When to try again after [p_attempts] tries: from one minute, doubled each time, to six hours, with some chance in it.
create function public.business_outbox_pause(p_attempts integer)
returns interval language sql volatile set search_path = '' as $fn$
  select make_interval(secs => least(60 * (2 ^ least(greatest(p_attempts, 1) - 1, 12)) * (1 + random() * 0.5), 21600 * (1 - random() * 0.2)))
$fn$;
revoke execute on function public.business_outbox_pause(integer) from public, anon, authenticated;

-- ── the life of a link ───────────────────────────────────────────────────────
-- What a link is called now: an end stays, then the wait for an agreement, then our own pause before the other's.
create function public.remote_link_state(l public.remote_business_links)
returns text language sql immutable set search_path = '' as $fn$
  select case when l.ended_at is not null then 'ended'
              when l.active_at is null then case when l.inviting and l.agreed_at is null then 'waiting_us' else 'waiting_them' end
              when l.we_paused_at is not null then 'paused_us'
              when l.they_paused_at is not null then 'paused_them'
              else 'active' end
$fn$;
revoke execute on function public.remote_link_state(public.remote_business_links) from public, anon, authenticated;

-- Keeps the state in step with the times, whoever changes them.
create function public.remote_link_state_here()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  new.state := public.remote_link_state(new);
  return new;
end;
$fn$;
revoke execute on function public.remote_link_state_here() from public, anon, authenticated;
create trigger remote_link_state_here before insert or update on public.remote_business_links
  for each row execute function public.remote_link_state_here();

-- Notes on a link what a person should look at; the first reason stays until it is settled.
create function public.remote_link_attention(p_link_id uuid, p_why text)
returns void language sql security definer set search_path = '' as $fn$
  update public.remote_business_links set attention = p_why, attention_at = now() where link_id = p_link_id and attention is null
$fn$;
revoke execute on function public.remote_link_attention(uuid, text) from public, anon, authenticated;

-- Ends a link on this server. Messages that wait are dropped, except a claim that already left: the other server may hold it,
-- and only its answer gives the key to tell the end.
create function public.remote_link_end(p_link_id uuid, p_by_us boolean)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  l public.remote_business_links;
begin
  select * into l from public.remote_business_links where link_id = p_link_id;
  update public.business_outbox set state = 'cancelled', settled_at = now(), lease_token = null, lease_until = null
   where link_id = p_link_id and workspace_id = l.workspace_id and state in ('pending', 'sending')
     and not (p_by_us and kind = 'link.claim' and attempts > 0
              and exists (select 1 from public.remote_business_links k where k.link_id = p_link_id and k.out_secret_id is null));
  update public.remote_link_invitations set revoked_at = now(), ticket_secret_id = null
   where link_id = p_link_id and workspace_id = l.workspace_id and used_at is null and revoked_at is null;
  update public.remote_business_links set ended_at = now(), ended_by_us = p_by_us where link_id = p_link_id returning * into l;
  if p_by_us and (l.out_secret_id is not null
                  or exists (select 1 from public.business_outbox o where o.link_id = p_link_id and o.state in ('pending', 'sending'))) then
    perform public.business_outbox_put(p_link_id, 'link.ended');
  else
    delete from public.remote_link_handshakes where link_id = p_link_id and not inviting;
    update public.remote_business_links set out_secret_id = null where link_id = p_link_id;
  end if;
end;
$fn$;
revoke execute on function public.remote_link_end(uuid, boolean) from public, anon, authenticated;

-- Makes the two keys once both random numbers are known, for the handshake; which is ours to send with depends on who invited.
create function public.remote_link_keys_put(p_link_id uuid, p_ticket text, p_peer_nonce text)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  h public.remote_link_handshakes;
  k jsonb;
  v_out text;
  v_in text;
begin
  select * into h from public.remote_link_handshakes where link_id = p_link_id;
  k := public.remote_link_keys(p_ticket, h.link_id, h.generation, case when h.inviting then h.own_nonce else p_peer_nonce end,
                               case when h.inviting then p_peer_nonce else h.own_nonce end);
  v_out := case when h.inviting then 'inviting-to-accepting' else 'accepting-to-inviting' end;
  v_in := case when h.inviting then 'accepting-to-inviting' else 'inviting-to-accepting' end;
  update public.remote_link_handshakes
     set out_key_id = concat_ws(':', 'link', link_id, generation, v_out), out_secret_id = public.remote_link_secret_put(k ->> v_out),
         in_key_id = concat_ws(':', 'link', link_id, generation, v_in), in_secret_id = public.remote_link_secret_put(k ->> v_in)
   where link_id = p_link_id;
end;
$fn$;
revoke execute on function public.remote_link_keys_put(uuid, text, text) from public, anon, authenticated;

-- Takes back what is under way for a link, because its keys no longer count: a late answer finds no lease, so nothing the old
-- server says reaches the link. The same message goes out again under its id, and whoever had it already sees a repeat.
create function public.business_outbox_recall(p_link_id uuid)
returns void language sql security definer set search_path = '' as $fn$
  update public.business_outbox set state = 'pending', lease_token = null, lease_until = null, next_attempt_at = now()
   where link_id = p_link_id and state in ('pending', 'sending') and kind <> 'link.claim'
$fn$;
revoke execute on function public.business_outbox_recall(uuid) from public, anon, authenticated;

-- Puts what was agreed on the link: the keys, and what the other business said of itself, its address too. From here on the
-- keys before open nothing, and messages that wait are signed with the new ones, under their ids and with their text.
create function public.remote_link_adopt(p_link_id uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  h public.remote_link_handshakes;
begin
  select * into h from public.remote_link_handshakes where link_id = p_link_id;
  update public.remote_business_links
     set generation = h.generation, inviting = h.inviting, method = h.method, keys_since = clock_timestamp(),
         request_id = coalesce(h.request_id, request_id), peer_origin = h.peer_origin,
         out_key_id = h.out_key_id, out_secret_id = h.out_secret_id, in_key_id = h.in_key_id, in_secret_id = h.in_secret_id,
         -- a business that moved may count from one again, and whoever had the old keys may have counted on
         sequence_in = least(sequence_in, coalesce(h.peer_sequence - 1, sequence_in)),
         peer_trade_business_id = (h.peer_card ->> 'trade_business_id')::uuid, peer_installation_id = (h.peer_card ->> 'installation_id')::uuid,
         peer_name = h.peer_card ->> 'name', peer_country = nullif(h.peer_card ->> 'country', ''),
         peer_tax_number = h.peer_card ->> 'tax_number', peer_environment = h.peer_card ->> 'environment'
   where link_id = p_link_id;
  perform public.business_outbox_recall(p_link_id);
  if h.inviting then
    -- the claim may still be repeated: its answer was perhaps lost
    update public.remote_link_handshakes set out_secret_id = null, in_secret_id = null where link_id = p_link_id;
  else
    delete from public.remote_link_handshakes where link_id = p_link_id;
  end if;
end;
$fn$;
revoke execute on function public.remote_link_adopt(uuid) from public, anon, authenticated;

-- ── who may ──────────────────────────────────────────────────────────────────
-- The person acting on this side: the right to purchases for a supplier, to billing customers for a customer, as for a link of
-- two businesses on one server; and whoever agrees for the business is its admin, as there.
create function public.remote_link_actor(p_workspace_id uuid, p_side text, p_agrees boolean, p_feature boolean default true)
returns uuid language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_me uuid;
begin
  v_me := public.command_actor(p_workspace_id, case p_side when 'buyer' then 'managePurchases' else 'manageBillingCustomers' end,
                               case when p_feature then 'businessesOnOtherServers' end, 'not allowed to link this business');
  if p_agrees and not public.is_admin_of(p_workspace_id) then
    raise exception 'only an admin agrees to a link' using errcode = 'DKN01';
  end if;
  return v_me;
end;
$fn$;
revoke execute on function public.remote_link_actor(uuid, text, boolean, boolean) from public, anon, authenticated;

-- Refuses a party that is not this business's, or that has a link which has not ended.
create function public.remote_link_party_free(p_workspace_id uuid, p_side text, p_party_id uuid)
returns void language plpgsql stable security definer set search_path = '' as $fn$
begin
  if not (p_side = 'buyer' and exists (select 1 from public.suppliers s where s.workspace_id = p_workspace_id and s.id = p_party_id)
          or p_side = 'seller' and exists (select 1 from public.billing_parties b where b.workspace_id = p_workspace_id
                                              and b.member_id = p_party_id and b.archived_at is null)) then
    raise exception 'unknown supplier or customer' using errcode = 'DKU04';
  end if;
  if exists (select 1 from public.remote_business_links l where l.workspace_id = p_workspace_id and l.state <> 'ended'
                and p_party_id in (l.supplier_id, l.member_id)) then
    perform public.refuse('DKR11', null, 'this supplier or customer has a link already');
  end if;
end;
$fn$;
revoke execute on function public.remote_link_party_free(uuid, text, uuid) from public, anon, authenticated;

-- Reads the text of an invitation, or refuses it: unreadable, a server that is not on the list, or this very server.
create function public.remote_link_text_read(p_workspace_id uuid, p_link_text text)
returns table (origin text, link_id uuid, ticket text) language plpgsql stable security definer set search_path = '' as $fn$
declare
  v text[] := regexp_match(btrim(p_link_text), '^deskilo://connect\?server=([a-z0-9.-]+)&link=([0-9a-f-]{36})#([0-9a-f]{64})$');
begin
  if v is null or not pg_input_is_valid(v[2], 'uuid') or not public.server_origin_valid('https://' || v[1]) then
    perform public.refuse('DKR07', '{"reason": "unreadable"}', 'this is no invitation to a business on another server');
  end if;
  if 'https://' || v[1] = public.instance_own_origin() then
    perform public.refuse('DKR10', jsonb_build_object('reason', case when exists (select 1 from public.remote_link_invitations i
      where i.link_id = v[2]::uuid and i.workspace_id = p_workspace_id) then 'same_business' else 'same_server' end), 'the invitation is from this server');
  elsif 'https://' || v[1] <> all (public.instance_linked_servers()) then
    perform public.refuse('DKR06', jsonb_build_object('server', v[1]), 'this server may not connect with that one');
  elsif public.instance_own_origin() is null then
    perform public.refuse('DKR13', null, 'this server does not know its own address');
  end if;
  return query select 'https://' || v[1], v[2]::uuid, v[3];
end;
$fn$;
revoke execute on function public.remote_link_text_read(uuid, text) from public, anon, authenticated;

-- Writes one invitation with its ticket and answers its text, which is told once; an older open one of the same party ends.
create function public.remote_link_invitation_put(p_workspace_id uuid, p_side text, p_party_id uuid, p_request_id uuid, p_me uuid,
                                                  p_link_id uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_ticket text := encode(extensions.gen_random_bytes(32), 'hex');
  i public.remote_link_invitations;
begin
  if p_request_id is null then
    raise exception 'an invitation names its request id' using errcode = 'DKU07';
  end if;
  select * into i from public.remote_link_invitations where workspace_id = p_workspace_id and request_id = p_request_id;
  if i.id is not null then
    if p_party_id is distinct from coalesce(i.supplier_id, i.member_id) or (p_link_id is not null and p_link_id <> i.link_id) then
      raise exception 'this request id was used for another invitation' using errcode = 'DKU07';
    end if;
    return jsonb_build_object('link_id', i.link_id, 'link_text', null, 'expires_at', i.expires_at, 'replayed', true);
  end if;
  if public.instance_own_origin() is null then
    perform public.refuse('DKR13', null, 'this server does not know its own address');
  elsif cardinality(public.instance_linked_servers()) = 0 then
    perform public.refuse('DKR06', null, 'this server connects with no other');
  end if;
  if p_link_id is null then
    perform public.remote_link_party_free(p_workspace_id, p_side, p_party_id);
  end if;
  insert into public.trade_businesses (workspace_id) values (p_workspace_id) on conflict do nothing;
  update public.remote_link_invitations set revoked_at = now(), ticket_secret_id = null
   where workspace_id = p_workspace_id and p_party_id in (supplier_id, member_id) and used_at is null and revoked_at is null;
  insert into public.remote_link_invitations (workspace_id, link_id, generation, side, supplier_id, member_id, request_id, created_by,
                                              ticket_secret_id, expires_at)
  values (p_workspace_id, coalesce(p_link_id, gen_random_uuid()),
          -- never a number a key of this link had before
          1 + greatest(coalesce((select l.generation from public.remote_business_links l where l.link_id = p_link_id), 0),
                       coalesce((select max(o.generation) from public.remote_link_invitations o where o.link_id = p_link_id), 0)),
          p_side, case p_side when 'buyer' then p_party_id end, case p_side when 'seller' then p_party_id end,
          p_request_id, p_me, public.remote_link_secret_put(v_ticket),
          now() + make_interval(days => (public.setting_value(null, 'instance.link_invitation_days') #>> '{}')::integer))
  returning * into i;
  return jsonb_build_object('link_id', i.link_id, 'expires_at', i.expires_at, 'replayed', false, 'link_text',
    format('deskilo://connect?server=%s&link=%s#%s', substr(public.instance_own_origin(), 9), i.link_id, v_ticket));
end;
$fn$;
revoke execute on function public.remote_link_invitation_put(uuid, text, uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- Invites a business on another server to be this supplier or customer. The text is told once; an older open one ends.
create function public.remote_link_invite_v1(p_workspace_id uuid, p_side text, p_party_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
begin
  return public.remote_link_invitation_put(p_workspace_id, p_side, p_party_id, p_request_id,
                                           public.remote_link_actor(p_workspace_id, p_side, false));
end;
$fn$;
revoke execute on function public.remote_link_invite_v1(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.remote_link_invite_v1(uuid, text, uuid, uuid) to authenticated;

-- Takes back an invitation nobody used; from then on its text opens nothing. A link it was to renew stays as it is.
create function public.remote_link_withdraw_v1(p_link_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  i public.remote_link_invitations;
begin
  select * into i from public.remote_link_invitations where link_id = p_link_id and public.is_member_of(workspace_id)
   order by generation desc limit 1 for update;
  if i.id is null then
    raise exception 'unknown invitation' using errcode = 'DKU04';
  end if;
  perform public.remote_link_actor(i.workspace_id, i.side, false, false);
  if i.used_at is not null then
    perform public.refuse('DKR07', '{"reason": "used"}', 'this invitation was used');
  end if;
  update public.remote_link_invitations set revoked_at = coalesce(revoked_at, now()), ticket_secret_id = null where id = i.id;
  return jsonb_build_object('link_id', p_link_id, 'replayed', i.revoked_at is not null);
end;
$fn$;
revoke execute on function public.remote_link_withdraw_v1(uuid) from public, anon;
grant execute on function public.remote_link_withdraw_v1(uuid) to authenticated;

-- The question for the card behind an invitation, signed with its ticket; the server function carries it and brings the answer.
-- It says which server asks and whether the business is a test one, so that a pair that cannot connect is refused at once; the
-- name, the country and the tax number of the business go out only when an admin agrees (link.claim).
create function public.remote_link_open_v1(p_workspace_id uuid, p_link_text text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  t record;
  v_body text;
begin
  perform public.remote_link_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'managePurchases') then 'buyer' else 'seller' end, false);
  select * into t from public.remote_link_text_read(p_workspace_id, p_link_text);
  v_body := jsonb_build_object('method', 'hmac-sha256-v1', 'kind', 'link.open', 'link_id', t.link_id, 'generation', 1,
    'card', public.remote_link_card(p_workspace_id) - '{name,country,tax_number,trade_business_id}'::text[])::text;
  return jsonb_build_object('server', t.origin,
    -- for a link that is there already: which address it holds until now, when the invitation comes from another
    'renews', (select jsonb_build_object('server', l.peer_origin, 'server_changed', l.peer_origin <> t.origin)
                 from public.remote_business_links l where l.link_id = t.link_id and l.workspace_id = p_workspace_id and l.state <> 'ended'),
    'url', t.origin || '/functions/v1/business-inbox', 'body', v_body, 'headers',
    public.business_message_headers('claim:' || t.link_id, public.remote_link_key(t.ticket, 'deskilo-claim-v1|' || t.link_id), null, gen_random_uuid(), v_body));
end;
$fn$;
revoke execute on function public.remote_link_open_v1(uuid, text) from public, anon;
grant execute on function public.remote_link_open_v1(uuid, text) to authenticated;

-- Starts the handshake of the side that accepts: its random number, the ticket and the claim that carries the number.
create function public.remote_link_claim_put(p_workspace_id uuid, p_link_id uuid, p_origin text, p_ticket text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_nonce text := encode(extensions.gen_random_bytes(32), 'hex');
  v_event uuid;
begin
  insert into public.remote_link_handshakes (link_id, workspace_id, inviting, peer_origin, own_nonce, request_id, ticket_secret_id)
  values (p_link_id, p_workspace_id, false, p_origin, v_nonce, p_request_id, public.remote_link_secret_put(p_ticket));
  v_event := public.business_outbox_put(p_link_id, 'link.claim', jsonb_build_object('nonce', v_nonce,
    'side', (select l.side from public.remote_business_links l where l.link_id = p_link_id), 'card', public.remote_link_card(p_workspace_id)));
  update public.remote_link_handshakes set claim_event_id = v_event where link_id = p_link_id;
  return jsonb_build_object('link_id', p_link_id, 'event_id', v_event, 'replayed', false,
                            'state', (select l.state from public.remote_business_links l where l.link_id = p_link_id));
end;
$fn$;
revoke execute on function public.remote_link_claim_put(uuid, uuid, text, text, uuid) from public, anon, authenticated;

-- Agrees to an invitation for one's own supplier or customer: writes the link and its claim, which the server function sends.
-- For a link that is there already the invitation brings new keys: the link goes on with the old ones until the other side agrees.
create function public.remote_link_accept_v1(p_workspace_id uuid, p_link_text text, p_side text, p_party_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid := public.remote_link_actor(p_workspace_id, p_side, true);
  t record;
  l public.remote_business_links;
begin
  if p_request_id is null then
    raise exception 'an agreement names its request id' using errcode = 'DKU07';
  end if;
  select k.* into l from public.remote_business_links k left join public.remote_link_handshakes h using (link_id)
   where k.workspace_id = p_workspace_id and p_request_id in (k.request_id, h.request_id);
  if l.link_id is not null then
    return jsonb_build_object('link_id', l.link_id, 'state', l.state, 'replayed', true,
      'event_id', (select o.event_id from public.business_outbox o where o.link_id = l.link_id and o.kind = 'link.claim'
                    order by o.sequence desc limit 1));
  end if;
  select * into t from public.remote_link_text_read(p_workspace_id, p_link_text);
  -- the id is what the writer of the text put there: one that another business of this server has is refused like a used one
  if exists (select 1 from public.remote_link_invitations where link_id = t.link_id and workspace_id <> p_workspace_id)
     or exists (select 1 from public.remote_business_links where link_id = t.link_id and workspace_id <> p_workspace_id) then
    perform public.refuse('DKR07', '{"reason": "used"}', 'this invitation was used');
  end if;
  select * into l from public.remote_business_links where link_id = t.link_id and workspace_id = p_workspace_id for update;
  if l.active_at is not null and l.state <> 'ended' then
    if p_side <> l.side or p_party_id is distinct from coalesce(l.supplier_id, l.member_id) then
      perform public.refuse('DKR11', null, 'this link belongs to another supplier or customer');
    end if;
    update public.remote_link_invitations set revoked_at = now(), ticket_secret_id = null
     where link_id = t.link_id and workspace_id = p_workspace_id and used_at is null and revoked_at is null;
    update public.business_outbox set state = 'cancelled', settled_at = now(), lease_token = null, lease_until = null
     where link_id = t.link_id and workspace_id = p_workspace_id and kind = 'link.claim' and state in ('pending', 'sending');
    delete from public.remote_link_handshakes where link_id = t.link_id and workspace_id = p_workspace_id;
    return public.remote_link_claim_put(p_workspace_id, t.link_id, t.origin, t.ticket, p_request_id);
  end if;
  perform public.remote_link_party_free(p_workspace_id, p_side, p_party_id);
  -- an attempt the other server refused left no keys: the same invitation may be tried again
  delete from public.remote_business_links where link_id = t.link_id and workspace_id = p_workspace_id and state = 'ended' and in_secret_id is null;
  insert into public.trade_businesses (workspace_id) values (p_workspace_id) on conflict do nothing;
  insert into public.remote_business_links (link_id, workspace_id, inviting, side, supplier_id, member_id, state, request_id, peer_origin,
                                            agreed_by, agreed_at)
  values (t.link_id, p_workspace_id, false, p_side, case p_side when 'buyer' then p_party_id end, case p_side when 'seller' then p_party_id end,
          'waiting_them', p_request_id, t.origin, v_me, now())
  on conflict (link_id) do nothing;
  if not found then
    perform public.refuse('DKR07', '{"reason": "used"}', 'this invitation was used');
  end if;
  return public.remote_link_claim_put(p_workspace_id, t.link_id, t.origin, t.ticket, p_request_id);
end;
$fn$;
revoke execute on function public.remote_link_accept_v1(uuid, text, text, uuid, uuid) from public, anon;
grant execute on function public.remote_link_accept_v1(uuid, text, text, uuid, uuid) to authenticated;

-- The link for a person of this business who may act on it, locked; to anybody else it is unknown.
create function public.remote_link_mine(p_link_id uuid, p_agrees boolean, p_feature boolean)
returns public.remote_business_links language plpgsql security definer set search_path = '' as $fn$
declare
  l public.remote_business_links;
begin
  select * into l from public.remote_business_links where link_id = p_link_id for update;
  if l.link_id is null or not public.is_member_of(l.workspace_id) then
    raise exception 'unknown link' using errcode = 'DKU04';
  end if;
  perform public.remote_link_actor(l.workspace_id, l.side, p_agrees, p_feature);
  return l;
end;
$fn$;
revoke execute on function public.remote_link_mine(uuid, boolean, boolean) from public, anon, authenticated;

-- Invites the business of a link to new keys, after a suspicion or because it moved to another server. The link goes on with the
-- keys it has until both agreed; whoever suspects them pauses it first.
create function public.remote_link_renew_v1(p_link_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.remote_business_links := public.remote_link_mine(p_link_id, false, true);
begin
  if l.state = 'ended' or l.active_at is null then
    perform public.refuse('DKR12', jsonb_build_object('state', l.state), 'only a link both agreed to gets new keys');
  end if;
  return public.remote_link_invitation_put(l.workspace_id, l.side, coalesce(l.supplier_id, l.member_id), p_request_id,
    (select m.id from public.members m where m.workspace_id = l.workspace_id and m.user_id = auth.uid() and m.status = 'active'), p_link_id);
end;
$fn$;
revoke execute on function public.remote_link_renew_v1(uuid, uuid) from public, anon;
grant execute on function public.remote_link_renew_v1(uuid, uuid) to authenticated;

-- The fingerprint of what a person is shown of the other business before agreeing: its generation, its server and its card.
create function public.remote_link_seen(h public.remote_link_handshakes)
returns text language sql immutable set search_path = '' as $fn$
  select encode(extensions.digest(convert_to(jsonb_build_array(h.generation, h.peer_origin, h.peer_card)::text, 'UTF8'), 'sha256'), 'hex')
$fn$;
revoke execute on function public.remote_link_seen(public.remote_link_handshakes) from public, anon, authenticated;

-- The inviting business agrees to the one that answered, as the person saw it: [p_seen] is the fingerprint that came with it,
-- and when the other side has said something else since, nothing is agreed. A new link is active here once
-- the other server has answered that; one with new keys uses them, and the address that came with them, from this moment.
create function public.remote_link_agree_v1(p_link_id uuid, p_seen text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.remote_business_links := public.remote_link_mine(p_link_id, true, true);
  v_renews boolean := l.active_at is not null and exists (
    select 1 from public.remote_link_handshakes h where h.link_id = p_link_id and h.inviting and h.generation > l.generation);
begin
  if l.state = 'ended' then
    perform public.refuse('DKR12', jsonb_build_object('state', l.state), 'this link has ended');
  elsif l.state <> 'waiting_us' and not v_renews then
    return jsonb_build_object('link_id', p_link_id, 'state', l.state, 'replayed', true);
  end if;
  if p_seen is distinct from (select public.remote_link_seen(h) from public.remote_link_handshakes h where h.link_id = p_link_id) then
    perform public.refuse('DKR14', null, 'what the other business says has changed, look again');
  end if;
  if v_renews then
    perform public.remote_link_adopt(p_link_id);
  end if;
  update public.remote_business_links set agreed_at = now(),
         agreed_by = (select m.id from public.members m where m.workspace_id = l.workspace_id and m.user_id = auth.uid() and m.status = 'active')
   where link_id = p_link_id returning * into l;
  perform public.business_outbox_put(p_link_id, 'link.agreed');
  perform public.business_outbox_tick();
  return jsonb_build_object('link_id', p_link_id, 'state', l.state, 'replayed', false);
end;
$fn$;
revoke execute on function public.remote_link_agree_v1(uuid, text) from public, anon;
grant execute on function public.remote_link_agree_v1(uuid, text) to authenticated;

-- Pauses, resumes or ends a link: at once here, and the other server is told. Works with the function off, so a link can always end.
create function public.remote_link_set_state_v1(p_link_id uuid, p_state text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.remote_business_links := public.remote_link_mine(p_link_id, false, false);
begin
  if p_state is null or p_state not in ('active', 'paused', 'ended') then
    raise exception 'a link is active, paused or ended' using errcode = 'DKU07';
  end if;
  if (p_state = 'ended' and l.state = 'ended') or (l.state <> 'ended' and l.active_at is not null
      and ((p_state = 'paused' and l.we_paused_at is not null) or (p_state = 'active' and l.we_paused_at is null))) then
    return jsonb_build_object('link_id', p_link_id, 'state', l.state, 'replayed', true);
  elsif p_state = 'ended' then
    perform public.remote_link_end(p_link_id, true);
  elsif l.state = 'ended' or l.active_at is null then
    perform public.refuse('DKR12', jsonb_build_object('state', l.state), 'this link is not active');
  else
    update public.remote_business_links set we_paused_at = case p_state when 'paused' then clock_timestamp() end where link_id = p_link_id;
    if p_state = 'paused' then
      perform public.business_outbox_recall(p_link_id);
    end if;
    perform public.business_outbox_put(p_link_id, case p_state when 'paused' then 'link.paused' else 'link.resumed' end);
  end if;
  perform public.business_outbox_tick();
  return jsonb_build_object('link_id', p_link_id, 'replayed', false,
                            'state', (select k.state from public.remote_business_links k where k.link_id = p_link_id));
end;
$fn$;
revoke execute on function public.remote_link_set_state_v1(uuid, text) from public, anon;
grant execute on function public.remote_link_set_state_v1(uuid, text) to authenticated;

-- The links and open invitations a person may act on, for the card of a supplier or a customer; no key and no secret.
create function public.remote_links_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_sides text[] := array(select s.side from (values ('buyer', 'managePurchases'), ('seller', 'manageBillingCustomers')) s(side, right_key)
                           where public.is_member_of(p_workspace_id) and public.has_permission(p_workspace_id, s.right_key));
begin
  if public.mcp_is_delegated() or cardinality(v_sides) = 0 then
    raise exception 'not allowed to read the links' using errcode = 'DKN01';
  end if;
  return jsonb_build_object(
    'available', public.feature_effective(p_workspace_id, 'businessesOnOtherServers') and public.instance_own_origin() is not null
                 and cardinality(public.instance_linked_servers()) > 0,
    'may_agree', public.is_admin_of(p_workspace_id),
    'invitations', coalesce((select jsonb_agg(jsonb_build_object('link_id', i.link_id, 'renews', i.generation > 1, 'side', i.side, 'party_id', coalesce(i.supplier_id, i.member_id),
                                                                 'expires_at', i.expires_at) order by i.expires_at, i.id)
       from public.remote_link_invitations i
      where i.workspace_id = p_workspace_id and i.side = any (v_sides) and i.used_at is null and i.revoked_at is null and i.expires_at > now()), '[]'),
    'links', coalesce((select jsonb_agg(jsonb_build_object('link_id', l.link_id, 'side', l.side, 'party_id', coalesce(l.supplier_id, l.member_id),
              'state', l.state, 'server', l.peer_origin, 'name', l.peer_name, 'country', l.peer_country, 'tax_number', l.peer_tax_number,
              'environment', l.peer_environment, 'agreed_by', l.agreed_by, 'agreed_at', l.agreed_at, 'active_at', l.active_at,
              'ended_at', l.ended_at, 'ended_by_us', l.ended_by_us, 'attention', l.attention, 'attention_at', l.attention_at,
              'seen', case when l.state = 'waiting_us' then (select public.remote_link_seen(h) from public.remote_link_handshakes h where h.link_id = l.link_id) end,
              -- new keys under way; what the other business says of itself now counts only once this side agreed
              'renewal', (select jsonb_build_object('state', case when h.inviting then 'waiting_us' else 'waiting_them' end,
                 'seen', case when h.inviting then public.remote_link_seen(h) end, 'server', h.peer_origin,
                 'server_changed', h.peer_origin <> l.peer_origin or (h.peer_card ->> 'installation_id')::uuid <> l.peer_installation_id,
                 'name', h.peer_card ->> 'name', 'country', h.peer_card ->> 'country', 'tax_number', h.peer_card ->> 'tax_number')
                 from public.remote_link_handshakes h where h.link_id = l.link_id and l.active_at is not null and l.ended_at is null
                  and (not h.inviting or h.generation > l.generation)),
              'undelivered', (select count(*) from public.business_outbox o where o.link_id = l.link_id and o.state in ('pending', 'sending')))
              order by l.created_datetime, l.link_id)
       from public.remote_business_links l where l.workspace_id = p_workspace_id and l.side = any (v_sides)), '[]'));
end;
$fn$;
revoke execute on function public.remote_links_v1(uuid) from public, anon;
grant execute on function public.remote_links_v1(uuid) to authenticated;

-- ── the other server's answers ───────────────────────────────────────────────
-- Books what the other server answered to a message; only the holder of the lease may. Lost or passing trouble: again later.
create function public.business_outbox_settle(p_event_id uuid, p_lease_token uuid, p_result jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  o public.business_outbox;
  l public.remote_business_links;
  v_outcome text := left(coalesce(nullif(p_result ->> 'outcome', ''), 'no_answer'), 60);
  v_answer jsonb := p_result -> 'answer';
  h public.remote_link_handshakes;
  v_ticket text;
begin
  select k.* into l from public.remote_business_links k join public.business_outbox b on b.link_id = k.link_id where b.event_id = p_event_id for update of k;
  select * into o from public.business_outbox where event_id = p_event_id for update;
  if o.event_id is null or o.state <> 'sending' or o.lease_token is distinct from p_lease_token then
    return jsonb_build_object('state', 'lease_lost');
  end if;
  if o.kind = 'link.claim' and v_outcome in ('applied', 'duplicate') then
    -- the answer is the other half of the handshake: who it is, its random number and the generation of the keys
    select * into h from public.remote_link_handshakes where link_id = l.link_id and claim_event_id = o.event_id;
    if h.link_id is null or coalesce(v_answer ->> 'nonce', '') !~ '^[0-9a-f]{64}$' or v_answer #>> '{card,origin}' is distinct from h.peer_origin
       or coalesce(v_answer ->> 'generation', '') !~ '^[1-9][0-9]{0,8}$'
       or (l.active_at is not null and (v_answer ->> 'generation')::integer <= l.generation) then
      v_outcome := 'malformed';
    elsif v_answer #>> '{card,trade_business_id}' is distinct from coalesce(l.peer_trade_business_id::text, v_answer #>> '{card,trade_business_id}') then
      v_outcome := 'other_business';
    else
      v_outcome := coalesce(public.remote_link_card_problem(l.workspace_id, v_answer -> 'card', true), v_outcome);
    end if;
    if v_outcome in ('applied', 'duplicate') then
      select s.decrypted_secret into v_ticket from vault.decrypted_secrets s where s.id = h.ticket_secret_id;
      update public.remote_link_handshakes set generation = (v_answer ->> 'generation')::integer, peer_card = v_answer -> 'card'
       where link_id = l.link_id;
      perform public.remote_link_keys_put(l.link_id, v_ticket, v_answer ->> 'nonce');
      update public.remote_link_handshakes set ticket_secret_id = null where link_id = l.link_id;
      if l.active_at is null then
        perform public.remote_link_adopt(l.link_id);
      end if;
    end if;
  end if;
  if v_outcome in ('applied', 'duplicate', 'superseded') then
    update public.business_outbox set state = 'delivered', outcome = v_outcome, settled_at = now(), lease_token = null, lease_until = null where event_id = o.event_id;
    update public.remote_business_links
       set active_at = case when o.kind = 'link.agreed' then coalesce(active_at, now()) else active_at end,
           out_secret_id = case when o.kind = 'link.ended' then null else out_secret_id end,
           attention = nullif(attention, 'undelivered')
     where link_id = l.link_id;
    if o.kind = 'link.agreed' then
      delete from public.remote_link_handshakes where link_id = l.link_id and inviting and generation = l.generation;
    end if;
  elsif v_outcome in ('malformed', 'unknown_method', 'other_business', 'bad_digest', 'event_conflict', 'link_ended', 'unknown_kind', 'invitation_used', 'invitation_expired',
                      'same_business', 'environment_differs', 'party_linked', 'wrong_side', 'not_available')
        or (o.kind = 'link.claim' and v_outcome in ('unauthorized', 'server_not_allowed')) then
    update public.business_outbox set state = 'refused', outcome = v_outcome, settled_at = now(), lease_token = null, lease_until = null where event_id = o.event_id;
    if o.kind = 'link.claim' and l.active_at is not null and l.state <> 'ended' then
      -- no new keys: the link goes on with those it has
      delete from public.remote_link_handshakes where link_id = l.link_id and claim_event_id = o.event_id;
    elsif o.kind = 'link.claim' or (v_outcome = 'link_ended' and l.state <> 'ended') then
      perform public.remote_link_end(l.link_id, false);
    end if;
    if o.kind <> 'link.ended' then
      perform public.remote_link_attention(l.link_id, v_outcome);
    end if;
  else
    update public.business_outbox set state = 'pending', outcome = v_outcome, lease_token = null, lease_until = null,
           next_attempt_at = now() + public.business_outbox_pause(attempts)
     where event_id = o.event_id;
    if o.created_datetime < now() - make_interval(days => (public.setting_value(null, 'instance.link_tell_after_days') #>> '{}')::integer) then
      -- nobody waits for the end of a link to arrive: after that time it is given up
      if o.kind = 'link.ended' then
        update public.business_outbox set state = 'cancelled', settled_at = now() where event_id = o.event_id;
      end if;
      perform public.remote_link_attention(l.link_id, 'undelivered');
    end if;
  end if;
  return (select jsonb_build_object('state', b.state, 'outcome', b.outcome, 'link', k.state) from public.business_outbox b
            join public.remote_business_links k on k.link_id = b.link_id where b.event_id = p_event_id);
end;
$fn$;
revoke execute on function public.business_outbox_settle(uuid, uuid, jsonb) from public, anon, authenticated;
grant execute on function public.business_outbox_settle(uuid, uuid, jsonb) to service_role;

-- ── what arrives ─────────────────────────────────────────────────────────────
-- A message signed with a ticket: shows the card behind the invitation, or takes the claim and makes the link here.
create function public.remote_link_claimed(p_link_id uuid, p_source uuid, p_body jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  i public.remote_link_invitations;
  l public.remote_business_links;
  v_problem text;
  v_ticket text;
  v_nonce text;
  v_claims boolean := p_body ->> 'kind' = 'link.claim';
begin
  select * into i from public.remote_link_invitations where link_id = p_link_id order by generation desc limit 1 for update;
  select * into l from public.remote_business_links where link_id = p_link_id;
  v_problem := case
    when p_body ->> 'kind' not in ('link.open', 'link.claim') then 'unknown_kind'
    when i.id is null or i.used_at is not null or i.ticket_secret_id is null or l.workspace_id <> i.workspace_id then 'invitation_used'
    when i.expires_at <= now() then 'invitation_expired'
    when not public.feature_effective(i.workspace_id, 'businessesOnOtherServers') then 'not_available'
    when p_source is distinct from case when pg_input_is_valid(coalesce(p_body #>> '{card,installation_id}', ''), 'uuid')
                                        then (p_body #>> '{card,installation_id}')::uuid end then 'malformed'
    else public.remote_link_card_problem(i.workspace_id, p_body -> 'card', v_claims) end;
  if v_problem is null and v_claims then
    v_problem := case when coalesce(p_body ->> 'nonce', '') !~ '^[0-9a-f]{64}$' then 'malformed'
      when p_body ->> 'side' is distinct from case i.side when 'buyer' then 'seller' else 'buyer' end then 'wrong_side'
      when l.peer_trade_business_id is not null and l.peer_trade_business_id <> (p_body #>> '{card,trade_business_id}')::uuid then 'other_business'
      when exists (select 1 from public.remote_business_links k where k.workspace_id = i.workspace_id and k.state <> 'ended' and k.link_id <> p_link_id
                      and coalesce(i.supplier_id, i.member_id) in (k.supplier_id, k.member_id)) then 'party_linked' end;
  end if;
  if v_problem is not null then
    return jsonb_build_object('outcome', v_problem);
  elsif not v_claims then
    return jsonb_build_object('outcome', 'applied', 'answer', jsonb_build_object('side', i.side, 'generation', i.generation,
                                                                               'card', public.remote_link_card(i.workspace_id)));
  end if;
  select s.decrypted_secret into v_ticket from vault.decrypted_secrets s where s.id = i.ticket_secret_id;
  if l.link_id is null then
    insert into public.remote_business_links (link_id, workspace_id, inviting, side, supplier_id, member_id, state, peer_origin)
    values (p_link_id, i.workspace_id, true, i.side, i.supplier_id, i.member_id, 'waiting_us', p_body #>> '{card,origin}') returning * into l;
  end if;
  delete from public.remote_link_handshakes where link_id = p_link_id;
  insert into public.remote_link_handshakes (link_id, workspace_id, generation, inviting, peer_origin, peer_card, peer_sequence, own_nonce, claim_secret_id)
  values (p_link_id, i.workspace_id, i.generation, true, p_body #>> '{card,origin}', p_body -> 'card',
          case when p_body ->> 'sequence' ~ '^[0-9]{1,15}$' then (p_body ->> 'sequence')::bigint end,
          encode(extensions.gen_random_bytes(32), 'hex'),
          public.remote_link_secret_put(public.remote_link_key(v_ticket, 'deskilo-claim-v1|' || p_link_id)))
  returning own_nonce into v_nonce;
  perform public.remote_link_keys_put(p_link_id, v_ticket, p_body ->> 'nonce');
  if l.active_at is null then
    perform public.remote_link_adopt(p_link_id);
  end if;
  update public.remote_link_invitations set used_at = now(), ticket_secret_id = null where id = i.id;
  return jsonb_build_object('outcome', 'applied', 'answer', jsonb_build_object('nonce', v_nonce, 'side', i.side, 'generation', i.generation,
                                                                             'card', public.remote_link_card(i.workspace_id)));
end;
$fn$;
revoke execute on function public.remote_link_claimed(uuid, uuid, jsonb) from public, anon, authenticated;

-- A message signed with the key of a link: what the other side did with it. An older one than the last is passed over.
create function public.remote_link_told(p_link_id uuid, p_body jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  l public.remote_business_links;
  v_kind text := p_body ->> 'kind';
  v_sequence bigint := case when p_body ->> 'sequence' ~ '^[0-9]{1,15}$' then (p_body ->> 'sequence')::bigint end;
begin
  select * into l from public.remote_business_links where link_id = p_link_id;
  if l.ended_at is null and l.we_paused_at >= l.keys_since then
    -- paused here with these keys: perhaps because somebody else has them, so nothing they open is applied until it goes on
    return '{"outcome": "link_paused"}';
  elsif v_kind = 'link.ended' then
    if l.state <> 'ended' then
      perform public.remote_link_end(p_link_id, false);
    end if;
    return '{"outcome": "applied"}';
  elsif l.state = 'ended' then
    return '{"outcome": "link_ended"}';
  elsif l.peer_origin <> all (public.instance_linked_servers()) then
    return '{"outcome": "server_not_allowed"}';
  elsif v_sequence is null then
    return '{"outcome": "malformed"}';
  elsif v_kind not in ('link.agreed', 'link.paused', 'link.resumed') then
    return jsonb_build_object('outcome', case when l.state = 'active' then 'unknown_kind' else 'link_paused' end);
  elsif v_kind = 'link.agreed' then
    -- it goes before older messages that still wait, so it does not pass over them
    if l.inviting then
      return '{"outcome": "malformed"}';
    end if;
    update public.remote_business_links set active_at = coalesce(active_at, now()), sequence_in = least(sequence_in, v_sequence - 1)
     where link_id = p_link_id;
    return '{"outcome": "applied"}';
  elsif l.active_at is null then
    return '{"outcome": "link_paused"}';
  elsif v_sequence <= l.sequence_in then
    return '{"outcome": "superseded"}';
  end if;
  update public.remote_business_links set sequence_in = v_sequence,
         they_paused_at = case v_kind when 'link.paused' then now() when 'link.resumed' then null else they_paused_at end
   where link_id = p_link_id;
  return '{"outcome": "applied"}';
end;
$fn$;
revoke execute on function public.remote_link_told(uuid, jsonb) from public, anon, authenticated;

-- Takes one message of another server, as raw bytes: checks it, takes it once and answers. The same id with other content is
-- kept for a person and changes nothing.
create function public.business_inbox_accept(p_method text, p_path text, p_headers jsonb, p_body_b64 text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_raw bytea;
  v_body jsonb;
  v jsonb;
  v_link uuid;
  v_event uuid;
  r public.business_inbox;
  v_answer jsonb;
begin
  begin
    v_raw := decode(p_body_b64, 'base64');
  exception when data_exception or statement_too_complex then
    v_raw := null;
  end;
  if p_method is distinct from 'POST' or p_path is distinct from '/business-inbox' or coalesce(octet_length(v_raw), 0) not between 1 and 262144 then
    return '{"outcome": "malformed"}';
  end if;
  v := public.business_message_verify(p_method, p_path, p_headers, v_raw);
  if v ->> 'outcome' <> 'verified' then
    return v;
  end if;
  v_link := (v ->> 'link_id')::uuid;
  v_event := (v ->> 'event')::uuid;
  begin
    v_body := convert_from(v_raw, 'UTF8')::jsonb;
  exception when data_exception or statement_too_complex then
    v_body := null;
  end;
  if jsonb_typeof(v_body) is distinct from 'object' or v_body ->> 'link_id' is distinct from v_link::text
     or v_body ->> 'kind' is null then
    return '{"outcome": "malformed"}';
  elsif not coalesce(v_body ->> 'method' = any (public.business_message_methods()), false) then
    return '{"outcome": "unknown_method"}';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('remote_link:' || v_link, 0));
  perform 1 from public.remote_business_links where link_id = v_link for update;
  -- the wait for the lock may have been for new keys: what the old ones opened is checked again
  v := public.business_message_verify(p_method, p_path, p_headers, v_raw);
  if v ->> 'outcome' <> 'verified' then
    return v;
  end if;
  select * into r from public.business_inbox where link_id = v_link and event_id = v_event;
  if r.event_id is not null then
    if r.digest = v ->> 'digest' then
      return jsonb_strip_nulls(jsonb_build_object('outcome', 'duplicate', 'answer', r.answer));
    end if;
    update public.business_inbox set conflict_digest = v ->> 'digest', conflict_body = convert_from(v_raw, 'UTF8'), conflict_at = now()
     where link_id = v_link and event_id = v_event and conflict_at is null;
    perform public.remote_link_attention(v_link, 'event_conflict');
    return '{"outcome": "event_conflict"}';
  end if;
  if v ->> 'by' = 'next' then
    perform public.remote_link_adopt(v_link);
  end if;
  if v ->> 'by' = 'claim' then
    v_answer := public.remote_link_claimed(v_link, (v ->> 'source')::uuid, v_body);
  else
    v_answer := public.remote_link_told(v_link, v_body);
  end if;
  -- only what was taken is remembered: a refusal changed nothing and is decided afresh when the message comes again
  if v_answer ->> 'outcome' in ('applied', 'superseded') and v_body ->> 'kind' <> 'link.open' then
    insert into public.business_inbox (link_id, event_id, workspace_id, generation, kind, digest, body, outcome, answer)
    select l.link_id, v_event, l.workspace_id, l.generation, v_body ->> 'kind', v ->> 'digest', convert_from(v_raw, 'UTF8'),
           v_answer ->> 'outcome', v_answer -> 'answer'
      from public.remote_business_links l where l.link_id = v_link;
  end if;
  return v_answer;
end;
$fn$;
revoke execute on function public.business_inbox_accept(text, text, jsonb, text) from public, anon, authenticated;
grant execute on function public.business_inbox_accept(text, text, jsonb, text) to service_role;

-- ── the schedule ─────────────────────────────────────────────────────────────
-- Once a day: the ticket of an invitation that ran out, and the keys of a link that ended a month ago, leave Vault.
create function public.remote_link_secrets_purge()
returns void language sql security definer set search_path = '' as $fn$
  update public.remote_link_invitations set ticket_secret_id = null where ticket_secret_id is not null and expires_at < now();
  delete from public.remote_link_handshakes h using public.remote_business_links l
   where l.link_id = h.link_id and l.ended_at < now() - make_interval(days => 30);
  update public.remote_business_links set out_secret_id = null, in_secret_id = null
   where ended_at < now() - make_interval(days => 30) and coalesce(out_secret_id, in_secret_id) is not null;
$fn$;
revoke execute on function public.remote_link_secrets_purge() from public, anon, authenticated;
grant execute on function public.remote_link_secrets_purge() to service_role;

do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('deskilo-business-outbox', '* * * * *', $job$select public.business_outbox_tick()$job$);
    perform cron.schedule('deskilo-remote-link-secrets', '43 3 * * *', $job$select public.remote_link_secrets_purge()$job$);
  else
    raise notice 'pg_cron unavailable: an operator runs business_outbox_tick() and remote_link_secrets_purge() instead';
  end if;
end;
$cron$;

-- ── the function ─────────────────────────────────────────────────────────────

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries, also_needs) values
('businessesOnOtherServers', 'interWorkspaceOrders', false, false, null, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries, also_needs = excluded.also_needs;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.businessesOnOtherServers', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","depends_on":["workspace.feature_flags.interWorkspaceOrders"],"process":"billingPayments"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the builtin template ready_salon names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_salon', 'Hair salon', 'For a small salon: two chairs, five appointments from a haircut to colour, open from Tuesday to Saturday.', 30, 'builtin', 1, '{salon}', '{salon}', '{business_kinds,booking_rules,closure_days,features,activities,services,class_rooms}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"salon","booking_rules":{"granularity":"half_day","open_weekdays":[2,3,4,5,6],"work_start_minutes":540,"half_boundary_minutes":780,"work_end_minutes":1110,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":true,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":true,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":false,"services":true,"sessionAppointments":true,"sessionFreelanceFees":false,"sessionNotices":true,"sessionPasses":true,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"session_rooms":[{"row_key":"r30000000000000000000000000000001","name":"Chair 1","capacity":1},{"row_key":"r30000000000000000000000000000002","name":"Chair 2","capacity":1}],"service_categories":[{"row_key":"r30000000000000000000000000000003","code":"cut","built_in":false,"label":"Cut and styling","sort_order":10,"rooms":["r30000000000000000000000000000001","r30000000000000000000000000000002"]},{"row_key":"r30000000000000000000000000000004","code":"colour","built_in":false,"label":"Colour","sort_order":20,"rooms":["r30000000000000000000000000000001","r30000000000000000000000000000002"]}],"services":[{"row_key":"r30000000000000000000000000000005","name":"Haircut","sort_order":10,"activity":"r30000000000000000000000000000003","duration_minutes":45,"offered_as":"appointment","usual_capacity":1},{"row_key":"r30000000000000000000000000000006","name":"Wash, cut and blow-dry","sort_order":20,"activity":"r30000000000000000000000000000003","duration_minutes":60,"offered_as":"appointment","usual_capacity":1},{"row_key":"r30000000000000000000000000000007","name":"Wash and blow-dry","sort_order":30,"activity":"r30000000000000000000000000000003","duration_minutes":30,"offered_as":"appointment","usual_capacity":1},{"row_key":"r30000000000000000000000000000008","name":"Children's haircut","sort_order":40,"activity":"r30000000000000000000000000000003","duration_minutes":30,"offered_as":"appointment","usual_capacity":1},{"row_key":"r30000000000000000000000000000009","name":"Hair colour","sort_order":50,"activity":"r30000000000000000000000000000004","duration_minutes":90,"offered_as":"appointment","usual_capacity":1}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Hair salon":{"de":"Friseursalon","fr":"Salon de coiffure","es":"Peluquería","it":"Salone di parrucchiere"},"For a small salon: two chairs, five appointments from a haircut to colour, open from Tuesday to Saturday.":{"de":"Für einen kleinen Salon: zwei Plätze, fünf Termine vom Haarschnitt bis zur Farbe, geöffnet von Dienstag bis Samstag.","fr":"Pour un petit salon : deux fauteuils, cinq rendez-vous de la coupe à la couleur, ouvert du mardi au samedi.","es":"Para una peluquería pequeña: dos sillones, cinco citas, del corte al color, abierta de martes a sábado.","it":"Per un piccolo salone: due poltrone, cinque appuntamenti dal taglio al colore, aperto dal martedì al sabato."},"Chair 1":{"de":"Platz 1","fr":"Fauteuil 1","es":"Sillón 1","it":"Poltrona 1"},"Chair 2":{"de":"Platz 2","fr":"Fauteuil 2","es":"Sillón 2","it":"Poltrona 2"},"Cut and styling":{"de":"Schnitt und Styling","fr":"Coupe et coiffage","es":"Corte y peinado","it":"Taglio e piega"},"Colour":{"de":"Farbe","fr":"Couleur","es":"Color","it":"Colore"},"Haircut":{"de":"Haarschnitt","fr":"Coupe","es":"Corte de pelo","it":"Taglio"},"Wash, cut and blow-dry":{"de":"Waschen, Schneiden, Föhnen","fr":"Shampoing, coupe et brushing","es":"Lavar, cortar y secar","it":"Shampoo, taglio e piega"},"Wash and blow-dry":{"de":"Waschen und Föhnen","fr":"Shampoing et brushing","es":"Lavar y secar","it":"Shampoo e piega"},"Children's haircut":{"de":"Kinderhaarschnitt","fr":"Coupe enfant","es":"Corte infantil","it":"Taglio bambini"},"Hair colour":{"de":"Haarfarbe","fr":"Coloration","es":"Coloración","it":"Tinta"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the builtin template ready_shop names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_shop', 'Small shop', 'For a small shop: three groups of goods, five articles to begin with, a box of twelve for buying in, open from Monday to Saturday.', 40, 'builtin', 1, '{shop}', '{shop}', '{business_kinds,booking_rules,closure_days,features,activities,services,item_groups,units}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"shop","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5,6],"work_start_minutes":600,"half_boundary_minutes":840,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":true,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":true,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":true,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":true,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":true,"stockLabels":false,"stockLots":true,"stockManagement":true,"stockReceiving":true,"stockRecipes":false,"stockReorder":true,"stockReturns":false,"stockScanning":true,"stockTagReads":false,"stockTags":false,"stockTakeOut":true,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":true,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"workspace_units":[{"row_key":"r50000000000000000000000000000001","code":"box_12","label":"Box of 12","dimension":"count","factor_num":12,"factor_den":1,"sort_order":500}],"service_categories":[{"row_key":"r50000000000000000000000000000002","code":"goods","built_in":false,"label":"Goods","sort_order":10,"rooms":[]}],"item_groups":[{"row_key":"r50000000000000000000000000000003","name":"Stationery"},{"row_key":"r50000000000000000000000000000004","name":"Gifts"},{"row_key":"r50000000000000000000000000000005","name":"Packaging"}],"services":[{"row_key":"r50000000000000000000000000000006","name":"Notebook","sort_order":10,"group":"r50000000000000000000000000000003","stockable":true,"sellable":true,"purchasable":true,"supply_class":"property","inventory_unit":"piece","activity":"r50000000000000000000000000000002"},{"row_key":"r50000000000000000000000000000007","name":"Ballpoint pen","sort_order":20,"group":"r50000000000000000000000000000003","stockable":true,"sellable":true,"purchasable":true,"supply_class":"property","inventory_unit":"piece","activity":"r50000000000000000000000000000002"},{"row_key":"r50000000000000000000000000000008","name":"Greeting card","sort_order":30,"group":"r50000000000000000000000000000003","stockable":true,"sellable":true,"purchasable":true,"supply_class":"property","inventory_unit":"piece","activity":"r50000000000000000000000000000002"},{"row_key":"r50000000000000000000000000000009","name":"Candle","sort_order":40,"group":"r50000000000000000000000000000004","stockable":true,"sellable":true,"purchasable":true,"supply_class":"property","inventory_unit":"piece","activity":"r50000000000000000000000000000002"},{"row_key":"r50000000000000000000000000000010","name":"Gift bag","sort_order":50,"group":"r50000000000000000000000000000005","stockable":true,"sellable":true,"purchasable":true,"supply_class":"property","inventory_unit":"piece","activity":"r50000000000000000000000000000002"}],"item_units":[{"row_key":"r50000000000000000000000000000011","item":"r50000000000000000000000000000007","base":"piece","unit":"box_12","factor_num":12,"factor_den":1,"default_purchase":true,"default_sale":false},{"row_key":"r50000000000000000000000000000012","item":"r50000000000000000000000000000009","base":"piece","unit":"box_12","factor_num":12,"factor_den":1,"default_purchase":true,"default_sale":false}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Small shop":{"de":"Kleiner Laden","fr":"Petite boutique","es":"Tienda pequeña","it":"Piccolo negozio"},"For a small shop: three groups of goods, five articles to begin with, a box of twelve for buying in, open from Monday to Saturday.":{"de":"Für einen kleinen Laden: drei Warengruppen, fünf Artikel für den Anfang, ein Zwölferkarton für den Einkauf, geöffnet von Montag bis Samstag.","fr":"Pour une petite boutique : trois familles d'articles, cinq articles pour commencer, un carton de douze pour les achats, ouvert du lundi au samedi.","es":"Para una tienda pequeña: tres grupos de artículos, cinco artículos para empezar, una caja de doce para las compras, abierta de lunes a sábado.","it":"Per un piccolo negozio: tre gruppi di articoli, cinque articoli per iniziare, una scatola da dodici per gli acquisti, aperto dal lunedì al sabato."},"Box of 12":{"de":"Karton mit 12 Stück","fr":"Carton de 12","es":"Caja de 12","it":"Scatola da 12"},"Goods":{"de":"Waren","fr":"Articles","es":"Artículos","it":"Articoli"},"Stationery":{"de":"Schreibwaren","fr":"Papeterie","es":"Papelería","it":"Cartoleria"},"Gifts":{"de":"Geschenke","fr":"Cadeaux","es":"Regalos","it":"Regali"},"Packaging":{"de":"Verpackung","fr":"Emballage","es":"Envoltorios","it":"Confezioni"},"Notebook":{"de":"Notizbuch","fr":"Carnet","es":"Cuaderno","it":"Quaderno"},"Ballpoint pen":{"de":"Kugelschreiber","fr":"Stylo à bille","es":"Bolígrafo","it":"Penna a sfera"},"Greeting card":{"de":"Grußkarte","fr":"Carte de vœux","es":"Tarjeta de felicitación","it":"Biglietto d'auguri"},"Candle":{"de":"Kerze","fr":"Bougie","es":"Vela","it":"Candela"},"Gift bag":{"de":"Geschenktüte","fr":"Sac cadeau","es":"Bolsa de regalo","it":"Sacchetto regalo"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the builtin template ready_practice names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_practice', 'Practice with appointments', 'For a small practice: one treatment room, a first and a follow-up appointment, a longer one, one by video, and a series of six treatments.', 20, 'builtin', 1, '{practice}', '{practice}', '{business_kinds,booking_rules,closure_days,features,activities,services,class_rooms,passes}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"practice","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":480,"half_boundary_minutes":780,"work_end_minutes":1080,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":true,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":true,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":false,"services":true,"sessionAppointments":true,"sessionFreelanceFees":false,"sessionNotices":true,"sessionPasses":true,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"session_rooms":[{"row_key":"r20000000000000000000000000000001","name":"Treatment room","capacity":1}],"service_categories":[{"row_key":"r20000000000000000000000000000002","code":"treatment","built_in":false,"label":"Treatment","sort_order":10,"rooms":["r20000000000000000000000000000001"]},{"row_key":"r20000000000000000000000000000003","code":"advice","built_in":false,"label":"Advice","sort_order":20,"rooms":["r20000000000000000000000000000001"]}],"services":[{"row_key":"r20000000000000000000000000000004","name":"First appointment","sort_order":10,"activity":"r20000000000000000000000000000002","duration_minutes":60,"offered_as":"appointment","usual_capacity":1},{"row_key":"r20000000000000000000000000000005","name":"Follow-up appointment","sort_order":20,"activity":"r20000000000000000000000000000002","duration_minutes":30,"offered_as":"appointment","usual_capacity":1},{"row_key":"r20000000000000000000000000000006","name":"Long appointment","sort_order":30,"activity":"r20000000000000000000000000000002","duration_minutes":90,"offered_as":"appointment","usual_capacity":1},{"row_key":"r20000000000000000000000000000007","name":"Video appointment","sort_order":40,"activity":"r20000000000000000000000000000003","duration_minutes":30,"offered_as":"appointment","usual_capacity":1,"delivery":"online"}],"session_entitlement_products":[{"row_key":"r20000000000000000000000000000008","name":"Series of 6 treatments","kind":"session_pass","sessions":6,"validity_days":365,"activities":["r20000000000000000000000000000002"]}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Practice with appointments":{"de":"Praxis mit Terminen","fr":"Cabinet sur rendez-vous","es":"Consulta con cita previa","it":"Studio su appuntamento"},"For a small practice: one treatment room, a first and a follow-up appointment, a longer one, one by video, and a series of six treatments.":{"de":"Für eine kleine Praxis: ein Behandlungsraum, Ersttermin und Folgetermin, ein längerer Termin, einer per Video und eine Serie von sechs Behandlungen.","fr":"Pour un petit cabinet : une salle de soins, un premier rendez-vous et un suivi, un rendez-vous plus long, un en vidéo et une série de six soins.","es":"Para una consulta pequeña: una sala de tratamiento, primera cita y cita de seguimiento, una cita más larga, una por vídeo y una serie de seis tratamientos.","it":"Per un piccolo studio: una sala trattamenti, il primo appuntamento e quello di controllo, uno più lungo, uno in video e un ciclo di sei trattamenti."},"Treatment room":{"de":"Behandlungsraum","fr":"Salle de soins","es":"Sala de tratamiento","it":"Sala trattamenti"},"Treatment":{"de":"Behandlung","fr":"Soins","es":"Tratamiento","it":"Trattamento"},"Advice":{"de":"Beratung","fr":"Conseil","es":"Asesoramiento","it":"Consulenza"},"First appointment":{"de":"Ersttermin","fr":"Premier rendez-vous","es":"Primera cita","it":"Primo appuntamento"},"Follow-up appointment":{"de":"Folgetermin","fr":"Rendez-vous de suivi","es":"Cita de seguimiento","it":"Appuntamento di controllo"},"Long appointment":{"de":"Langer Termin","fr":"Rendez-vous long","es":"Cita larga","it":"Appuntamento lungo"},"Video appointment":{"de":"Videotermin","fr":"Rendez-vous en vidéo","es":"Cita por vídeo","it":"Appuntamento in video"},"Series of 6 treatments":{"de":"Serie von 6 Behandlungen","fr":"Série de 6 soins","es":"Serie de 6 tratamientos","it":"Ciclo di 6 trattamenti"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the builtin template ready_freelancer names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_freelancer', 'Freelancer', 'For one person who works for clients: a first meeting, hours, days, a workshop and work at a fixed price, with quotes and invoices.', 60, 'builtin', 1, '{freelancer}', '{freelancer}', '{business_kinds,booking_rules,closure_days,features,activities,services}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"freelancer","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":540,"half_boundary_minutes":780,"work_end_minutes":1080,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":true,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":true,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"service_categories":[{"row_key":"r10000000000000000000000000000001","code":"advice","built_in":false,"label":"Advice","sort_order":10,"rooms":[]},{"row_key":"r10000000000000000000000000000002","code":"projects","built_in":false,"label":"Projects","sort_order":20,"rooms":[]}],"services":[{"row_key":"r10000000000000000000000000000003","name":"First meeting","sort_order":10,"activity":"r10000000000000000000000000000001","duration_minutes":60},{"row_key":"r10000000000000000000000000000004","name":"Hour of work","sort_order":20,"activity":"r10000000000000000000000000000002","duration_minutes":60},{"row_key":"r10000000000000000000000000000005","name":"Day of work","sort_order":30,"activity":"r10000000000000000000000000000002","duration_minutes":480},{"row_key":"r10000000000000000000000000000006","name":"Workshop","sort_order":40,"activity":"r10000000000000000000000000000001","duration_minutes":240},{"row_key":"r10000000000000000000000000000007","name":"Work at a fixed price","sort_order":50,"activity":"r10000000000000000000000000000002"}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Freelancer":{"de":"Freiberuflich tätig","fr":"Indépendant","es":"Profesional autónomo","it":"Libero professionista"},"For one person who works for clients: a first meeting, hours, days, a workshop and work at a fixed price, with quotes and invoices.":{"de":"Für eine Person, die für Kunden arbeitet: Erstgespräch, Stunden, Tage, ein Workshop und Arbeit zum Festpreis, mit Angeboten und Rechnungen.","fr":"Pour une personne qui travaille pour des clients : premier entretien, heures, journées, atelier et travail au forfait, avec devis et factures.","es":"Para una persona que trabaja para clientes: primera reunión, horas, jornadas, un taller y trabajo a precio cerrado, con presupuestos y facturas.","it":"Per una persona che lavora per i clienti: primo incontro, ore, giornate, un workshop e lavoro a prezzo fisso, con preventivi e fatture."},"Advice":{"de":"Beratung","fr":"Conseil","es":"Asesoramiento","it":"Consulenza"},"Projects":{"de":"Projekte","fr":"Projets","es":"Proyectos","it":"Progetti"},"First meeting":{"de":"Erstgespräch","fr":"Premier entretien","es":"Primera reunión","it":"Primo incontro"},"Hour of work":{"de":"Arbeitsstunde","fr":"Heure de travail","es":"Hora de trabajo","it":"Ora di lavoro"},"Day of work":{"de":"Arbeitstag","fr":"Journée de travail","es":"Jornada de trabajo","it":"Giornata di lavoro"},"Workshop":{"de":"Workshop","fr":"Atelier","es":"Taller","it":"Workshop"},"Work at a fixed price":{"de":"Arbeit zum Festpreis","fr":"Travail au forfait","es":"Trabajo a precio cerrado","it":"Lavoro a prezzo fisso"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the builtin template association_fr names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":3,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":9,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":23,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":29,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- the builtin template ready_service names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_service', 'Service business', 'For a small business that works at its customers'': a first visit, a call-out, hours of work and regular maintenance, with quotes and invoices.', 50, 'builtin', 1, '{service}', '{service}', '{business_kinds,booking_rules,closure_days,features,activities,services}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"service","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":480,"half_boundary_minutes":720,"work_end_minutes":1020,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":true,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":true,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":true,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":true,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"service_categories":[{"row_key":"r40000000000000000000000000000001","code":"work","built_in":false,"label":"Work on site","sort_order":10,"rooms":[]},{"row_key":"r40000000000000000000000000000002","code":"care","built_in":false,"label":"Maintenance","sort_order":20,"rooms":[]}],"services":[{"row_key":"r40000000000000000000000000000003","name":"First visit","sort_order":10,"activity":"r40000000000000000000000000000001","duration_minutes":45},{"row_key":"r40000000000000000000000000000004","name":"Call-out","sort_order":20,"activity":"r40000000000000000000000000000001"},{"row_key":"r40000000000000000000000000000005","name":"Hour of work","sort_order":30,"activity":"r40000000000000000000000000000001","duration_minutes":60},{"row_key":"r40000000000000000000000000000006","name":"Regular maintenance","sort_order":40,"activity":"r40000000000000000000000000000002","duration_minutes":120}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Service business":{"de":"Dienstleistungsbetrieb","fr":"Entreprise de services","es":"Empresa de servicios","it":"Impresa di servizi"},"For a small business that works at its customers': a first visit, a call-out, hours of work and regular maintenance, with quotes and invoices.":{"de":"Für einen kleinen Betrieb, der bei seinen Kunden arbeitet: Erstbesuch, Anfahrt, Arbeitsstunden und regelmäßige Wartung, mit Angeboten und Rechnungen.","fr":"Pour une petite entreprise qui travaille chez ses clients : première visite, déplacement, heures de travail et entretien régulier, avec devis et factures.","es":"Para una pequeña empresa que trabaja en casa de sus clientes: primera visita, desplazamiento, horas de trabajo y mantenimiento regular, con presupuestos y facturas.","it":"Per una piccola impresa che lavora dai suoi clienti: prima visita, uscita, ore di lavoro e manutenzione regolare, con preventivi e fatture."},"Work on site":{"de":"Arbeiten vor Ort","fr":"Travaux sur place","es":"Trabajos a domicilio","it":"Lavori sul posto"},"Maintenance":{"de":"Wartung","fr":"Entretien","es":"Mantenimiento","it":"Manutenzione"},"First visit":{"de":"Erstbesuch","fr":"Première visite","es":"Primera visita","it":"Prima visita"},"Call-out":{"de":"Anfahrt","fr":"Déplacement","es":"Desplazamiento","it":"Uscita"},"Hour of work":{"de":"Arbeitsstunde","fr":"Heure de travail","es":"Hora de trabajo","it":"Ora di lavoro"},"Regular maintenance":{"de":"Regelmäßige Wartung","fr":"Entretien régulier","es":"Mantenimiento regular","it":"Manutenzione regolare"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the builtin template ready_studio names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates (key, name, description, sort_order, visibility, schema_version, tags, kinds, entities, floor_plan, configuration, words)
values ('ready_studio', 'Yoga and movement studio', 'For a small studio: one room, yoga and Pilates classes, a beginners'' course, private lessons, a trial class and a pass for ten classes.', 10, 'builtin', 1, '{studio}', '{studio}', '{business_kinds,booking_rules,closure_days,features,activities,services,class_rooms,passes}',
  $tpl$[]$tpl$::jsonb,
  $cfg${"workspace":{"business_kind":"studio","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5,6],"work_start_minutes":480,"half_boundary_minutes":780,"work_end_minutes":1260,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":true,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesOnOtherServers":false,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":false,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":false,"clientRecords":false,"coOwner":false,"configurableSettings":true,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":false,"customerItemCodes":false,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"dataTakeOn":true,"decisionSurface":false,"deletionRequests":true,"deliveryCharges":false,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"employees":false,"environmentPairs":false,"eventsTab":true,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"interWorkspaceOrders":false,"invoiceAddressWindow":false,"invoiceCreditNotes":true,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":true,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":true,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":true,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":true,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":false,"placeFeedback":false,"planDecor":false,"planMemberPhotos":false,"planObjectDelete":false,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"projectMilestones":false,"projectSchedule":false,"projectTime":false,"promotions":false,"publicHolidays":false,"publicListings":true,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":true,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":false,"seriesBooking":true,"serviceCategories":true,"serviceFulfilment":false,"services":true,"sessionAppointments":true,"sessionFreelanceFees":false,"sessionNotices":true,"sessionPasses":true,"sessionRequests":true,"sessionRoomHire":false,"sessionRoomReservations":true,"sessions":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":false,"spaceInquiries":true,"spaceQrCodes":false,"spaceRental":false,"standaloneInvoicing":true,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockRecipes":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":true,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":true,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":true,"workspaceStatus":true,"workspaceVocabulary":false}},"tables":{"session_rooms":[{"row_key":"r60000000000000000000000000000001","name":"Practice room","capacity":12}],"service_categories":[{"row_key":"r60000000000000000000000000000002","code":"yoga","built_in":false,"label":"Yoga","sort_order":10,"rooms":["r60000000000000000000000000000001"]},{"row_key":"r60000000000000000000000000000003","code":"pilates","built_in":false,"label":"Pilates","sort_order":20,"rooms":["r60000000000000000000000000000001"]}],"services":[{"row_key":"r60000000000000000000000000000004","name":"Yoga class","sort_order":10,"activity":"r60000000000000000000000000000002","duration_minutes":60,"offered_as":"class","usual_capacity":12},{"row_key":"r60000000000000000000000000000005","name":"Gentle yoga","sort_order":20,"activity":"r60000000000000000000000000000002","duration_minutes":75,"offered_as":"class","usual_capacity":12},{"row_key":"r60000000000000000000000000000006","name":"Pilates class","sort_order":30,"activity":"r60000000000000000000000000000003","duration_minutes":55,"offered_as":"class","usual_capacity":10},{"row_key":"r60000000000000000000000000000007","name":"Yoga course for beginners","sort_order":40,"activity":"r60000000000000000000000000000002","duration_minutes":75,"offered_as":"course","usual_capacity":10},{"row_key":"r60000000000000000000000000000008","name":"Private lesson","sort_order":50,"activity":"r60000000000000000000000000000002","duration_minutes":60,"offered_as":"appointment","usual_capacity":1}],"session_entitlement_products":[{"row_key":"r60000000000000000000000000000009","name":"Trial class","kind":"trial","sessions":1,"validity_days":30,"activities":["r60000000000000000000000000000002","r60000000000000000000000000000003"]},{"row_key":"r60000000000000000000000000000010","name":"Pass for 10 classes","kind":"session_pass","sessions":10,"validity_days":180,"activities":["r60000000000000000000000000000002","r60000000000000000000000000000003"]}]},"holidays":{"years":2}}$cfg$::jsonb,
  $words${"Yoga and movement studio":{"de":"Yoga- und Bewegungsstudio","fr":"Studio de yoga et de mouvement","es":"Estudio de yoga y movimiento","it":"Studio di yoga e movimento"},"For a small studio: one room, yoga and Pilates classes, a beginners' course, private lessons, a trial class and a pass for ten classes.":{"de":"Für ein kleines Studio: ein Raum, Yoga- und Pilatesstunden, ein Anfängerkurs, Einzelstunden, eine Probestunde und eine Zehnerkarte.","fr":"Pour un petit studio : une salle, des cours de yoga et de Pilates, un stage pour débuter, des cours particuliers, un cours d'essai et une carte de dix cours.","es":"Para un estudio pequeño: una sala, clases de yoga y pilates, un curso para principiantes, clases particulares, una clase de prueba y un bono de diez clases.","it":"Per un piccolo studio: una sala, lezioni di yoga e pilates, un corso per principianti, lezioni individuali, una lezione di prova e un carnet da dieci lezioni."},"Practice room":{"de":"Übungsraum","fr":"Salle de cours","es":"Sala de clases","it":"Sala lezioni"},"Yoga":{"de":"Yoga","fr":"Yoga","es":"Yoga","it":"Yoga"},"Pilates":{"de":"Pilates","fr":"Pilates","es":"Pilates","it":"Pilates"},"Yoga class":{"de":"Yogastunde","fr":"Cours de yoga","es":"Clase de yoga","it":"Lezione di yoga"},"Gentle yoga":{"de":"Sanftes Yoga","fr":"Yoga doux","es":"Yoga suave","it":"Yoga dolce"},"Pilates class":{"de":"Pilatesstunde","fr":"Cours de Pilates","es":"Clase de pilates","it":"Lezione di pilates"},"Yoga course for beginners":{"de":"Yogakurs für Anfänger","fr":"Stage de yoga pour débutants","es":"Curso de yoga para principiantes","it":"Corso di yoga per principianti"},"Private lesson":{"de":"Einzelstunde","fr":"Cours particulier","es":"Clase particular","it":"Lezione individuale"},"Trial class":{"de":"Probestunde","fr":"Cours d'essai","es":"Clase de prueba","it":"Lezione di prova"},"Pass for 10 classes":{"de":"Zehnerkarte","fr":"Carte de 10 cours","es":"Bono de 10 clases","it":"Carnet da 10 lezioni"}}$words$::jsonb)
on conflict (key) where owner_workspace_id is null do update set name = excluded.name, description = excluded.description, sort_order = excluded.sort_order, visibility = excluded.visibility, schema_version = excluded.schema_version, tags = excluded.tags, kinds = excluded.kinds, entities = excluded.entities, floor_plan = excluded.floor_plan, configuration = excluded.configuration, words = excluded.words;

-- the level money/invoices lists businessesOnOtherServers (dart run tool/build_setup_steps.dart)
-- restates 1438
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","meetingRooms","parking","externalRooms","spaceRental"],"ends":["guestParticipation"],"needs":[]},{"level":"measured","features":["autoCheckInOut","nfcSeatTags","capacityKpi"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","numberSequences","workspaceStatus","invoiceSettlement","invoiceJourney","invoicingWizard","invoiceEmail","standaloneInvoicing","billingCustomers","paymentTermProfiles","invoiceCreditNotes","businessesOnOtherServers"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","scheduledExpenses","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"statements"}]},{"level":"full","features":["purchases","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","unitsOfMeasure"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary","dataTakeOn"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":3,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","for_places":true,"features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","for_places":true,"features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","for_places":true,"features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery","stockRecipes"]},{"addition":"sessions","process":"money","needs":"statements","features":["sessions","sessionPasses","sessionNotices","sessionAppointments","sessionRequests"]},{"addition":"teachers","process":"money","needs":"statements","features":["sessionRoomReservations","sessionRoomHire","sessionFreelanceFees"]},{"addition":"member_invoices","process":"money","needs":"invoices","features":["usageRecords","expenseRepartitionWizard","memberPaymentTerms","usageReport","subscriptionInvoices","usageInvoices","expenseRepartition","settlementFold","useCatalogue"]},{"addition":"quotes","process":"money","needs":"invoices","features":["customerQuotes"]},{"addition":"orders","process":"money","needs":"invoices","features":["salesOrders","oneTimeCustomers","deliveryCharges","customerItemCodes","interWorkspaceOrders"]},{"addition":"projects","process":"money","needs":"invoices","features":["serviceFulfilment","projectSchedule","projectTime","projectMilestones"]},{"addition":"till","process":"money","needs":"invoices","features":["counterReceipts","counterTillSessions","counterOfflineCash","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","counterStockOnKeys","tillCategories","counterTagSales","counterTseDe","counterIscaFr"]},{"addition":"premises","process":"purchases","needs":"full","features":["premisesLease","assetRegister"]},{"addition":"sites","process":"operations","needs":"basic","features":["multiSite"]},{"addition":"client_records","process":"community","needs":"basic","features":["clientRecords"]},{"addition":"staff","process":"community","needs":"basic","features":["memberAbsences","employees"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design","member_invoices"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock","member_invoices","sites","client_records","staff"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

-- a connection with a business on another server waits for this side, or a message did not arrive: one entry each
-- restates 1437: 26 of 161 lines change
create or replace function public.my_waiting_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_requests jsonb;
  v_joins jsonb;
  v_links jsonb;
  v_invoices jsonb;
  v_orders jsonb;
  v_servers jsonb;
begin
  -- a personal read across businesses: no one, or an assistant acting for someone, reads nothing
  if auth.uid() is null then
    return '[]'::jsonb;
  end if;
  if public.mcp_is_delegated() then
    return '[]'::jsonb;
  end if;

  -- each kind is one statement over all the businesses; one that is refused leaves its variable null and the others stand
  begin
    -- reading a request depends on its type and on being one of its two people: asked once for each, not once per request
    with readable as materialized (
      select k.me, k.type, k.involved,
             public.event_readable_by(k.me, k.workspace_id, k.type, case when k.involved then k.me end, null) as yes
        from (select distinct m.id as me, m.workspace_id, e.type,
                     coalesce(m.id in (e.actor_member_id, e.subject_member_id), false) as involved
                from public.members m
                join public.events e on e.workspace_id = m.workspace_id and e.status = 'pending'
               where m.user_id = auth.uid() and m.status = 'active') k)
    select coalesce(jsonb_object_agg(x.ws, x.said) filter (where not x.joining), '{}'::jsonb),
           coalesce(jsonb_object_agg(x.ws, x.said) filter (where x.joining), '{}'::jsonb)
      into v_requests, v_joins
      from (select e.workspace_id as ws, e.type = 'member_join' as joining,
                   jsonb_build_object('count', count(*), 'since', min(e.created_at)) as said
              from public.members me
              join public.events e on e.workspace_id = me.workspace_id and e.status = 'pending'
              join readable r on r.me = me.id and r.type = e.type and r.yes
                   and r.involved = coalesce(me.id in (e.actor_member_id, e.subject_member_id), false)
             where me.user_id = auth.uid() and me.status = 'active'
               -- an older one is settled by sweep_pending_events the moment its business opens: nobody would find it there
               and e.created_at >= now() - make_interval(days => 7)
               and public.event_type_waits_for_decision(e.type) is true
               and not exists (select 1 from public.event_decisions d where d.event_id = e.id and d.member_id = me.id)
               and public.booking_event_visible(e.workspace_id, e.reservation_id)
               and (exists (select 1 from public.request_deciders(e) d where d.member_id = me.id)
                    or public.request_decided_alone(e, me.id)
                    -- the owner decides their own where the rule of the business lets them; what is about themselves not
                    -- where the rule asks one person after another, and never through an assistant
                    or (me.is_owner and e.actor_member_id = me.id
                        and coalesce((select vp.owner_may_self_validate
                                         and (e.subject_member_id <> me.id
                                              or (not coalesce(vp.sequential, false) and not public.mcp_is_delegated()))
                                        from public.effective_validation_policy(e.workspace_id, e.type) vp), false)))
             group by 1, 2) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_requests := null;
    v_joins := null;
  end;

  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_links
      from (select l.target_workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(l.requested_at)) as said
              from (select b.target_workspace_id, b.requested_at from public.billing_party_links b where b.state = 'requested'
                    union all
                    select p.target_workspace_id, p.requested_at from public.party_links p where p.state = 'requested') l
              join public.members me on me.workspace_id = l.target_workspace_id
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_links := null;
  end;

  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_invoices
      from (select i.workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(i.created_datetime)) as said
              from public.members me
              cross join lateral public.einvoice_inbox_rights(me.workspace_id) r
              join public.einvoice_inbox i on i.workspace_id = me.workspace_id and i.status = 'received'
                   and (i.origin = 'file' and r.files
                        or i.source_invoice_id is not null and r.linked and not exists (
                             select 1 from public.purchase_sources s join public.purchase_documents d on d.id = s.purchase_id
                              where s.workspace_id = i.workspace_id and s.source_kind = 'inbox' and s.source_id = i.id
                                and d.state in ('draft', 'pending')))
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_invoices := null;
  end;

  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_orders
      from (select me.workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(w.since)) as said
              from public.members me
              cross join lateral public.interworkspace_rights(me.workspace_id) r
              cross join lateral (
                select o.proposed_at as since from public.interworkspace_orders o
                 where o.state = 'proposed'
                   and (r.sells and o.workspace_id = me.workspace_id and o.origin = 'purchase_order'
                        or r.buys and o.buyer_workspace_id = me.workspace_id and o.origin <> 'purchase_order')
                   and public.interworkspace_stands(o) and public.interworkspace_current(o)
                union all
                -- a wish the seller took into its draft was answered
                select c.made_at from public.interworkspace_changes c join public.interworkspace_orders o on o.id = c.order_id
                 where c.state = 'pending' and c.agreed_at is null and o.state = 'linked'
                   and (r.sells and o.workspace_id = me.workspace_id and c.side = 'buyer'
                        or r.buys and o.buyer_workspace_id = me.workspace_id and c.side = 'seller')
                   and public.interworkspace_tells(o)) w
             where me.user_id = auth.uid() and me.status = 'active'
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_orders := null;
  end;

  -- connections with businesses on other servers: agree to one or to its new keys, or look at a message that did not arrive
  begin
    select coalesce(jsonb_object_agg(x.ws, x.said), '{}'::jsonb) into v_servers
      from (select me.workspace_id as ws, jsonb_build_object('count', count(*), 'since', min(w.since)) as said
              from public.members me
              join public.remote_business_links l on l.workspace_id = me.workspace_id and l.ended_at is null
              left join public.remote_link_handshakes h on h.link_id = l.link_id and h.inviting and l.active_at is not null
                   and h.generation > l.generation
              cross join lateral (values (l.attention is not null, l.attention_at),
                                         (l.state = 'waiting_us' and public.is_admin_of(l.workspace_id), l.created_datetime),
                                         (h.link_id is not null and public.is_admin_of(l.workspace_id), null)) w(waits, since)
             where me.user_id = auth.uid() and me.status = 'active' and w.waits
               and public.feature_effective(me.workspace_id, 'businessesOnOtherServers')
               and public.has_permission(me.workspace_id, case l.side when 'buyer' then 'managePurchases' else 'manageBillingCustomers' end)
             group by 1) x;
  exception when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' then
    v_servers := null;
  end;

  -- the rights decide here, once per business, what of the above leaves the server
  return coalesce((
    with b as materialized (
      select me.workspace_id as id,
             (me.is_admin or me.is_owner) and public.has_permission(me.workspace_id, 'manageMembers') as links,
             (select r.files or r.linked from public.einvoice_inbox_rights(me.workspace_id) r) as invoices,
             (select r.sells or r.buys from public.interworkspace_rights(me.workspace_id) r) as orders,
             public.has_permission(me.workspace_id, 'managePurchases') or public.has_permission(me.workspace_id, 'manageBillingCustomers') as servers
        from public.members me
       where me.user_id = auth.uid() and me.status = 'active')
    select jsonb_agg(jsonb_build_object('workspace_id', b.id, 'failed', (
               select coalesce(jsonb_agg(k.kind order by k.at), '[]'::jsonb)
                 from (values (1, 'requests', true, v_requests), (2, 'joins', true, v_joins),
                              (3, 'links', b.links, v_links), (4, 'invoices', b.invoices, v_invoices), (5, 'orders', b.orders, v_orders),
                              (6, 'other_servers', b.servers, v_servers)) k(at, kind, mine, read)
                where k.mine and k.read is null))
             || (select coalesce(jsonb_object_agg(k.kind, coalesce(k.read -> b.id::text, '{"count": 0}'::jsonb)), '{}'::jsonb)
                   from (values ('requests', true, v_requests), ('joins', true, v_joins),
                                ('links', b.links, v_links), ('invoices', b.invoices, v_invoices), ('orders', b.orders, v_orders),
                                ('other_servers', b.servers, v_servers)) k(kind, mine, read)
                  where k.mine and k.read is not null)
             order by b.id)
      from b), '[]'::jsonb);
end;
$fn$;

revoke execute on function public.my_waiting_v1() from public, anon;
grant execute on function public.my_waiting_v1() to authenticated;

-- ── the shipped privacy notice ───────────────────────────────────────────────
-- The app asks for the version the server publishes. The text now says what a server receives when a business connects with one
-- there, so the shipped notice is published under the version of the new text, and everybody is asked once more. A notice an
-- operator has published is their own and stays: publish_privacy_notice takes the mark "seeded" off.
do $notice$
declare v_manifest jsonb;
begin
  update public.privacy_notices set status = 'superseded'
   where space_id is null and status = 'published' and manifest ->> 'seeded' = 'true'
  returning manifest into v_manifest;
  if v_manifest is not null then
    insert into public.privacy_notices (space_id, version, manifest, status, published_at)
    values (null, '2026-12-29', v_manifest, 'published', now());
  end if;
end $notice$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1489);
