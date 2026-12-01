-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; four new functions; export_workspace_records restated for the links this business was asked; one export
-- table row; nothing stored changes)
--
-- #4168 (leaf 1) -- a billing customer linked to the business it is. A seller's billing customer may be a business that
-- uses DesKilo too (Lindner Beratung, the practice ws-7, is a customer of the freelancer Kessler Conseil). The seller asks to
-- link the customer to that business; an admin of THAT business confirms or refuses; either side revokes. A link only
-- says who the customer is: it reads nothing and grants nothing -- an invoice stays readable only through the explicit
-- grant of 0910.
--
--   * `billing_party_links`: one row per request (the seller's workspace and billing customer, the business asked, the
--     state requested -> confirmed | refused, then revoked; who asked, decided and revoked, and when). The row is both the
--     request and the lasting state; a new request after a refusal is a new row. At most one live (requested or
--     confirmed) link per customer and business. The seller reads its rows under its table guards (the rights that read
--     billing customers); the asked business reads them only through `billing_party_links_asked_v1`, which shows the
--     asking business's name and the customer's display name and nothing else of the seller.
--   * `request_billing_party_link_v1(ws, member, target, request id)` (manageBillingCustomers),
--     `decide_billing_party_link_v1(link, accept)` (an admin of the asked business),
--     `revoke_billing_party_link_v1(link)` (either side) and the reader. Replays by request id answer the same row.
--   * the events and validation path cannot carry it: an event's actor and subject are members of its workspace
--     (events_actor_member_id_same_workspace, events_subject_member_id_same_workspace) and the asker belongs to another.
--   * export: the seller's rows are an export table; the asked business's export carries the links asked of it (the
--     asking business's name, the state and the dates; never the other business's member ids). Erasure: a link goes
--     with its billing customer (on delete cascade); the people who asked, decided or revoked are member ids, kept as an
--     event's actor is when a member leaves.

create table public.billing_party_links (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  member_id uuid not null,
  target_workspace_id uuid not null references public.workspaces(id) on delete cascade,
  state text not null default 'requested' check (state in ('requested', 'confirmed', 'refused', 'revoked')),
  request_id uuid not null,
  requested_by uuid references public.members(id) on delete set null,
  requested_at timestamptz not null default now(),
  decided_by uuid references public.members(id) on delete set null,
  decided_at timestamptz,
  revoked_by uuid references public.members(id) on delete set null,
  revoked_at timestamptz,
  foreign key (workspace_id, member_id) references public.members(workspace_id, id) on delete cascade,
  check (target_workspace_id <> workspace_id),
  check ((state = 'requested') = (decided_at is null and revoked_at is null) or state = 'revoked'),
  unique (workspace_id, request_id)
);
select public.ensure_system_columns('billing_party_links');
select public.ensure_table_guards('public.billing_party_links', array['manageBillingCustomers', 'issueInvoices', 'viewFinances']);
create unique index billing_party_links_one_live on public.billing_party_links (member_id, target_workspace_id)
  where state in ('requested', 'confirmed');
create index billing_party_links_target_idx on public.billing_party_links (target_workspace_id);

