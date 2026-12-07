-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two tables; one column on the link codes; seven new functions; a new event type with its two triggers; the two
-- event-type functions restated with it; two export table rows; nothing stored changes)
--
-- #4690 step 3 -- a teacher or a supplier linked to the DesKilo business it is (a freelancer who teaches here, a supplier
-- that runs its own DesKilo). The same consent as billing_party_links (1048, 1049, 1059): the host asks with the link
-- code the other business gave it; an admin of THAT business confirms or refuses; either side revokes. A link only says
-- who the teacher or supplier is: it reads nothing and grants nothing.
--
--   * `party_links`: one row per request -- the host's workspace, the subject (a teacher, session_practitioners, or a
--     supplier, suppliers; exactly one, by `subject_kind`), the business asked, the state requested -> confirmed |
--     refused, then revoked; when, and who of the host asked or revoked. A new request after a refusal is a new row; at
--     most one live (requested or confirmed) link per subject and business. A link goes with its teacher or supplier
--     (on delete cascade); a row is read only with its own kind's right (party_links_by_kind). The host reads its rows through `party_links_v1(ws, kind)`: whoever manages the teachers
--     (manageServices) or the suppliers (managePurchases), each its own kind, with the business's name once it confirmed.
--   * `party_link_decisions`: who of the business asked decided or revoked -- its own record, read by whoever manages
--     its members; the host's rows carry no member of another business.
--   * the link codes of 1059 are the business's codes for every link asked of it: `billing_party_link_codes` gains
--     `party_link_id`, the link a code opened (one code, one link of either table).
--   * `request_party_link_v1(ws, kind, subject, code, request id)`: the host, by the code only. An unknown, revoked,
--     used or expired code -- or the host's own -- is refused in the words of an unknown business (DKU06). A replay by
--     request id answers the same link; a live link of the subject to that business is the answer and the code stays
--     unused. `decide_party_link_v1(link, accept)`: an admin of the business asked. `revoke_party_link_v1(link)`:
--     either side. `party_links_asked_v1(ws)`: what an admin reads of the links asked of their business -- the asking
--     business's name, the kind, the teacher's or supplier's name, the state and the dates; nothing else of the host.
--     A delegated assistant session asks, decides, revokes and reads none of them (DKN01).
--   * The business asked is told: ONE inbox event `party_link_requested` for those who manage its members, its first
--     active owner the actor and the subject; it carries the link's id only and ends when the link is decided or ended.
--     event_type_view_permissions and event_type_waits_for_decision are restated whole from 1107 with the type.
--   * export: the host's rows and the business asked's decision rows are export tables, each by its own workspace.
--     Erasure: a link goes with its teacher or supplier; the people who asked, decided or revoked are member ids.

-- ── the tables ──────────────────────────────────────────────────────────
create table public.party_links (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  subject_kind text not null check (subject_kind in ('teacher', 'supplier')),
  practitioner_id uuid references public.session_practitioners(id) on delete cascade,
  supplier_id uuid references public.suppliers(id) on delete cascade,
  target_workspace_id uuid not null references public.workspaces(id) on delete cascade,
  state text not null default 'requested' check (state in ('requested', 'confirmed', 'refused', 'revoked')),
  request_id uuid not null,
  requested_by uuid,
  requested_at timestamptz not null default now(),
  decided_at timestamptz,
  -- the host's member who revoked; a revocation by the business asked is recorded in its own table, below
  revoked_by uuid,
  revoked_at timestamptz,
  foreign key (workspace_id, requested_by) references public.members(workspace_id, id) on delete set null (requested_by),
  foreign key (workspace_id, revoked_by) references public.members(workspace_id, id) on delete set null (revoked_by),
  check ((subject_kind = 'teacher') = (practitioner_id is not null and supplier_id is null)),
  check ((subject_kind = 'supplier') = (supplier_id is not null and practitioner_id is null)),
  check (target_workspace_id <> workspace_id),
  check ((state = 'requested') = (decided_at is null and revoked_at is null) or state = 'revoked'),
  unique (workspace_id, request_id)
);
select public.ensure_system_columns('party_links');
select public.ensure_table_guards('public.party_links', array['manageServices', 'managePurchases']);
-- each kind is read by its own right: who manages the teachers reads no supplier's link, and the other way round
create policy party_links_by_kind on public.party_links as restrictive for select to authenticated
  using (case subject_kind
           when 'teacher' then workspace_id in (select public.workspaces_permitting(array['manageServices']))
           else workspace_id in (select public.workspaces_permitting(array['managePurchases']))
         end);
