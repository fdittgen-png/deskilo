-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (new functions; an app of the last release never asks for them. The keys of shared orders to a business are replaced by a trigger.)
--
-- The old records of a business that moved. After the days of the setting the server asks the owner; only a yes with the second factor
-- and the typed name deletes them, seven days later, and it can be taken back until then. No answer: the records stay.
--
-- How they go. pg_cron calls business_old_records_go() every minute of three hours a night. Each call is one short transaction: it takes
-- some thousand rows, children before parents, and stops after a few seconds. What it needs to know it reads from the rows that are still
-- there, so a call after a break goes on where the last one ended. The triggers of a table are off for the statement, because posted
-- records refuse a delete and nothing of them counts here any more; the keys between the tables stay on, so no row can name one that is
-- gone. Switching triggers off keeps other writers of that table waiting until the call ends, never a reader.
--
-- What stands between two businesses of this server stays with the one that stays: a shared order with its changes and deliveries, and the
-- link the other one made. The number of the business that left stays in them, and business_names_kept holds its name as text.

-- ── settings ─────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('instance.old_records_days', 'int', '30'::jsonb, 0, 90, 'days', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'decided 29 Dec 2026: the closed records go after 30 days, and never without asking', 'After how many days the server asks the owner whether the old records of a business that moved may be deleted.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 1. what is kept ─────────────────────────────────────────────────────────────────────────────────────────────────
create table public.business_old_records (
  departure_id uuid primary key references public.business_departures(id) on delete cascade,
  asks_at timestamptz not null,
  told_at timestamptz,
  file_lines bigint,
  file_at timestamptz,
  file_waived_at timestamptz,
  agreed_at timestamptz,
  goes_at timestamptz,
  told_goes_at timestamptz,
  rooms uuid[],
  people uuid[],
  began_at timestamptz,
  rows_gone bigint not null default 0,
  rows_gone_at timestamptz,
  trouble text,
  done_at timestamptz,
  back_at timestamptz,
  constraint business_old_records_yes check ((agreed_at is null) = (goes_at is null)),
  constraint business_old_records_began check (began_at is null or (agreed_at is not null and rooms is not null)),
  constraint business_old_records_order check (rows_gone_at is null or began_at is not null),
  constraint business_old_records_done check (done_at is null or (rows_gone_at is not null and people is null))
);
comment on table public.business_old_records is
  'Old server: when the owner is asked about the old records of a business that moved, the answer, and how far the deletion is. It names no person once it is done.';
comment on column public.business_old_records.file_lines is 'How many lines the file had that the owner saved: when more came since, it is saved again.';
comment on column public.business_old_records.people is 'The people of the directory who may go with the business, only while it is being deleted.';
comment on column public.business_old_records.trouble is 'What stands in the way, for the operator: tables, secrets, buckets or keys nobody judged, file (saved again first), busy, wait (a table), back (it is here again, its files stay) or error (a table and its code). Never a word of a record.';
comment on column public.business_old_records.back_at is 'When the server found the business here again, with a restored backup, and put it to rest once more.';
select public.ensure_system_columns('business_old_records');
-- audience: no signed-in person
select public.ensure_table_guards('public.business_old_records', array['workspaceSettings']);
revoke all on public.business_old_records from public, anon, authenticated, service_role;

create table public.business_names_kept (
  business_id uuid primary key,
  name text not null
);
comment on table public.business_names_kept is
  'The name of a business that was deleted here after it moved, for the orders its partners on this server keep.';
select public.ensure_system_columns('business_names_kept');
-- audience: no signed-in person
select public.ensure_table_guards('public.business_names_kept', array['workspaceSettings']);
revoke all on public.business_names_kept from public, anon, authenticated, service_role;

-- The name of a business that is not here any more; null for a number nobody had.
create function public.business_name_kept(p_business uuid)
returns text language sql stable security definer set search_path = '' as $fn$
  select k.name from public.business_names_kept k where k.business_id = p_business
$fn$;

-- ── 2. what stands between two businesses ───────────────────────────────────────────────────────────────────────────
alter table public.interworkspace_orders drop constraint interworkspace_orders_workspace_id_fkey, drop constraint interworkspace_orders_buyer_workspace_id_fkey;
alter table public.interworkspace_changes drop constraint interworkspace_changes_workspace_id_fkey;
alter table public.interworkspace_deliveries drop constraint interworkspace_deliveries_workspace_id_fkey;
alter table public.party_links drop constraint party_links_target_workspace_id_fkey;
alter table public.party_link_decisions drop constraint party_link_decisions_workspace_id_fkey;
alter table public.billing_party_links drop constraint billing_party_links_target_workspace_id_fkey;
alter table public.billing_party_link_decisions drop constraint billing_party_link_decisions_workspace_id_fkey;

-- A business deleted in any other way takes the shared records with it, as the keys did. The deletion after a move switches this off.
create function public.business_shared_records_go()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  delete from public.interworkspace_orders where workspace_id = old.id or buyer_workspace_id = old.id;
  delete from public.party_links where target_workspace_id = old.id;
  delete from public.billing_party_links where target_workspace_id = old.id;
  return null;
end
$fn$;
create trigger business_shared_records_go after delete on public.workspaces for each row execute function public.business_shared_records_go();

create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;
select pg_temp.patch('public.counterparts_v1(uuid)', array[
  [$a$'partner_name', w.name,$a$, $a$'partner_name', coalesce(w.name, public.business_name_kept(x.partner)),$a$],
  [$a$      join public.workspaces w on w.id = x.partner$a$, $a$      left join public.workspaces w on w.id = x.partner$a$]]);
select pg_temp.patch('public.party_links_v1(uuid, text)', array[
  [$a$from public.party_links l join public.workspaces w$a$, $a$from public.party_links l left join public.workspaces w$a$]]);
select pg_temp.patch('public.billing_party_links_v1(uuid)', array[
  [$a$from public.billing_party_links l join public.workspaces w$a$, $a$from public.billing_party_links l left join public.workspaces w$a$]]);

-- ── 3. which records go ─────────────────────────────────────────────────────────────────────────────────────────────
-- The tables that are more than rows with the business in workspace_id, each judged. $1 are the rooms that go; the order between two
-- businesses goes with the last of the two.
create function public.business_records_judged()
returns table (table_name text, condition text, reason text) language sql immutable set search_path = '' as $fn$
  values ('workspaces', 'id = any ($1)', 'the business itself'),
    ('deployments', 'workspace_id = any ($1) or from_workspace_id = any ($1) or to_workspace_id = any ($1)', 'between its own two rooms'),
    ('organisations', 'head_workspace_id = any ($1)', 'a business in an organisation does not move'),
    ('organisation_houses', 'head_workspace_id = any ($1) or workspace_id = any ($1)', 'a business in an organisation does not move'),
    ('privacy_notices', 'space_id = any ($1)', 'names the business in another column'),
    ('trace_timings', 'space_id = any ($1)', 'names the business in another column'),
    ('workspace_templates', 'owner_workspace_id = any ($1)', 'names the business in another column'),
    ('workspace_template_audiences', 'target_workspace_id = any ($1) or template_id in (select id from public.workspace_templates where owner_workspace_id = any ($1))', 'whom a template is offered to: the offer goes with the template'),
    ('workspace_template_grants', 'template_id in (select id from public.workspace_templates where owner_workspace_id = any ($1))', 'an offer to a person: it goes with the template'),
    ('privacy_notice_acknowledgments', 'notice_id in (select id from public.privacy_notices where space_id = any ($1))', 'a person read a notice of this business: it goes with the notice, the new server has its own'),
    ('push_endpoints', 'member_id in (select id from public.members where workspace_id = any ($1))', 'where a device is told about this business; the same device keeps its other rows'),
    ('badge_auth_attempts', 'workspace_id = any ($1) or kiosk_workspace_id = any ($1)', 'names the business in two columns'),
    ('conversation_participants', 'conversation_id in (select id from public.conversations where workspace_id = any ($1))', 'behind its parent'),
    ('member_employment', 'member_id in (select id from public.members where workspace_id = any ($1))', 'behind its parent'),
    ('member_public_contact', 'member_id in (select id from public.members where workspace_id = any ($1))', 'behind its parent'),
    ('member_preference_overrides', 'member_id in (select id from public.members where workspace_id = any ($1))', 'behind its parent'),
    ('space_inquiry_messages', 'inquiry_id in (select id from public.space_inquiries where workspace_id = any ($1))', 'behind its parent'),
    ('guest_participation_audit', 'participation_id in (select id from public.guest_participations where workspace_id = any ($1))', 'behind its parent'),
    ('message_events', '(message_kind, message_id) in (select * from public.business_messages_of($1))', 'behind its parent'),
    ('message_reactions', '(message_kind, message_id) in (select * from public.business_messages_of($1))', 'behind its parent'),
    ('message_stars', '(message_kind, message_id) in (select * from public.business_messages_of($1))', 'behind its parent'),
    ('interworkspace_orders', 'public.business_shared_left(workspace_id, buyer_workspace_id, $1)', 'the business that stays keeps it, with the name of the other as text'),
    ('interworkspace_changes', 'order_id in (select id from public.interworkspace_orders where public.business_shared_left(workspace_id, buyer_workspace_id, $1))', 'stays with its order'),
    ('interworkspace_deliveries', 'order_id in (select id from public.interworkspace_orders where public.business_shared_left(workspace_id, buyer_workspace_id, $1))', 'stays with its order'),
    ('party_links', 'workspace_id = any ($1)', 'the business whose supplier it names keeps it'),
    ('party_link_decisions', 'link_id in (select id from public.party_links where workspace_id = any ($1))', 'stays with its link'),
    ('billing_party_links', 'workspace_id = any ($1)', 'the business whose customer it names keeps it'),
    ('billing_party_link_decisions', 'link_id in (select id from public.billing_party_links where workspace_id = any ($1))', 'stays with its link'),
    ('invoice_link_deliveries', 'workspace_id = any ($1)', 'goes with its invoice; the business that wrote the invoice keeps it'),
    ('business_old_records', null, 'how far the deletion is'),
    ('business_names_kept', null, 'the name partners read')
  union all
  select t, null, 'belongs to a person, an operator or the server' from unnest(array[
    'account_about', 'account_badge_pins', 'account_blocks', 'account_contact_settings', 'account_conversations',
    'account_field_audience', 'account_group_members', 'account_group_messages', 'account_groups', 'account_messages',
    'account_public_profiles', 'account_whatsapp_shares', 'app_availability_receipts', 'business_departures', 'business_kinds',
    'business_move_codes', 'business_move_passes', 'business_move_tries', 'business_places', 'cash_denominations',
    'counter_country_operations', 'counter_evidence_kinds', 'counter_mandatory_operations', 'currency_reference',
    'database_administrators', 'database_authority_audit', 'deskilo_schema_version', 'directory_people', 'enrolled_installations',
    'event_type_entries', 'exchange_rate_sources', 'export_tables', 'feature_registry_entries', 'federation_inbox_receipts',
    'federation_keys', 'identity_authority', 'identity_bindings', 'identity_federation_clients', 'identity_status_assertions',
    'identity_status_outbox', 'installation_features', 'installation_identity', 'instance_delegates', 'instance_notices',
    'instance_owner_claims', 'label_formats', 'licence_plans', 'maintenance_runs', 'maintenance_state', 'mcp_clients',
    'mcp_connection_preparations', 'mcp_connections', 'mcp_disclosure_maximum', 'mcp_eligibility_grants',
    'mcp_eligibility_requests', 'mcp_endpoint_probes', 'mcp_installation_settings', 'mcp_limits', 'mcp_runtime',
    'me_calendar_feeds', 'me_function_preferences', 'me_meeting_guests', 'me_meetings', 'member_column_decisions',
    'membership_fact_outbox', 'membership_fact_state', 'membership_facts', 'membership_snapshot_outbox',
    'membership_snapshot_pages', 'membership_snapshot_watermarks', 'payment_reconciliation_schedule', 'personal_export_tables',
    'personal_invoice_group_items', 'personal_invoice_groups', 'platform_admins', 'presence',
    'profile_birthdays', 'profiles', 'public_directory_sources', 'public_person_cards', 'push_config',
    'session_variants', 'setting_definitions', 'stock_location_kinds', 'stock_reasons', 'stock_units', 'tax_reference',
    'template_field_entries', 'trace_reports', 'workspace_creation_requests']) t
$fn$;
-- The messages of the rooms [p_rooms], by kind and number.
create function public.business_messages_of(p_rooms uuid[])
returns table (message_kind text, message_id uuid) language sql stable security definer set search_path = '' as $fn$
  select 'member_note', n.id from public.member_notes n where n.workspace_id = any (p_rooms)
  union all
  select 'inquiry_message', m.id from public.space_inquiry_messages m join public.space_inquiries i on i.id = m.inquiry_id where i.workspace_id = any (p_rooms)
$fn$;
-- Whether an order between the businesses [p_one] and [p_other] goes with the rooms [p_rooms]: the other one is not here any more either.
create function public.business_shared_left(p_one uuid, p_other uuid, p_rooms uuid[])
returns boolean language sql stable security definer set search_path = '' as $fn$
  select (p_one = any (p_rooms) or p_other = any (p_rooms))
     and not exists (select 1 from public.workspaces w where w.id in (p_one, p_other) and w.id <> all (p_rooms))
$fn$;
-- The tables nobody judged: without a workspace_id, or with a second column or a key that names a business. While one is here, nothing goes.
create function public.business_records_unjudged()
returns text[] language sql stable security definer set search_path = '' as $fn$
  select coalesce(array_agg(t.relname::text order by t.relname), '{}') from pg_catalog.pg_class t
   where t.relnamespace = 'public'::regnamespace and t.relkind in ('r', 'p') and not t.relispartition
     and t.relname not in (select j.table_name from public.business_records_judged() j)
     and (not exists (select 1 from pg_catalog.pg_attribute a where a.attrelid = t.oid and a.attname = 'workspace_id' and not a.attisdropped)
          or exists (select 1 from pg_catalog.pg_attribute a where a.attrelid = t.oid and a.attname like '%\_workspace\_id' and not a.attisdropped)
          or exists (select 1 from pg_catalog.pg_constraint c join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
                      where c.contype = 'f' and c.conrelid = t.oid and c.confrelid = 'public.workspaces'::regclass and a.attname <> 'workspace_id'))
$fn$;
-- The keys through which a row that stays changes when a row of the leaving business goes, each with the reason why that may be. Every other
-- key that empties or deletes stays within one business, and business_keys_reached looks at the rows themselves.
create function public.business_keys_judged()
returns table (table_name text, column_name text, reason text) language sql immutable set search_path = '' as $fn$
  values ('interworkspace_orders', 'proposed_by', 'the partner keeps the order; the person of the business that left goes with it'),
    ('interworkspace_orders', 'answered_by', 'the partner keeps the order; the person of the business that left goes with it'),
    ('interworkspace_orders', 'quote_id', 'the partner reads the lines in the order itself, not in the quote of the other'),
    ('interworkspace_orders', 'sales_order_id', 'the partner keeps its own purchase order'),
    ('interworkspace_orders', 'purchase_order_id', 'the partner keeps its own sales order'),
    ('interworkspace_changes', 'made_by', 'the partner keeps the change; the person of the business that left goes with it'),
    ('interworkspace_changes', 'answered_by', 'the partner keeps the change; the person of the business that left goes with it'),
    ('interworkspace_changes', 'agreed_by', 'the partner keeps the change; the person of the business that left goes with it'),
    ('billing_party_links', 'requested_by', 'the partner keeps its link; the person of the business that left goes with it'),
    ('billing_party_links', 'revoked_by', 'the partner keeps its link; the person of the business that left goes with it'),
    ('billing_party_links', 'auto_accept_by', 'the partner keeps its link; the person of the business that left goes with it'),
    ('party_links', 'auto_accept_by', 'the partner keeps its link; the person of the business that left goes with it'),
    ('billing_party_link_codes', 'link_id', 'a used code of the partner; the link it opened belonged to the business that left'),
    ('billing_party_link_codes', 'party_link_id', 'a used code of the partner; the link it opened belonged to the business that left'),
    ('workspace_template_applications', 'template_id', 'the business that used the template keeps its name and version as text'),
    ('profiles', 'default_workspace_id', 'the app of the person opens another business of theirs'),
    ('workspace_creation_requests', 'created_workspace_id', 'the request stays as it was decided, without the business')
$fn$;
-- The keys nobody judged by which a table that stays, or an order of two businesses, would lose something. While one is here, nothing goes.
create function public.business_keys_unjudged()
returns text[] language sql stable security definer set search_path = '' as $fn$
  with judged as materialized (select * from public.business_records_judged())
  select coalesce(array_agg(distinct a.relname || '.' || c.attname order by a.relname || '.' || c.attname), '{}')
    from pg_catalog.pg_constraint k join pg_catalog.pg_class a on a.oid = k.conrelid join pg_catalog.pg_class b on b.oid = k.confrelid
    join pg_catalog.pg_attribute c on c.attrelid = k.conrelid and c.attnum = any (coalesce(k.confdelsetcols, k.conkey))
    join judged j on j.table_name = a.relname
    left join judged p on p.table_name = b.relname
   where k.contype = 'f' and k.confdeltype in ('c', 'n', 'd') and a.relnamespace = 'public'::regnamespace and b.relnamespace = 'public'::regnamespace
     and (j.condition is null or j.condition like 'public.business_shared_left(%') and (p.table_name is null or p.condition is not null)
     and not exists (select 1 from public.business_keys_judged() x where x.table_name = a.relname and x.column_name = c.attname)
$fn$;
-- The keys nobody judged by which a row that does not go with the rooms would be changed or deleted, found in the rows as they are.
create function public.business_keys_reached(p_rooms uuid[])
returns text[] language plpgsql stable security definer set search_path = '' as $fn$
declare
  k record;
  v_has boolean;
  v text[] := '{}';
begin
  for k in
    with goes as materialized (select * from public.business_records_order())
    select a.relname as child, b.relname as parent, g.condition as child_goes, p.condition as parent_goes, n.cols, n.refs, n.said
      from pg_catalog.pg_constraint c join pg_catalog.pg_class a on a.oid = c.conrelid join pg_catalog.pg_class b on b.oid = c.confrelid
      join goes g on g.table_name = a.relname join goes p on p.table_name = b.relname
      cross join lateral (select string_agg(quote_ident(x.attname), ', ' order by u.n) as cols, string_agg(quote_ident(y.attname), ', ' order by u.n) as refs,
                                 string_agg(x.attname, '+' order by u.n) as said, array_agg(x.attname::text) as names
                            from unnest(c.conkey, c.confkey) with ordinality u(k, r, n) join pg_catalog.pg_attribute x on x.attrelid = c.conrelid and x.attnum = u.k
                            join pg_catalog.pg_attribute y on y.attrelid = c.confrelid and y.attnum = u.r) n
     where c.contype = 'f' and c.confdeltype in ('c', 'n', 'd') and a.relnamespace = 'public'::regnamespace and b.relnamespace = 'public'::regnamespace
       and not ('workspace_id' = any (n.names))
       and not exists (select 1 from public.business_keys_judged() x where x.table_name = a.relname and x.column_name = any (n.names))
     order by a.relname, n.said
  loop
    execute format('select exists (select 1 from public.%I where (%s) in (select %s from public.%I where %s) and (%s) is not true)',
                   k.child, k.cols, k.refs, k.parent, k.parent_goes, k.child_goes) into v_has using p_rooms;
    if v_has then v := v || (k.child || '.' || k.said); end if;
  end loop;
  return v;
end
$fn$;
-- The people of the directory whom a row of the rooms names, by any key.
create function public.business_people_of(p_rooms uuid[])
returns uuid[] language plpgsql stable security definer set search_path = '' as $fn$
declare
  k record;
  v_some uuid[];
  v uuid[] := '{}';
begin
  for k in select o.table_name, o.condition, a.attname from public.business_records_order() o
             join pg_catalog.pg_constraint c on c.conrelid = format('public.%I', o.table_name)::regclass and c.contype = 'f' and c.confrelid = 'public.directory_people'::regclass
             join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1] loop
    execute format('select array_agg(distinct %1$I) from public.%2$I where %1$I is not null and (%3$s)', k.attname, k.table_name, k.condition) into v_some using p_rooms;
    v := v || coalesce(v_some, '{}');
  end loop;
  return array(select distinct p from unnest(v) p order by p);
