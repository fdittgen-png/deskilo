-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new event type, two triggers on billing_party_links and three anchored patches; no stored value moves)
--
-- #4168 leaf 2 -- the business asked is told that another business asks to link one of its billing customers to it.
--
--   * A link request raises ONE inbox event `billing_party_link_requested` in the business asked, for those who
--     manage its members. Its owner is the actor and the subject (the asking business has no member there); without
--     an active owner nobody is told. It names the asking business and the customer's display name, as
--     billing_party_links_asked_v1 does, and nothing else of the seller.
--   * The notice ends when the link is decided or ended (confirmed, refused, revoked). Nobody decides the event
--     itself: the decision is decide_billing_party_link_v1 (1048).
--   * It is a notice about the business, not a member's data: export_my_data leaves it out, as the other notices.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) > 0 then
    return replace(p_def, p_old, p_new);
  end if;
  return null;
end
$f$;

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
      raise exception '1049: the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position('billing_party_link_requested' in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'billing_party_link_requested'));
    end if;
  end loop;
end;
$constraints$;

do $patch$
declare
  v_def text;
  v_next text;
begin
  v_def := pg_get_functiondef('public.event_type_view_permissions(text)'::regprocedure);
  v_next := pg_temp.anchor_replace(v_def,
    $o$ else array['manageConfiguration']$o$,
    $n$ when p_type = 'billing_party_link_requested' then array['manageMembers'] else array['manageConfiguration']$n$);
  if v_next is null then raise exception '1049: the anchor of event_type_view_permissions is not found' using errcode = 'P0001'; end if;
  execute v_next;

  v_def := pg_get_functiondef('public.event_type_waits_for_decision(text)'::regprocedure);
  v_next := pg_temp.anchor_replace(v_def,
    $o$'einvoice_outcome_unknown') then false$o$,
    $n$'einvoice_outcome_unknown', 'billing_party_link_requested') then false$n$);
  if v_next is null then raise exception '1049: the anchor of event_type_waits_for_decision is not found' using errcode = 'P0001'; end if;
  execute v_next;

  v_def := pg_get_functiondef('public.export_my_data(uuid)'::regprocedure);
  v_next := pg_temp.anchor_replace(v_def,
    $o$'stock_count_overdue', 'einvoice_outcome_unknown')$o$,
    $n$'stock_count_overdue', 'einvoice_outcome_unknown', 'billing_party_link_requested')$n$);
  if v_next is null then raise exception '1049: the anchor of export_my_data is not found' using errcode = 'P0001'; end if;
  execute v_next;
end
$patch$;

create unique index events_billing_party_link_requested_open_once on public.events ((payload ->> 'link'))
  where type = 'billing_party_link_requested' and not (payload ? 'ended');

-- ── the notice ──────────────────────────────────────────────────────────
-- A new link request tells the business asked. Its first active owner is the actor and the subject.
create or replace function public.billing_party_link_tells_target()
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
  values (new.target_workspace_id, 'billing_party_link_requested', 'created', v_owner, v_owner,
          jsonb_build_object('link', new.id,
                             'seller', (select w.name from public.workspaces w where w.id = new.workspace_id),
                             'customer', public.billing_party_display_name(new.member_id)),
          'applied')
  on conflict ((payload ->> 'link')) where type = 'billing_party_link_requested' and not (payload ? 'ended') do nothing;
  return new;
end;
$fn$;
revoke execute on function public.billing_party_link_tells_target() from public, anon, authenticated;
create trigger billing_party_links_tell_target after insert on public.billing_party_links
  for each row when (new.state = 'requested')
  execute function public.billing_party_link_tells_target();

-- a link that is decided or ended ends its notice
create or replace function public.billing_party_link_ends_notice()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  update public.events e
     set payload = e.payload || jsonb_build_object('ended', new.state, 'ended_at', now())
   where e.workspace_id = new.target_workspace_id and e.type = 'billing_party_link_requested'
     and e.payload ->> 'link' = new.id::text and not (e.payload ? 'ended');
  return new;
end;
$fn$;
revoke execute on function public.billing_party_link_ends_notice() from public, anon, authenticated;
create trigger billing_party_links_end_notice after update of state on public.billing_party_links
  for each row when (old.state = 'requested' and new.state <> 'requested')
  execute function public.billing_party_link_ends_notice();

select public.set_deskilo_schema_version(1049);