create unique index party_links_one_live on public.party_links
  (coalesce(practitioner_id, supplier_id), target_workspace_id) where state in ('requested', 'confirmed');
create index party_links_target_idx on public.party_links (target_workspace_id);

-- who of the business asked decided or revoked a link: that business's own record, never a row the host reads
create table public.party_link_decisions (
  link_id uuid primary key references public.party_links(id) on delete cascade,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  decided_by uuid,
  revoked_by uuid,
  foreign key (workspace_id, decided_by) references public.members(workspace_id, id) on delete set null (decided_by),
  foreign key (workspace_id, revoked_by) references public.members(workspace_id, id) on delete set null (revoked_by)
);
select public.ensure_system_columns('party_link_decisions');
select public.ensure_table_guards('public.party_link_decisions', array['manageMembers']);

-- a code opens one link, of either table
-- audience: all row readers (whoever manages the business's members reads its codes, and which link each opened)
alter table public.billing_party_link_codes
  add column party_link_id uuid references public.party_links(id) on delete set null,
  add constraint billing_party_link_codes_party_link_used check ((party_link_id is null) or (used_at is not null)),
  add constraint billing_party_link_codes_one_link check (link_id is null or party_link_id is null);

-- ── helpers ─────────────────────────────────────────────────────────────
-- the right that manages a kind of subject on the host's side
create or replace function public.party_link_right(p_kind text)
returns text language sql immutable set search_path = public as $fn$
  select case p_kind when 'teacher' then 'manageServices' when 'supplier' then 'managePurchases' end
$fn$;
revoke execute on function public.party_link_right(text) from public, anon, authenticated;

-- the name of a link's teacher or supplier
create or replace function public.party_link_subject_name(l public.party_links)
returns text language sql stable security definer set search_path = public as $fn$
  select coalesce(
    case l.subject_kind
      when 'teacher' then (select p.display_name from public.session_practitioners p where p.id = l.practitioner_id)
      when 'supplier' then (select s.name from public.suppliers s where s.id = l.supplier_id)
    end, '')
$fn$;
revoke execute on function public.party_link_subject_name(public.party_links) from public, anon, authenticated;

-- the answer every command gives: the link as its own side reads it
create or replace function public.party_link_answer(l public.party_links, p_replayed boolean)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('link_id', l.id, 'subject_kind', l.subject_kind,
                            'subject_id', coalesce(l.practitioner_id, l.supplier_id), 'state', l.state,
                            'target_workspace_id', l.target_workspace_id, 'requested_at', l.requested_at,
                            'decided_at', l.decided_at, 'revoked_at', l.revoked_at, 'replayed', p_replayed)
$fn$;
revoke execute on function public.party_link_answer(public.party_links, boolean) from public, anon, authenticated;

-- ── the host asks, with the code the other business gave it ─────────────
create or replace function public.request_party_link_v1(
  p_workspace_id uuid, p_kind text, p_subject_id uuid, p_code text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.party_links;
  c public.billing_party_link_codes;
  v_me uuid;
  v_hash text := public.billing_party_link_code_hash(p_code);
begin
  if public.party_link_right(p_kind) is null then
    raise exception 'a link names a teacher or a supplier' using errcode = 'DKU07';
  end if;
  v_me := public.command_actor(p_workspace_id, public.party_link_right(p_kind), null,
                               'only someone who manages the teachers or the suppliers asks for their link');
  if p_request_id is null then
    raise exception 'a link request names its request id' using errcode = 'DKU07';
  end if;
  -- a replay: the link this request made, asked with this code
  select * into l from public.party_links where workspace_id = p_workspace_id and request_id = p_request_id;
  if l.id is not null then
    if l.subject_kind <> p_kind or coalesce(l.practitioner_id, l.supplier_id) <> p_subject_id or not exists (
         select 1 from public.billing_party_link_codes k where k.party_link_id = l.id and k.code_hash = v_hash) then
      raise exception 'this request id was used for another link' using errcode = 'DKU07';
    end if;
    return public.party_link_answer(l, true);
  end if;
  if (p_kind = 'teacher' and not exists (select 1 from public.session_practitioners p
                                          where p.id = p_subject_id and p.workspace_id = p_workspace_id))
     or (p_kind = 'supplier' and not exists (select 1 from public.suppliers s
                                              where s.id = p_subject_id and s.workspace_id = p_workspace_id)) then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  select * into c from public.billing_party_link_codes where code_hash = v_hash for update;
  if c.id is null or c.revoked_at is not null or c.used_at is not null or c.expires_at <= now()
     or c.workspace_id = p_workspace_id then
    raise exception 'a teacher or supplier is linked to another business that exists' using errcode = 'DKU06';
  end if;
  -- a live link of this subject to this business is the answer: asked twice, it is asked once
  select * into l from public.party_links
   where coalesce(practitioner_id, supplier_id) = p_subject_id and target_workspace_id = c.workspace_id
     and state in ('requested', 'confirmed');
  if l.id is not null then
    return public.party_link_answer(l, true);
  end if;
  insert into public.party_links (workspace_id, subject_kind, practitioner_id, supplier_id, target_workspace_id,
                                  request_id, requested_by)
  values (p_workspace_id, p_kind, case when p_kind = 'teacher' then p_subject_id end,
          case when p_kind = 'supplier' then p_subject_id end, c.workspace_id, p_request_id, v_me)
  returning * into l;
  update public.billing_party_link_codes set used_at = now(), party_link_id = l.id where id = c.id;
  return public.party_link_answer(l, false);
end;
$fn$;
revoke execute on function public.request_party_link_v1(uuid, text, uuid, text, uuid) from public, anon;
grant execute on function public.request_party_link_v1(uuid, text, uuid, text, uuid) to authenticated;

-- ── an admin of the business asked confirms or refuses ──────────────────
create or replace function public.decide_party_link_v1(p_link_id uuid, p_accept boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.party_links;
  v_me uuid;
begin
  if public.mcp_is_delegated() then
    raise exception 'only an admin of the business asked decides a link' using errcode = 'DKN01';
  end if;
  select * into l from public.party_links where id = p_link_id for update;
  -- a link the caller may not decide is unknown to it: its existence is not told
  if l.id is null or not public.is_admin_of(l.target_workspace_id) then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  if p_accept is null then
    raise exception 'a decision confirms or refuses' using errcode = 'DKU07';
  end if;
  if l.state <> 'requested' then
    if (l.state = 'confirmed' and p_accept) or (l.state = 'refused' and not p_accept) then
      return public.party_link_answer(l, true);
    end if;
    raise exception 'already decided' using errcode = 'DKD01';
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = l.target_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  update public.party_links
     set state = case when p_accept then 'confirmed' else 'refused' end, decided_at = now()
   where id = l.id
  returning * into l;
  insert into public.party_link_decisions (link_id, workspace_id, decided_by)
  values (l.id, l.target_workspace_id, v_me)
  on conflict (link_id) do update set decided_by = excluded.decided_by;
  return public.party_link_answer(l, false);
end;
$fn$;
revoke execute on function public.decide_party_link_v1(uuid, boolean) from public, anon;
grant execute on function public.decide_party_link_v1(uuid, boolean) to authenticated;

-- ── either side ends a link ─────────────────────────────────────────────
create or replace function public.revoke_party_link_v1(p_link_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  l public.party_links;
  v_me uuid;
  v_host boolean;
begin
  if public.mcp_is_delegated() then
    raise exception 'only either side of a link ends it' using errcode = 'DKN01';
  end if;
  select * into l from public.party_links where id = p_link_id for update;
  v_host := l.id is not null and public.has_permission(l.workspace_id, public.party_link_right(l.subject_kind));
  if l.id is null or not (v_host or public.is_admin_of(l.target_workspace_id)) then
    raise exception 'unknown link subject' using errcode = 'DKU04';
  end if;
  if l.state = 'revoked' then
    return public.party_link_answer(l, true);
  end if;
  if l.state = 'refused' then
    raise exception 'already decided' using errcode = 'DKD01';
  end if;
  if v_host then
    -- the host revokes: its own member is recorded on the link
    select m.id into v_me from public.members m
     where m.workspace_id = l.workspace_id and m.user_id = auth.uid() and m.status = 'active';
    update public.party_links set state = 'revoked', revoked_by = v_me, revoked_at = now()
     where id = l.id
    returning * into l;
  else
    -- the business asked revokes: its member is recorded in its own table, never on the host's row
    select m.id into v_me from public.members m
     where m.workspace_id = l.target_workspace_id and m.user_id = auth.uid() and m.status = 'active';
    update public.party_links set state = 'revoked', revoked_at = now()
     where id = l.id
    returning * into l;
    insert into public.party_link_decisions (link_id, workspace_id, revoked_by)
    values (l.id, l.target_workspace_id, v_me)
    on conflict (link_id) do update set revoked_by = excluded.revoked_by;
  end if;
  return public.party_link_answer(l, false);
end;
$fn$;
revoke execute on function public.revoke_party_link_v1(uuid) from public, anon;
grant execute on function public.revoke_party_link_v1(uuid) to authenticated;

-- ── the readers ─────────────────────────────────────────────────────────
-- the host's links of one kind, each with the name of the business once it confirmed
create or replace function public.party_links_v1(p_workspace_id uuid, p_kind text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or public.party_link_right(p_kind) is null
     or not public.has_permission(p_workspace_id, public.party_link_right(p_kind)) then
    raise exception 'only whoever manages the teachers or the suppliers reads their links' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(public.party_link_answer(l, false) - 'replayed'
                     || jsonb_build_object('business', case when l.state = 'confirmed' then w.name end)
                     order by l.requested_at desc, l.id)
      from public.party_links l join public.workspaces w on w.id = l.target_workspace_id
     where l.workspace_id = p_workspace_id and l.subject_kind = p_kind), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.party_links_v1(uuid, text) from public, anon;
grant execute on function public.party_links_v1(uuid, text) to authenticated;

-- what an admin of a business reads of the links other businesses asked of it: the asking business's name, the kind
-- and the teacher's or supplier's name, the state and the dates; nothing else of the host
create or replace function public.party_links_asked_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or not public.is_admin_of(p_workspace_id) then
    raise exception 'only an admin of this business reads the links asked of it' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('link_id', l.id, 'host', w.name, 'subject_kind', l.subject_kind,
                                        'subject', public.party_link_subject_name(l), 'state', l.state,
                                        'requested_at', l.requested_at, 'decided_at', l.decided_at, 'revoked_at', l.revoked_at)
                     order by l.requested_at desc, l.id)
      from public.party_links l join public.workspaces w on w.id = l.workspace_id
     where l.target_workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.party_links_asked_v1(uuid) from public, anon;
grant execute on function public.party_links_asked_v1(uuid) to authenticated;

-- ── the event type ──────────────────────────────────────────────────────
do $constraints$
declare r record; v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception '1109: the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    -- quoted: billing_party_link_requested holds the name without its quote
    if position('''party_link_requested''' in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'party_link_requested'));
    end if;
  end loop;
end;
$constraints$;

-- restates 1107
create or replace function public.event_type_view_permissions(p_type text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_type in ('payment', 'adjustment', 'service_charge', 'invoice_payment',
                    'invoice_payment_reversed',
                    'invoice_writeoff', 'invoice_reminder', 'invoice_issue',
                    'invoice_void', 'refund', 'usage_correction', 'usage_record_delete')
      then array['viewFinances', 'issueInvoices']
    when p_type in ('expense', 'expense_schedule', 'expense_repartition')
      then array['approveExpenses', 'viewFinances']
    when p_type in ('reservation', 'space_reservation', 'reservation_delete')
      then array['manageReservations']
    when p_type = 'quota'
      then array['manageReservations', 'viewFinances', 'issueInvoices']
    when p_type in ('member_join', 'member_status_change', 'subscription_change', 'role_change')
      then array['manageMembers']
    when p_type = 'matrix_change'
      then array['manageRoles', 'manageMembers']
    when p_type = 'price_negotiation'
      then array['viewNegotiations']
    when p_type = 'payment_terms_change'
      then array['paymentTermsEdit', 'viewNegotiations']
    when p_type = 'lease_change'
      then array['manageLease', 'viewFinances']
    when p_type = 'commitment_variance'
      then array['managePurchases', 'viewFinances']
    when p_type = 'badge_security_alert'
      then array['workspaceSettings']
    when p_type in ('payment_instructions_change', 'credential_change')
      then array['manageIntegrations']
    when p_type = 'privacy_incident'
      then array['managePrivacy']
    when p_type = 'invoice_issued'
      then array['viewFinances', 'issueInvoices']
    when p_type in ('settlement_review', 'payment_attempt_unreadable')
      then array['viewFinances']
    when p_type = 'kiosk_device'
      then array['workspaceSettings']
    when p_type = 'stock_low' then array['manageStock', 'managePurchases'] when p_type = 'einvoice_outcome_unknown' then array['issueInvoices'] when p_type = 'stock_count_overdue' then array['manageStock'] when p_type = 'billing_party_link_requested' then array['manageMembers'] when p_type = 'supplier_party_link' then array['managePurchases'] when p_type = 'member_roles_left' then array['manageMembers'] when p_type = 'party_link_requested' then array['manageMembers'] else array['manageConfiguration']
  end;
$function$;
revoke execute on function public.event_type_view_permissions(text) from public, anon;
grant execute on function public.event_type_view_permissions(text) to authenticated;

-- restates 1107
create or replace function public.event_type_waits_for_decision(p_type text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case
    when p_type in ('payment', 'expense', 'service_charge', 'quota', 'reservation_delete', 'invoice_writeoff', 'role_change', 'member_join', 'reservation', 'space_reservation', 'invoice_payment', 'price_negotiation', 'expense_schedule', 'expense_repartition', 'usage_correction', 'usage_record_delete', 'payment_terms_change', 'invoice_issue', 'invoice_void', 'refund', 'member_status_change', 'subscription_change', 'matrix_change', 'lease_change', 'commitment_variance') then true
    when p_type in ('adjustment', 'badge_security_alert', 'credential_change', 'invoice_issued', 'invoice_payment_reversed', 'invoice_reminder', 'kiosk_device', 'payment_attempt_unreadable', 'payment_instructions_change', 'privacy_incident', 'settlement_review', 'stock_low', 'stock_count_overdue', 'einvoice_outcome_unknown', 'billing_party_link_requested', 'supplier_party_link', 'member_roles_left', 'party_link_requested') then false
  end;
$function$;
revoke execute on function public.event_type_waits_for_decision(text) from public, anon;
grant execute on function public.event_type_waits_for_decision(text) to authenticated;

create unique index events_party_link_requested_open_once on public.events ((payload ->> 'link'))
  where type = 'party_link_requested' and not (payload ? 'ended');

-- ── the notice ──────────────────────────────────────────────────────────
-- A new link request tells the business asked. Its first active owner is the actor and the subject.
create or replace function public.party_link_tells_target()
returns trigger language plpgsql security definer set search_path = '' as $fn$
declare
  v_owner uuid;
begin
  select m.id into v_owner from public.members m
   where m.workspace_id = new.target_workspace_id and m.is_owner and m.status = 'active'
   order by m.joined_at, m.id limit 1;
  if v_owner is null then
    return new;
  end if;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (new.target_workspace_id, 'party_link_requested', 'created', v_owner, v_owner,
          jsonb_build_object('link', new.id), 'applied')
  on conflict ((payload ->> 'link')) where type = 'party_link_requested' and not (payload ? 'ended') do nothing;
  return new;
end;
$fn$;
revoke execute on function public.party_link_tells_target() from public, anon, authenticated;
create trigger party_links_tell_target after insert on public.party_links
  for each row when (new.state = 'requested')
  execute function public.party_link_tells_target();

-- a link that is decided or ended ends its notice
create or replace function public.party_link_ends_notice()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  update public.events e
     set payload = e.payload || jsonb_build_object('ended', new.state, 'ended_at', now())
   where e.workspace_id = new.target_workspace_id and e.type = 'party_link_requested'
     and e.payload ->> 'link' = new.id::text and not (e.payload ? 'ended');
  return new;
end;
$fn$;
revoke execute on function public.party_link_ends_notice() from public, anon, authenticated;
create trigger party_links_end_notice after update of state on public.party_links
  for each row when (old.state = 'requested' and new.state <> 'requested')
  execute function public.party_link_ends_notice();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('party_links', null),
('party_link_decisions', null);
-- END EXPORT TABLE ROWS

select public.set_deskilo_schema_version(1109);