-- the display name of a billing customer: its company, else its name
create or replace function public.billing_party_display_name(p_member_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select coalesce(nullif(b.company, ''), nullif(trim(b.first_name || ' ' || b.last_name), ''), '')
    from public.billing_parties b where b.member_id = p_member_id
$fn$;
revoke execute on function public.billing_party_display_name(uuid) from public, anon, authenticated;

-- the answer every command gives: the link as its own side reads it
create or replace function public.billing_party_link_answer(l public.billing_party_links, p_replayed boolean)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('link_id', l.id, 'state', l.state, 'target_workspace_id', l.target_workspace_id,
                            'requested_at', l.requested_at, 'decided_at', l.decided_at, 'revoked_at', l.revoked_at,
                            'replayed', p_replayed)
$fn$;
revoke execute on function public.billing_party_link_answer(public.billing_party_links, boolean) from public, anon, authenticated;

-- the seller asks to link one of its billing customers to the business it is
create or replace function public.request_billing_party_link_v1(
  p_workspace_id uuid, p_member_id uuid, p_target_workspace_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.billing_party_links;
  v_me uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageBillingCustomers') then
    raise exception 'only someone who manages the billing customers asks for a link' using errcode = 'DKN01';
  end if;
  if p_request_id is null then
    raise exception 'a link request names its request id' using errcode = 'DKU07';
  end if;
  select * into l from public.billing_party_links where workspace_id = p_workspace_id and request_id = p_request_id;
  if l.id is not null then
    if l.member_id <> p_member_id or l.target_workspace_id <> p_target_workspace_id then
      raise exception 'this request id was used for another link' using errcode = 'DKU07';
    end if;
    return public.billing_party_link_answer(l, true);
  end if;
  if not exists (select 1 from public.billing_parties b where b.member_id = p_member_id and b.workspace_id = p_workspace_id) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  if p_target_workspace_id is null or p_target_workspace_id = p_workspace_id
     or not exists (select 1 from public.workspaces w where w.id = p_target_workspace_id) then
    raise exception 'a billing customer is linked to another business that exists' using errcode = 'DKU06';
  end if;
  -- a live link of this customer to this business is the answer: asked twice, it is asked once
  select * into l from public.billing_party_links
   where member_id = p_member_id and target_workspace_id = p_target_workspace_id and state in ('requested', 'confirmed');
  if l.id is not null then
    return public.billing_party_link_answer(l, true);
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, request_id, requested_by)
  values (p_workspace_id, p_member_id, p_target_workspace_id, p_request_id, v_me)
  returning * into l;
  return public.billing_party_link_answer(l, false);
end;
$fn$;
revoke execute on function public.request_billing_party_link_v1(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.request_billing_party_link_v1(uuid, uuid, uuid, uuid) to authenticated;

-- an admin of the business asked confirms or refuses; the same decision again is the same answer
create or replace function public.decide_billing_party_link_v1(p_link_id uuid, p_accept boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.billing_party_links;
  v_me uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'only an admin of the business asked decides a link' using errcode = 'DKN01';
  end if;
  select * into l from public.billing_party_links where id = p_link_id for update;
  -- a link the caller may not decide is unknown to it: its existence is not told
  if l.id is null or not public.is_admin_of(l.target_workspace_id) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  if p_accept is null then
    raise exception 'a decision confirms or refuses' using errcode = 'DKU07';
  end if;
  if l.state <> 'requested' then
    if (l.state = 'confirmed' and p_accept) or (l.state = 'refused' and not p_accept) then
      return public.billing_party_link_answer(l, true);
    end if;
    raise exception 'already decided' using errcode = 'DKD01';
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = l.target_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  update public.billing_party_links
     set state = case when p_accept then 'confirmed' else 'refused' end, decided_by = v_me, decided_at = now()
   where id = l.id
  returning * into l;
  return public.billing_party_link_answer(l, false);
end;
$fn$;
revoke execute on function public.decide_billing_party_link_v1(uuid, boolean) from public, anon;
grant execute on function public.decide_billing_party_link_v1(uuid, boolean) to authenticated;

-- either side ends a link: the seller (who manages its billing customers) or an admin of the business asked
create or replace function public.revoke_billing_party_link_v1(p_link_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.billing_party_links;
  v_me uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'only either side of a link ends it' using errcode = 'DKN01';
  end if;
  select * into l from public.billing_party_links where id = p_link_id for update;
  if l.id is null or not (public.has_permission(l.workspace_id, 'manageBillingCustomers') or public.is_admin_of(l.target_workspace_id)) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  if l.state = 'revoked' then
    return public.billing_party_link_answer(l, true);
  end if;
  if l.state = 'refused' then
    raise exception 'already decided' using errcode = 'DKD01';
  end if;
  select m.id into v_me from public.members m
   where m.user_id = auth.uid() and m.status = 'active' and m.workspace_id in (l.workspace_id, l.target_workspace_id)
   order by (m.workspace_id = l.workspace_id) desc limit 1;
  update public.billing_party_links set state = 'revoked', revoked_by = v_me, revoked_at = now()
   where id = l.id
  returning * into l;
  return public.billing_party_link_answer(l, false);
end;
$fn$;
revoke execute on function public.revoke_billing_party_link_v1(uuid) from public, anon;
grant execute on function public.revoke_billing_party_link_v1(uuid) to authenticated;

-- what an admin of a business reads of the links other businesses asked of it: the asking business's name and the
-- customer's display name, the state and the dates; nothing else of the seller
create or replace function public.billing_party_links_asked_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.is_admin_of(p_workspace_id) then
    raise exception 'only an admin of this business reads the links asked of it' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('link_id', l.id, 'seller', w.name,
                                        'customer', public.billing_party_display_name(l.member_id), 'state', l.state,
                                        'requested_at', l.requested_at, 'decided_at', l.decided_at, 'revoked_at', l.revoked_at)
                     order by l.requested_at desc, l.id)
      from public.billing_party_links l join public.workspaces w on w.id = l.workspace_id
     where l.target_workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.billing_party_links_asked_v1(uuid) from public, anon;
grant execute on function public.billing_party_links_asked_v1(uuid) to authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('billing_party_links', null);
-- END EXPORT TABLE ROWS

-- restates 1047: 11 of 51 lines change
create or replace function public.export_workspace_records(p_workspace_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $fn$
declare
  v_left_out text[] := public.system_column_names() || array['workspace_id', 'source_xml'];
  v_table text;
  v_permission text;
  v_columns text[];
  v_rows jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only someone who may export this workspace''s data reads its records'
      using errcode = 'DKN01';
  end if;
  for v_table, v_permission in select t.table_name, t.required_permission from public.export_tables t order by t.ord loop
    -- a table some right guards (the till's cash, the track IDs, the filing profiles, the privacy records) is left out
    -- of an export for whoever lacks that right
    if v_permission is not null and not public.has_permission(p_workspace_id, v_permission) then
      continue;
    end if;
    select array_agg(c.column_name::text order by c.ordinal_position) into v_columns
      from information_schema.columns c
     where c.table_schema = 'public' and c.table_name = v_table
       and c.column_name <> all (v_left_out);
    execute format(
      'select coalesce(jsonb_agg(jsonb_build_array(%s) order by created_datetime), ''[]''::jsonb)
         from public.%I where workspace_id = $1',
      (select string_agg(format('%I', c), ', ') from unnest(v_columns) c), v_table)
      into v_rows using p_workspace_id;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'table', v_table, 'columns', to_jsonb(v_columns), 'rows', v_rows));
  end loop;
  -- #4168: the links other businesses asked of this one, as this business confirmed or refused them: the asking business's
  -- name, the state and the dates -- never the other business's member ids
  if exists (select 1 from public.billing_party_links l where l.target_workspace_id = p_workspace_id) then
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'table', 'billing_party_links_as_target',
      'columns', '["seller", "state", "requested_at", "decided_at", "revoked_at"]'::jsonb,
      'rows', (select coalesce(jsonb_agg(jsonb_build_array(w.name, l.state, l.requested_at, l.decided_at, l.revoked_at)
                                         order by l.requested_at, l.id), '[]'::jsonb)
                 from public.billing_party_links l join public.workspaces w on w.id = l.workspace_id
                where l.target_workspace_id = p_workspace_id)));
  end if;
  return v_out;
end;
$fn$;
revoke execute on function public.export_workspace_records(uuid) from public, anon;
grant execute on function public.export_workspace_records(uuid) to authenticated, service_role;

select public.set_deskilo_schema_version(1048);