end
$fn$;
-- Whether a row of any table still names this person of the directory: deleting them would empty or delete that row.
create function public.business_person_named(p_person uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $fn$
declare
  k record;
  v boolean;
begin
  for k in select c.conrelid::regclass as holder, a.attname from pg_catalog.pg_constraint c
             join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
            where c.contype = 'f' and c.confrelid = 'public.directory_people'::regclass loop
    execute format('select exists (select 1 from %s where %I = $1)', k.holder, k.attname) into v using p_person;
    if v then return true; end if;
  end loop;
  return false;
end
$fn$;
-- The tables whose rows go, children before parents. Where keys run in a circle, the one with the fewest children left comes first.
create function public.business_records_order()
returns table (place integer, table_name text, condition text) language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_left text[] := array(select t.relname::text from pg_catalog.pg_class t left join public.business_records_judged() j on j.table_name = t.relname
                          where t.relnamespace = 'public'::regnamespace and t.relkind in ('r', 'p') and not t.relispartition
                            and (j.table_name is null or j.condition is not null) order by 1);
  v_child text[];
  v_parent text[];
  v_next text[];
begin
  place := 0;
  select array_agg(k.c), array_agg(k.p) into v_child, v_parent
    from (select distinct a.relname::text as c, b.relname::text as p from pg_catalog.pg_constraint x
            join pg_catalog.pg_class a on a.oid = x.conrelid join pg_catalog.pg_class b on b.oid = x.confrelid
           where x.contype = 'f' and a.relnamespace = 'public'::regnamespace and b.relnamespace = 'public'::regnamespace and a.oid <> b.oid) k;
  while cardinality(v_left) > 0 loop
    v_next := array(select l from unnest(v_left) l
                     where l not in (select k.p from unnest(v_child, v_parent) k(c, p) where k.c in (select unnest(v_left))) order by l);
    if v_next = '{}' then
      v_next := array(select k.p from unnest(v_child, v_parent) k(c, p) where k.c in (select unnest(v_left)) and k.p in (select unnest(v_left))
                       group by k.p order by count(*), k.p limit 1);
    end if;
    return query select place + n::integer, l, coalesce(j.condition, 'workspace_id = any ($1)')
                   from unnest(v_next) with ordinality u(l, n) left join public.business_records_judged() j on j.table_name = l;
    place := place + cardinality(v_next);
    v_left := array(select l from unnest(v_left) l where l not in (select unnest(v_next)));
  end loop;
end
$fn$;
-- Switches the triggers off that would refuse a row of [p_table] or of one of [p_holding] that its keys reach, and answers with what switches each on again.
create function public.business_records_triggers_off(p_table text, p_holding text[])
returns text[] language plpgsql security definer set search_path = '' as $fn$
declare
  t record;
  v_on text[] := '{}';
begin
  for t in
    with recursive reached(oid) as (
      select format('public.%I', p_table)::regclass::oid
      union
      select k.conrelid from pg_catalog.pg_constraint k join reached r on r.oid = k.confrelid where k.contype = 'f' and k.confdeltype in ('c', 'n', 'd'))
    select c.relname, g.tgname
      from reached r join pg_catalog.pg_class c on c.oid = r.oid and c.relnamespace = 'public'::regnamespace
      join pg_catalog.pg_trigger g on g.tgrelid = c.oid and not g.tgisinternal and g.tgenabled = 'O'
     where c.relname = p_table or c.relname = any (p_holding)
     order by c.relname, g.tgname
  loop
    execute format('alter table public.%I disable trigger %I', t.relname, t.tgname);
    v_on := v_on || format('alter table public.%I enable trigger %I', t.relname, t.tgname);
  end loop;
  return v_on;
end
$fn$;
-- Every function that puts a secret into the vault, and how the secret goes with its business.
create function public.business_secrets_judged()
returns table (function_name text, goes text, reason text) language sql immutable set search_path = '' as $fn$
  values ('accounting_store_secret', 'by_name', 'named after the connection to an accounting service'),
    ('counter_journal_key_store_v1', 'by_name', 'named after the business'),
    ('counter_tse_connect_v1', 'by_name', 'named after the business'),
    ('einvoice_store_secret', 'by_name', 'named after the business'),
    ('save_business_mail_sender_v1', 'by_name', 'named after the business'),
    ('remote_link_secret_put', 'by_row', 'a row of a link names it in a column that ends with secret_id'),
    ('operator_set_federation_key', 'stays', 'belongs to the server')
$fn$;
-- The functions that put a secret into the vault and that nobody judged. While one is here, nothing goes.
create function public.business_secrets_unjudged()
returns text[] language sql stable security definer set search_path = '' as $fn$
  select coalesce(array_agg(p.proname::text order by p.proname), '{}') from pg_catalog.pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.prosrc ~* '(vault\s*\.\s*create_secret\s*\(|insert\s+into\s+vault\s*\.\s*secrets)'
     and p.proname not in (select j.function_name from public.business_secrets_judged() j)
$fn$;
-- Deletes the secrets of the rooms that no row points to, while the connections they are named after are still here. Compared by the start
-- of the name, letter by letter: in a pattern an underscore would match anything.
create function public.business_secrets_go(p_rooms uuid[])
returns void language sql security definer set search_path = '' as $fn$
  delete from vault.secrets s using (
    select public.accounting_secret_name(c.id, '') as start from public.accounting_connections c where c.workspace_id = any (p_rooms)
    union all
    select n.start from unnest(p_rooms) r cross join lateral (values (public.einvoice_secret_name(r, '')), (public.counter_tse_secret_name(r, '')),
      (public.counter_journal_key_secret_name(r)), (public.purchase_order_mail_secret_name(r))) n(start)) x
   where starts_with(s.name, x.start)
$fn$;
-- Deletes up to [p_rows] rows of the rooms, not beyond the time [p_until]. How many went, whether some are left, and what stood in the way.
create function public.business_records_piece(p_rooms uuid[], p_rows integer, p_until timestamptz)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  c_shared constant text[] := array['interworkspace_orders', 'interworkspace_changes', 'interworkspace_deliveries', 'party_links', 'party_link_decisions',
                                    'billing_party_links', 'billing_party_link_decisions'];
  t record;
  v_holding text[] := '{}';
  v_plan jsonb := '[]';
  v_has boolean;
  v_gone bigint := 0;
  v_n bigint;
  v_on text[];
  v_do text;
  v_keys uuid[];
  v_trouble text;
begin
  perform set_config('lock_timeout', '2s', true);
  perform set_config('deskilo.rest_lets', array_to_string(p_rooms, ','), true);
  for t in select o.table_name, o.condition from public.business_records_order() o order by o.place loop
    execute format('select exists (select 1 from public.%I where %s)', t.table_name, t.condition) into v_has using p_rooms;
    if v_has then
      v_holding := v_holding || t.table_name;
      v_plan := v_plan || jsonb_build_object('t', t.table_name, 'c', t.condition);
    end if;
  end loop;
  for t in select e ->> 't' as table_name, e ->> 'c' as condition from jsonb_array_elements(v_plan) with ordinality x(e, n) order by x.n loop
    loop
      exit when v_gone >= p_rows or clock_timestamp() > p_until;
      begin
        v_on := public.business_records_triggers_off(t.table_name, v_holding || c_shared);
        -- the secrets of links have a name of chance: they go with the row that names them
        for v_do in select a.attname from pg_catalog.pg_attribute a where a.attrelid = format('public.%I', t.table_name)::regclass
                                                                     and a.attname like '%secret\_id' and a.atttypid = 'uuid'::regtype and not a.attisdropped loop
          execute format('select array_agg(%I) from public.%I where %s', v_do, t.table_name, t.condition) into v_keys using p_rooms;
          delete from vault.secrets s where s.id = any (v_keys);
        end loop;
        execute format('delete from public.%1$I where ctid = any (array(select ctid from public.%1$I where %2$s limit $2))', t.table_name, t.condition)
          using p_rooms, least(p_rows - v_gone, 2000);
        get diagnostics v_n = row_count;
        set constraints all immediate;
        foreach v_do in array v_on loop execute v_do; end loop;
        v_gone := v_gone + v_n;
      exception
        when foreign_key_violation or restrict_violation or not_null_violation or lock_not_available or deadlock_detected then
          -- a later call finds its children gone, or its writers through
          v_trouble := coalesce(v_trouble, 'wait: ' || t.table_name);
          exit;
        when others then
          -- only the code: the words of an error can hold what stood in a record. The other tables go on
          v_trouble := case when v_trouble like 'error: %' then v_trouble else 'error: ' || t.table_name || ' ' || sqlstate end;
          exit;
      end;
      exit when v_n = 0;
    end loop;
  end loop;
  select exists (select 1 from jsonb_array_elements(v_plan) e
                  where public.business_records_hold(e ->> 't', e ->> 'c', p_rooms)) into v_has;
  return jsonb_build_object('gone', v_gone, 'left', v_has, 'trouble', v_trouble);
end
$fn$;
-- Whether a table still holds a row of the rooms.
create function public.business_records_hold(p_table text, p_condition text, p_rooms uuid[])
returns boolean language plpgsql stable security definer set search_path = '' as $fn$
declare
  v boolean;
begin
  execute format('select exists (select 1 from public.%I where %s)', p_table, p_condition) into v using p_rooms;
  return v;
end
$fn$;

-- ── 4. the question and the answer ──────────────────────────────────────────────────────────────────────────────────
-- How long before a step the people are told: seven days before the question, and between the yes and the deletion. A promise to people,
-- the same on every server, so no setting shortens it.
create function public.business_old_records_notice()
returns interval language sql immutable set search_path = '' as $fn$ select make_interval(days => 7) $fn$;
-- When the question comes, counted from [p_from]. After a no it is a day later at least.
create function public.business_old_records_after(p_from timestamptz, p_least integer default 0)
returns timestamptz language sql stable security definer set search_path = '' as $fn$
  select p_from + make_interval(days => greatest((public.setting_value(null, 'instance.old_records_days') #>> '{}')::integer, p_least))
$fn$;
-- The records of access and the late payments of the rooms since they went to rest: what only this server knows.
create function public.business_old_records_lines(p_rooms uuid[])
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_reads jsonb := '[]';
  v_table text;
  v_some jsonb;
begin
  foreach v_table in array public.records_of_access_at_rest() loop
    execute format('select coalesce(jsonb_agg(to_jsonb(t) - public.system_column_names() || jsonb_build_object(''record'', %L, ''at'', t.created_datetime) order by t.created_datetime), ''[]'')
                      from public.%I t join public.businesses_at_rest r on r.workspace_id = t.workspace_id where t.workspace_id = any ($1) and t.created_datetime >= r.rested_at',
                   v_table, v_table) into v_some using p_rooms;
    v_reads := v_reads || v_some;
  end loop;
  return jsonb_build_object('reads', v_reads, 'late_payments', (
    select coalesce(jsonb_agg(jsonb_build_object('provider', l.provider, 'number', l.number, 'kind', l.kind, 'day', l.arrived_on, 'by_itself', l.by_itself)
                              order by l.arrived_on, l.number), '[]') from public.business_late_payments l where l.workspace_id = any (p_rooms)));
end
$fn$;
create function public.business_old_records_count(p_rooms uuid[])
returns bigint language sql stable security definer set search_path = '' as $fn$
  select jsonb_array_length(x -> 'reads') + jsonb_array_length(x -> 'late_payments') from public.business_old_records_lines(p_rooms) x
$fn$;
-- The departure of the main room [p_main], once this server has let it go with a receipt and it was not handed back; else null.
create function public.business_old_records_departure(p_main uuid)
returns public.business_departures language sql stable security definer set search_path = '' as $fn$
  select d from public.business_departures d
   where d.business_id = p_main and d.released_at is not null and d.ended_at is null and d.copied_at is not null and d.copy_print is not null
     and public.business_moved_away(p_main)
$fn$;
-- Who owns the live room, without the second factor: enough to read the question, not to answer it.
create function public.business_old_records_owner(p_workspace_id uuid)
returns uuid language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_main uuid := public.business_rest_main_room(array(select w.id from public.workspaces w
    where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id)));
begin
  if public.mcp_is_delegated() or not exists (select 1 from public.members m where m.workspace_id = v_main and m.user_id = auth.uid()
                                                                               and m.is_owner and m.status = 'active') then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_owner'), 'only the owner decides about the old records');
  end if;
  return v_main;
end
$fn$;
-- What the owner reads: whether the question stands, what the last copy was, how many people have no code of the new server, and the file.
create function public.business_old_records_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_main uuid := public.business_old_records_owner(p_workspace_id);
  v_rooms uuid[] := public.business_rest_rooms(v_main);
  d public.business_departures := public.business_old_records_departure(v_main);
  r public.business_old_records;
  v_asks timestamptz;
  v_lines bigint;
begin
  if d.id is null then return '{"state": "none"}'; end if;
  select * into r from public.business_old_records x where x.departure_id = d.id;
  v_asks := coalesce(r.asks_at, public.business_old_records_after(d.released_at));
  v_lines := public.business_old_records_count(v_rooms);
  return jsonb_build_object(
    'state', case when r.began_at is not null then 'runs' when r.agreed_at is not null then 'agreed' when v_asks <= now() then 'asks'
                  when v_asks - public.business_old_records_notice() <= now() then 'soon' else 'waits' end,
    'name', (select w.name from public.workspaces w where w.id = v_main), 'address', d.to_address, 'moved_at', d.released_at,
    'asks_at', v_asks, 'goes_at', r.goes_at, 'copied_at', d.copied_at, 'rows', d.copy_rows, 'files', d.copy_files,
    'people', (select count(distinct m.user_id) from public.members m where m.workspace_id = any (v_rooms) and m.user_id is not null and m.status <> 'exited'),
    'file_lines', v_lines, 'file_ready', r.file_waived_at is not null or coalesce(r.file_lines >= v_lines, false) or v_lines = 0);
end
$fn$;
-- The file of the owner, with the second factor: everything this server noted after the last copy.
create function public.business_old_records_file_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  v_main uuid := public.business_old_records_owner(public.business_move_owner_require(p_workspace_id));
begin
  return public.business_old_records_lines(public.business_rest_rooms(v_main)) || jsonb_build_object('format', 1, 'business', v_main,
    'name', (select w.name from public.workspaces w where w.id = v_main), 'made_at', now());
end
$fn$;
-- The row of the question, locked for the caller, who gave the second factor. Refuses when this is no business that moved, or it runs.
create function public.business_old_records_take(p_workspace_id uuid)
returns public.business_old_records language plpgsql security definer set search_path = '' as $fn$
declare
  v_main uuid := public.business_old_records_owner(public.business_move_owner_require(p_workspace_id));
  d public.business_departures;
  r public.business_old_records;
begin
  -- a hand-back takes this row too: one of the two happens
  perform 1 from public.business_departures x where x.business_id = v_main and x.ended_at is null for update;
  d := public.business_old_records_departure(v_main);
  if d.id is null then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_moved'), 'this business has not moved, or it came back: its records stay');
  end if;
  insert into public.business_old_records (departure_id, asks_at) values (d.id, public.business_old_records_after(d.released_at)) on conflict do nothing;
  select * into r from public.business_old_records x where x.departure_id = d.id for update;
  if r.began_at is not null then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'records_go'), 'the old records are being deleted already: this cannot be taken back');
  end if;
  return r;
end
$fn$;
-- The owner saved the file, or says they do not need it.
create function public.business_old_records_file_done_v1(p_workspace_id uuid, p_lines bigint)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  r public.business_old_records := public.business_old_records_take(p_workspace_id);
begin
  perform public.business_move_owner_require(p_workspace_id);
  update public.business_old_records set file_lines = p_lines, file_at = case when p_lines is not null then now() end,
         file_waived_at = case when p_lines is null then now() end where departure_id = r.departure_id;
  return public.business_old_records_v1(p_workspace_id);
end
$fn$;
-- The answer. Yes needs the typed name and the file, and takes effect after seven days. No, before or after a yes, asks again later.
create function public.business_old_records_answer_v1(p_workspace_id uuid, p_yes boolean, p_name text default '')
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  r public.business_old_records := public.business_old_records_take(p_workspace_id);
  v_now jsonb := public.business_old_records_v1(p_workspace_id);
begin
  if p_yes is null or (r.agreed_at is null and r.asks_at > now()) then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_asked'), 'the question has not come yet');
  end if;
  if p_yes and r.agreed_at is null then
    if btrim(coalesce(p_name, '')) <> btrim(v_now ->> 'name') then
      perform public.refuse('DKR27', jsonb_build_object('reason', 'name'), 'that is not the name of the business');
    end if;
    if not (v_now ->> 'file_ready')::boolean then
      perform public.refuse('DKR27', jsonb_build_object('reason', 'file_first'), 'save your file first, or say that you do not need it');
    end if;
    update public.business_old_records set agreed_at = now(), goes_at = now() + public.business_old_records_notice() where departure_id = r.departure_id;
    perform public.business_old_records_push(r.departure_id, 'goes');
  elsif not p_yes then
    update public.business_old_records set asks_at = public.business_old_records_after(now(), 1), told_at = null, agreed_at = null, goes_at = null,
           told_goes_at = null, file_lines = null, file_at = null, file_waived_at = null where departure_id = r.departure_id;
  end if;
  if p_yes is distinct from (r.agreed_at is not null) or not p_yes then
    perform public.business_move_note(case when p_yes then 'old_records_yes' else 'old_records_no' end, jsonb_build_object('business', v_now ->> 'name', 'owner', auth.uid()));
  end if;
  return public.business_old_records_v1(p_workspace_id);
end
$fn$;
-- The operator reads each business that moved: its size, its day and how far it is. Never a person.
create function public.operator_old_records_v1()
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
begin
  perform public.instance_operator_require(false);
  return (select coalesce(jsonb_agg(jsonb_build_object('business', d.business_id, 'name', d.business_name, 'address', d.to_address, 'moved_at', d.released_at,
      'rows', d.copy_rows, 'files', d.copy_files, 'asks_at', coalesce(r.asks_at, public.business_old_records_after(d.released_at)), 'goes_at', r.goes_at,
      'began_at', r.began_at, 'rows_gone', r.rows_gone, 'rows_gone_at', r.rows_gone_at, 'trouble', r.trouble, 'done_at', r.done_at,
      -- here again with a restored backup: whether it is at rest; null when it did not come back
      'back', (select b.at_rest from public.businesses_back() b where b.departure_id = d.id)) order by d.released_at, d.id), '[]')
    from public.business_departures d left join public.business_old_records r on r.departure_id = d.id where d.released_at is not null and d.ended_at is null);
end
$fn$;
-- The operator lets the question come now, after a no as well. Only the owner answers it.
create function public.operator_old_records_ask_v1(p_business uuid)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  d public.business_departures;
begin
  perform public.instance_operator_require(true);
  d := public.business_old_records_departure(p_business);
  if d.id is null then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_moved'), 'this business has not moved, or its records are gone');
  end if;
  insert into public.business_old_records as x (departure_id, asks_at) values (d.id, now())
  on conflict (departure_id) do update set asks_at = now() where x.agreed_at is null;
  return public.operator_old_records_v1();
end
$fn$;

-- ── 5. who is told ──────────────────────────────────────────────────────────────────────────────────────────────────
-- Hands the message to the push function: 'question' seven days before the owner is asked, 'goes' after the yes. Never stops its caller.
create function public.business_old_records_push(p_departure uuid, p_about text)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_cfg public.push_config;
begin
  select * into v_cfg from public.push_config where id;
  if v_cfg.functions_url is null then return; end if;
  perform net.http_post(url := v_cfg.functions_url || '/send-push', headers := public.push_delivery_headers(v_cfg.anon_key),
                        body := jsonb_build_object('departure_id', p_departure, 'about', p_about), timeout_milliseconds := 5000);
exception when undefined_function or invalid_schema_name or raise_exception or invalid_parameter_value or insufficient_privilege then
  raise warning 'the members could not be told about the old records: %', sqlstate;
end
$fn$;
-- Whom the push function tells, given out once for each message.
create function public.business_old_records_recipients_v1(p_departure uuid, p_about text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  v_business uuid;
begin
  update public.business_old_records r set told_at = case when p_about = 'question' then now() else r.told_at end,
         told_goes_at = case when p_about = 'goes' then now() else r.told_goes_at end
   where r.departure_id = p_departure and r.began_at is null
     and case p_about when 'question' then r.told_at is null when 'goes' then r.told_goes_at is null and r.agreed_at is not null else false end;
  if not found then return null; end if;
  select d.business_id into v_business from public.business_departures d where d.id = p_departure;
  return jsonb_build_object('workspace_id', v_business, 'members', coalesce((select jsonb_agg(m.id order by m.id) from public.members m
    where m.workspace_id = v_business and m.user_id is not null and m.status <> 'exited'), '[]'::jsonb));
end
$fn$;
-- A business whose records go, or are gone: whoever knows its number reads where it is. Null when it is still here or never was.
create function public.business_moved_gone(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_build_object('moved', true, 'gone', true, 'name', d.to_label, 'business', d.business_name, 'address', d.to_address, 'country', d.to_country,
                            'key', d.to_key, 'server', d.to_server, 'moved_at', d.released_at)
    from public.business_old_records r join public.business_departures d on d.id = r.departure_id
   where r.began_at is not null and p_workspace_id = any (r.rooms) order by r.began_at desc limit 1
$fn$;
select pg_temp.patch('public.business_moved_v1(uuid)', array[
  [$a$begin
  if auth.uid() is null$a$, $a$begin
  if auth.uid() is not null and public.business_moved_gone(p_workspace_id) is not null then
    return public.business_moved_gone(p_workspace_id);
  end if;
  if auth.uid() is null$a$],
  [$a$'moved_at', v.released_at)$a$, $a$'moved_at', v.released_at)
    || coalesce((select jsonb_build_object('records_asked_at', r.asks_at, 'records_go_at', r.goes_at) from public.business_old_records r
                  where r.departure_id = v.id and (r.agreed_at is not null or r.asks_at <= now() + public.business_old_records_notice())), '{}')$a$]]);
select pg_temp.patch('public.business_move_wake(text, uuid, uuid, text)', array[
  [$a$  if v.id is null then
    return public.business_move_no('not_released'$a$, $a$  if exists (select 1 from public.business_old_records r join public.business_departures d on d.id = r.departure_id
              where d.place_id = p_place and r.began_at is not null) then
    return public.business_move_no('records_go', 'its owner agreed that the old records are deleted, and that has begun: it cannot go on here');
  end if;
  if v.id is null then
    return public.business_move_no('not_released'$a$],
  [$a$  delete from public.business_move_codes where departure_id = v.id;$a$, $a$  delete from public.business_old_records where departure_id = v.id;
  delete from public.business_move_codes where departure_id = v.id;$a$]]);

-- ── 6. every minute of the night ────────────────────────────────────────────────────────────────────────────────────
-- Begins: nobody opens the business any more, and a hand-back is refused from here on.
create function public.business_old_records_begin(p_departure uuid)
returns boolean language plpgsql security definer set search_path = '' as $fn$
declare
  d public.business_departures;
  r public.business_old_records;
  v_rooms uuid[];
  v_keys text[];
  v_on text[];
  v_do text;
begin
  select * into d from public.business_departures x where x.id = p_departure;
  v_rooms := public.business_rest_rooms(d.business_id);
  -- the lock of the rest before the row of the departure, as waking takes them
  perform public.business_rest_lock(v_rooms);
  select * into d from public.business_departures x where x.id = p_departure for update;
  select * into r from public.business_old_records x where x.departure_id = p_departure for update;
  if r.agreed_at is null or r.goes_at > now() or r.began_at is not null or (public.business_old_records_departure(d.business_id)).id is distinct from d.id
     or exists (select 1 from unnest(v_rooms) x where not public.business_moved_away(x)) then return false; end if;
  if public.business_records_unjudged() <> '{}' then
    update public.business_old_records set trouble = 'tables: ' || array_to_string(public.business_records_unjudged(), ', ') where departure_id = p_departure;
    return false;
  end if;
  if public.business_secrets_unjudged() <> '{}' then
    update public.business_old_records set trouble = 'secrets: ' || array_to_string(public.business_secrets_unjudged(), ', ') where departure_id = p_departure;
    return false;
  end if;
  if public.business_buckets_unjudged() <> '{}' then
    update public.business_old_records set trouble = 'buckets: ' || array_to_string(public.business_buckets_unjudged(), ', ') where departure_id = p_departure;
    return false;
  end if;
  v_keys := public.business_keys_unjudged() || public.business_keys_reached(v_rooms);
  if v_keys <> '{}' then
    update public.business_old_records set trouble = 'keys: ' || array_to_string(v_keys, ', ') where departure_id = p_departure;
    return false;
  end if;
  -- what came after the file was saved: the owner reads it first
  if r.file_waived_at is null and public.business_old_records_count(v_rooms) > coalesce(r.file_lines, 0) then
    update public.business_old_records set trouble = 'file' where departure_id = p_departure;
    return false;
  end if;
  insert into public.business_names_kept (business_id, name) select w.id, w.name from public.workspaces w where w.id = any (v_rooms)
  on conflict (business_id) do update set name = excluded.name;
  update public.business_old_records set began_at = now(), rooms = v_rooms, trouble = null, people = public.business_people_of(v_rooms) where departure_id = p_departure;
  perform set_config('deskilo.rest_lets', array_to_string(v_rooms, ','), true);
  v_on := public.business_records_triggers_off('members', '{}');
  update public.members set user_id = null where workspace_id = any (v_rooms) and user_id is not null;
  set constraints all immediate;
  foreach v_do in array v_on loop execute v_do; end loop;
  delete from public.business_move_codes where departure_id = p_departure;
  -- before the rows: afterwards nobody knows after which connections they were named
  perform public.business_secrets_go(v_rooms);
  perform public.business_move_note('old_records_begin', jsonb_build_object('business', d.business_id, 'address', d.to_address));
  return true;
end
$fn$;
-- Every place for files, and whether a file in it goes with the business that the first part of its path names.
create function public.business_buckets_judged()
returns table (bucket text, goes boolean, reason text) language sql immutable set search_path = '' as $fn$
  values ('floor-plans', true, 'plans, pictures and reports, by the business in the path'),
    ('bank-statements', true, 'the files of the bank, by the business in the path'),
    ('invoice-originals', true, 'invoices of suppliers, by the business in the path'),
    ('avatars', false, 'belongs to a person, whose number starts the path')
$fn$;
-- The places for files that nobody judged. While one is here, nothing goes.
create function public.business_buckets_unjudged()
returns text[] language sql stable security definer set search_path = '' as $fn$
  select coalesce(array_agg(b.id order by b.id), '{}') from storage.buckets b where b.id not in (select j.bucket from public.business_buckets_judged() j)
$fn$;
-- The files of the rooms [p_rooms] that are still in the store.
create function public.business_old_files(p_rooms uuid[])
returns table (bucket text, name text) language sql stable security definer set search_path = '' as $fn$
  select o.bucket_id, o.name from storage.objects o
   where o.bucket_id in (select j.bucket from public.business_buckets_judged() j where j.goes) and split_part(o.name, '/', 1) = any (select x::text from unnest(p_rooms) x)
$fn$;
-- Whether one of [p_rooms] stands here again, however it came: a restored backup, or a move back. Then nothing of it may go any more.
create function public.business_here_again(p_rooms uuid[])
returns boolean language sql stable security definer set search_path = '' as $fn$
  select exists (select 1 from public.workspaces w where w.id = any (p_rooms))
$fn$;
-- For the maintenance function: a lease, and up to a thousand files of businesses whose rows are gone. Nothing while another run holds it.
create function public.business_old_files_claim_v1(p_lease_seconds integer)
returns table (lease_token uuid, files jsonb) language plpgsql security definer set search_path = '' as $fn$
#variable_conflict use_column
declare
  v_token uuid := gen_random_uuid();
begin
  insert into public.maintenance_state as s (job, lease_token, lease_until, last_attempt_at)
  values ('old-records-files', v_token, now() + make_interval(secs => greatest(p_lease_seconds, 1)), now())
  on conflict (job) do update set lease_token = excluded.lease_token, lease_until = excluded.lease_until, last_attempt_at = excluded.last_attempt_at
   where s.lease_until is null or s.lease_until <= now();
  if not found then return; end if;
  return query select v_token, coalesce((select jsonb_agg(jsonb_build_object('bucket', x.bucket, 'name', x.name)) from (
    select f.bucket, f.name from public.business_old_records r cross join lateral public.business_old_files(r.rooms) f
     where r.rows_gone_at is not null and r.done_at is null and not public.business_here_again(r.rooms) order by f.bucket, f.name limit 1000) x), '[]'::jsonb);
end
$fn$;
-- For the maintenance function, right before each batch: which of these files may still go. Time passes after the claim, and the business
-- can be here again by then. None without the lease that was given out with them.
create function public.business_old_files_still_v1(p_lease uuid, p_bucket text, p_names text[])
returns text[] language sql stable security definer set search_path = '' as $fn$
  select coalesce(array_agg(distinct f.name order by f.name), '{}')
    from public.business_old_records r cross join lateral public.business_old_files(r.rooms) f
   where r.rows_gone_at is not null and r.done_at is null and not public.business_here_again(r.rooms) and f.bucket = p_bucket and f.name = any (p_names)
     and exists (select 1 from public.maintenance_state s where s.job = 'old-records-files' and s.lease_token = p_lease and s.lease_until > now())
$fn$;
-- The next piece of one business whose deletion has begun: its rows, then its files, then the word that it is done.
create function public.business_old_records_step(p_departure uuid, p_rows integer, p_seconds integer)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  r public.business_old_records;
  v jsonb;
  v_person uuid;
begin
  select * into r from public.business_old_records x where x.departure_id = p_departure;
  if r.rows_gone_at is null then
    v := public.business_records_piece(r.rooms, p_rows, clock_timestamp() + make_interval(secs => p_seconds));
    update public.business_old_records set rows_gone = rows_gone + (v ->> 'gone')::bigint, trouble = case when (v ->> 'gone')::bigint = 0 then v ->> 'trouble' end,
           rows_gone_at = case when not (v ->> 'left')::boolean then now() end where departure_id = r.departure_id;
    if (v ->> 'left')::boolean then return v || jsonb_build_object('state', 'rows'); end if;
    -- a person of the directory goes when no account, no other business and nothing else names them any more
    foreach v_person in array coalesce(r.people, '{}') loop
      begin
        if not public.business_person_named(v_person) then delete from public.directory_people p where p.id = v_person; end if;
      exception when foreign_key_violation then null;
      end;
    end loop;
    delete from public.business_names_kept k where k.business_id = any (r.rooms) and not exists (select 1 from public.interworkspace_orders o
      where k.business_id in (o.workspace_id, o.buyer_workspace_id)) and not exists (select 1 from public.party_links l where l.target_workspace_id = k.business_id)
      and not exists (select 1 from public.billing_party_links l where l.target_workspace_id = k.business_id);
  end if;
  -- here again before its files went: they stay, and it is not called done
  if public.business_here_again(r.rooms) then
    update public.business_old_records set trouble = 'back' where departure_id = r.departure_id;
    return jsonb_build_object('state', 'back');
  end if;
  if exists (select 1 from public.business_old_files(r.rooms)) then
    perform public.maintenance_tick('old-records-files');
    update public.business_old_records set people = null, trouble = null where departure_id = r.departure_id;
    return jsonb_build_object('state', 'files');
  end if;
  update public.business_old_records set people = null, trouble = null, done_at = now() where departure_id = r.departure_id;
  perform public.business_move_note('old_records_gone', jsonb_build_object('departure', r.departure_id));
  return jsonb_build_object('state', 'done');
end
$fn$;
-- The businesses that are here although their departure says they moved: a restored backup brought them back. Their records had been
-- deleted, or they are not at rest any more. One whose deletion runs just now is not back: its rest goes with its other rows. A business that came back as a move of its own has a place here, and is none of them.
create function public.businesses_back()
returns table (departure_id uuid, business_id uuid, name text, address text, at_rest boolean, gone boolean)
language sql stable security definer set search_path = '' as $fn$
  select * from (
    select d.id as departure, w.id as business, w.name as named, d.to_address as lives,
           not exists (select 1 from unnest(public.business_rest_rooms(w.id)) x where not public.business_moved_away(x)) as at_rest, r.rows_gone_at is not null as gone
      from public.business_departures d join public.workspaces w on w.id = d.business_id left join public.business_old_records r on r.departure_id = d.id
     where d.released_at is not null and d.ended_at is null
       and (r.began_at is null or r.rows_gone_at is not null)
       and not exists (select 1 from public.businesses_at_rest a where a.workspace_id = w.id and a.reason = 'arrived')
       and not exists (select 1 from public.business_places p where p.business_id = w.id and p.arrived_at > d.released_at and p.handed_back_at is null)) b
   where b.gone or not b.at_rest or exists (select 1 from public.business_old_records r where r.departure_id = b.departure and r.back_at is not null)
$fn$;
-- Puts such a business to rest again. A yes from before does not count for what came back: its owner is asked anew.
create function public.business_back_rest(p_departure uuid)
returns void language plpgsql security definer set search_path = '' as $fn$
declare
  v_main uuid := (select b.business_id from public.businesses_back() b where b.departure_id = p_departure);
  v_rooms uuid[] := public.business_rest_rooms(v_main);
  v_asks timestamptz := public.business_old_records_after(now());
begin
  if v_main is null then return; end if;
  perform public.business_rest_lock(v_rooms);
  perform 1 from public.business_departures d where d.id = p_departure for update;
  insert into public.businesses_at_rest as x (workspace_id, reason) select w, 'moved_away' from unnest(v_rooms) w
  on conflict (workspace_id) do update set reason = 'moved_away' where x.reason <> 'moved_away';
  perform set_config('deskilo.at_rest', '', true);
  delete from public.business_old_records where departure_id = p_departure;
  insert into public.business_old_records (departure_id, asks_at, back_at) values (p_departure, v_asks, now());
  perform public.business_move_note('came_back', jsonb_build_object('business', v_main, 'departure', p_departure));
end
$fn$;
-- One short call: tells whoever has to be told, begins what is due, and takes the next piece of one business. Each business stands in a
-- block of its own: an error nobody expected undoes only its piece, the triggers it switched off included, and is noted by its code.
create function public.business_old_records_go(p_rows integer default 5000, p_seconds integer default 3)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  r record;
  v_state text := 'nothing';
begin
  for r in select b.departure_id from public.businesses_back() b where b.gone or not b.at_rest loop
    begin
      perform public.business_back_rest(r.departure_id);
    exception when others then
      -- busy, most of the time: the next minute tries again, and until then Diagnostics says that it is open
      raise log 'a business that came back is not at rest yet: %', sqlstate;
    end;
  end loop;
  insert into public.business_old_records (departure_id, asks_at)
  select d.id, public.business_old_records_after(d.released_at) from public.business_departures d
   where d.released_at is not null and d.ended_at is null and (public.business_old_records_departure(d.business_id)).id = d.id
     and public.business_old_records_after(d.released_at) - public.business_old_records_notice() <= now()
  on conflict do nothing;
  for r in select x.departure_id from public.business_old_records x
            where x.told_at is null and x.agreed_at is null and x.asks_at - public.business_old_records_notice() <= now() loop
    begin
      perform public.business_old_records_push(r.departure_id, 'question');
    exception when others then
      update public.business_old_records set trouble = 'error: ' || sqlstate where departure_id = r.departure_id;
    end;
  end loop;
  for r in select x.departure_id from public.business_old_records x where x.goes_at <= now() and x.began_at is null order by x.goes_at loop
    begin
      if public.business_old_records_begin(r.departure_id) then v_state := 'began'; end if;
    exception
      when sqlstate 'DKR25' or sqlstate 'DKR26' or lock_not_available or deadlock_detected then
        -- the server is busy: the next minute tries again, and the next business is not kept waiting
        update public.business_old_records set trouble = 'busy' where departure_id = r.departure_id;
      when others or query_canceled then
        update public.business_old_records set trouble = 'error: ' || sqlstate where departure_id = r.departure_id;
    end;
  end loop;
  -- one that is here again waits with its word, and takes no turn from the others
  update public.business_old_records x set trouble = 'back'
   where x.rows_gone_at is not null and x.done_at is null and x.trouble is distinct from 'back' and public.business_here_again(x.rooms);
  select x.departure_id into r from public.business_old_records x where x.began_at is not null and x.done_at is null
     and (x.rows_gone_at is null or not public.business_here_again(x.rooms))
   order by x.trouble is not null, x.modified_datetime, x.departure_id limit 1 for update skip locked;
  if r.departure_id is null then return jsonb_build_object('state', v_state); end if;
  begin
    return public.business_old_records_step(r.departure_id, p_rows, p_seconds);
  exception when others or query_canceled then
    update public.business_old_records set trouble = 'error: ' || sqlstate where departure_id = r.departure_id;
    return jsonb_build_object('state', 'trouble');
  end;
end
$fn$;
-- a job of some hours of the night runs again after a day at the latest
select pg_temp.patch('public.job_interval(text)', array[
  [$a$make_interval(hours => 1)$a$, $a$make_interval(hours => 1)
    when p_schedule ~ '^\* [0-9]{1,2}-[0-9]{1,2} \* \* \*$' then make_interval(days => 1)$a$]]);
select pg_temp.patch('public.scheduled_jobs()', array[
  [$a$    ('deskilo-take-on-values',$a$, $a$    ('deskilo-old-records', '* 1-3 * * *', $job$select public.business_old_records_go()$job$, null, null, false),
    ('deskilo-take-on-values',$a$]]);
do $cron$
begin
  create extension if not exists pg_cron;
  perform cron.unschedule('deskilo-old-records') where exists (select 1 from cron.job where jobname = 'deskilo-old-records');
  perform cron.schedule('deskilo-old-records', '* 1-3 * * *', $job$select public.business_old_records_go()$job$);
exception when others then
  raise notice 'pg_cron unavailable (%): an operator runs business_old_records_go() until it says done', sqlerrm;
end
$cron$;

-- ── 7. who may call ─────────────────────────────────────────────────────────────────────────────────────────────────
revoke execute on function public.business_name_kept(uuid) from public, anon, authenticated, service_role;
comment on function public.business_name_kept(uuid) is 'The name of a business that moved and was deleted here.';
revoke execute on function public.business_shared_records_go() from public, anon, authenticated, service_role;
comment on function public.business_shared_records_go() is 'Takes the shared records away with a business that is deleted in any other way than after a move.';
revoke execute on function public.business_records_judged() from public, anon, authenticated, service_role;
comment on function public.business_records_judged() is 'The tables that are more than rows of one business, each with the decision what goes and why.';
revoke execute on function public.business_messages_of(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_messages_of(uuid[]) is 'The messages of a business, for what hangs on them.';
revoke execute on function public.business_shared_left(uuid, uuid, uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_shared_left(uuid, uuid, uuid[]) is 'Whether a record of two businesses goes: only when none of the two stays.';
revoke execute on function public.business_records_unjudged() from public, anon, authenticated, service_role;
comment on function public.business_records_unjudged() is 'The tables nobody decided about: while there is one, nothing is deleted.';
revoke execute on function public.business_keys_judged() from public, anon, authenticated, service_role;
comment on function public.business_keys_judged() is 'The keys through which a partner or a person loses something with a business that moved, each with the reason.';
revoke execute on function public.business_keys_unjudged() from public, anon, authenticated, service_role;
comment on function public.business_keys_unjudged() is 'The keys nobody decided about through which a table that stays would lose something: while there is one, nothing is deleted.';
revoke execute on function public.business_keys_reached(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_keys_reached(uuid[]) is 'The keys nobody decided about by which a row of another business would be changed: while there is one, nothing is deleted.';
revoke execute on function public.business_people_of(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_people_of(uuid[]) is 'The people of the directory whom the records of a business name.';
revoke execute on function public.business_person_named(uuid) from public, anon, authenticated, service_role;
comment on function public.business_person_named(uuid) is 'Whether any row still names a person of the directory.';
revoke execute on function public.business_buckets_judged() from public, anon, authenticated, service_role;
comment on function public.business_buckets_judged() is 'Every place for files, and whether its files go with a business that moved.';
revoke execute on function public.business_buckets_unjudged() from public, anon, authenticated, service_role;
comment on function public.business_buckets_unjudged() is 'The places for files nobody decided about: while there is one, nothing is deleted.';
revoke execute on function public.business_records_order() from public, anon, authenticated, service_role;
comment on function public.business_records_order() is 'The tables whose rows go, children before parents.';
revoke execute on function public.business_records_triggers_off(text, text[]) from public, anon, authenticated, service_role;
comment on function public.business_records_triggers_off(text, text[]) is 'Switches the refusals of posted records off for one deletion and says how they come on again.';
revoke execute on function public.business_secrets_judged() from public, anon, authenticated, service_role;
comment on function public.business_secrets_judged() is 'Every function that stores a secret, and how the secret goes with a business that moved.';
revoke execute on function public.business_secrets_unjudged() from public, anon, authenticated, service_role;
comment on function public.business_secrets_unjudged() is 'The functions that store a secret and that nobody decided about: while there is one, nothing is deleted.';
revoke execute on function public.business_secrets_go(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_secrets_go(uuid[]) is 'Deletes the secrets that are named after a business or its connections.';
revoke execute on function public.business_records_piece(uuid[], integer, timestamptz) from public, anon, authenticated, service_role;
comment on function public.business_records_piece(uuid[], integer, timestamptz) is 'Deletes a piece of a business that moved, in one short transaction.';
revoke execute on function public.business_records_hold(text, text, uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_records_hold(text, text, uuid[]) is 'Whether a table still holds rows of a business.';
revoke execute on function public.business_old_records_notice() from public, anon, authenticated, service_role;
comment on function public.business_old_records_notice() is 'How long before a step the people are told.';
revoke execute on function public.business_old_records_after(timestamptz, integer) from public, anon, authenticated, service_role;
comment on function public.business_old_records_after(timestamptz, integer) is 'When the question comes, by the setting.';
revoke execute on function public.business_old_records_lines(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_old_records_lines(uuid[]) is 'What only the old server knows: reads and late payments since the rest.';
revoke execute on function public.business_old_records_count(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_old_records_count(uuid[]) is 'How many lines the file of the owner has.';
revoke execute on function public.business_old_records_departure(uuid) from public, anon, authenticated, service_role;
comment on function public.business_old_records_departure(uuid) is 'The move of a business that may be asked about its old records.';
revoke execute on function public.business_old_records_owner(uuid) from public, anon, authenticated, service_role;
comment on function public.business_old_records_owner(uuid) is 'Refuses who does not own the business.';
revoke execute on function public.business_old_records_v1(uuid) from public, anon;
grant execute on function public.business_old_records_v1(uuid) to authenticated;
comment on function public.business_old_records_v1(uuid) is 'For the owner: whether the old records are asked about, and what the page shows.';
revoke execute on function public.business_old_records_file_v1(uuid) from public, anon;
grant execute on function public.business_old_records_file_v1(uuid) to authenticated;
comment on function public.business_old_records_file_v1(uuid) is 'For the owner, with the second factor: the file of what only this server knows.';
revoke execute on function public.business_old_records_take(uuid) from public, anon, authenticated, service_role;
comment on function public.business_old_records_take(uuid) is 'The question of a business, locked for its owner.';
revoke execute on function public.business_old_records_file_done_v1(uuid, bigint) from public, anon;
grant execute on function public.business_old_records_file_done_v1(uuid, bigint) to authenticated;
comment on function public.business_old_records_file_done_v1(uuid, bigint) is 'For the owner, with the second factor: the file was saved with so many lines, or null: not needed.';
revoke execute on function public.business_old_records_answer_v1(uuid, boolean, text) from public, anon;
grant execute on function public.business_old_records_answer_v1(uuid, boolean, text) to authenticated;
comment on function public.business_old_records_answer_v1(uuid, boolean, text) is 'For the owner, with the second factor: yes with the name of the business, or no; a no also takes a yes back.';
revoke execute on function public.operator_old_records_v1() from public, anon;
grant execute on function public.operator_old_records_v1() to authenticated;
comment on function public.operator_old_records_v1() is 'For the operator: the businesses that moved, their size and how far the deletion is.';
revoke execute on function public.operator_old_records_ask_v1(uuid) from public, anon;
grant execute on function public.operator_old_records_ask_v1(uuid) to authenticated;
comment on function public.operator_old_records_ask_v1(uuid) is 'For the operator, with the second factor: the owner is asked now.';
revoke execute on function public.business_old_records_push(uuid, text) from public, anon, authenticated, service_role;
comment on function public.business_old_records_push(uuid, text) is 'Hands a message about the old records to the push function.';
revoke execute on function public.business_old_records_recipients_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.business_old_records_recipients_v1(uuid, text) to service_role;
comment on function public.business_old_records_recipients_v1(uuid, text) is 'For the push function alone: whom to tell, given out once.';
revoke execute on function public.business_moved_gone(uuid) from public, anon, authenticated, service_role;
comment on function public.business_moved_gone(uuid) is 'Where a business is whose records are gone here.';
revoke execute on function public.business_old_records_begin(uuid) from public, anon, authenticated, service_role;
comment on function public.business_old_records_begin(uuid) is 'Begins the deletion a week after the yes.';
revoke execute on function public.business_old_files(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_old_files(uuid[]) is 'The stored files of a business that are still here.';
revoke execute on function public.business_here_again(uuid[]) from public, anon, authenticated, service_role;
comment on function public.business_here_again(uuid[]) is 'Whether a business whose records were deleted stands on this server again.';
revoke execute on function public.business_old_files_still_v1(uuid, text, text[]) from public, anon, authenticated;
grant execute on function public.business_old_files_still_v1(uuid, text, text[]) to service_role;
comment on function public.business_old_files_still_v1(uuid, text, text[]) is 'For the maintenance function alone, before each batch: which of the files it was given may still go.';
revoke execute on function public.business_old_files_claim_v1(integer) from public, anon, authenticated;
grant execute on function public.business_old_files_claim_v1(integer) to service_role;
comment on function public.business_old_files_claim_v1(integer) is 'For the maintenance function alone: the files of a deleted business that are still in the store.';
revoke execute on function public.business_old_records_step(uuid, integer, integer) from public, anon, authenticated, service_role;
comment on function public.business_old_records_step(uuid, integer, integer) is 'The next piece of one business whose deletion has begun.';
revoke execute on function public.businesses_back() from public, anon, authenticated, service_role;
comment on function public.businesses_back() is 'The businesses that moved and are here again with a restored backup, for the check of the installation.';
revoke execute on function public.business_back_rest(uuid) from public, anon, authenticated, service_role;
comment on function public.business_back_rest(uuid) is 'Puts a business that a restored backup brought back to rest again.';
revoke execute on function public.business_old_records_go(integer, integer) from public, anon, authenticated;
grant execute on function public.business_old_records_go(integer, integer) to service_role;
comment on function public.business_old_records_go(integer, integer) is 'The nightly job: one short step of asking and deleting.';

select public.set_deskilo_schema_version(1523);
