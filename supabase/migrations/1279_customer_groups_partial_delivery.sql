-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- ══ 1. customer groups ══
-- (one table; one column of members; four new functions the app calls; one key, `group`, on each row of
--  billing_customers_v1. An app of the last release reads the customers as before and passes over the new key.)
--
-- A business sorts its customers into groups.
--   * customer_groups: a code of at most 20 characters, unique in the business whatever its case, and a name of at most
--     80. A group is archived, never deleted. Nobody reads the table directly: the group a customer is put in is the
--     business's own judgement of it, so it is answered only by the functions below, to whoever reads the customers.
--   * members.customer_group_id: the group of a billing customer, one of its own business. A subject that is no billing
--     customer has none, and one that stops being a customer leaves its group.
--   * customer_groups_v1 lists the groups; save_customer_group_v1 makes or edits one; archive_customer_group_v1 archives
--     one or takes it back; set_customer_group_v1 puts a customer in a group or in none.
--   * An archived group stays on its customers and is given to no other.
-- Who may: writing, whoever manages the billing customers, in the app (billing_manage_guard: DKN01, DKU02); reading,
-- whoever reads the billing customers (DKN01). Part of the billing customers: no feature and no right of its own.
-- A direct write of a customer's group from the API is refused as a missing right (DKN01).
-- Refusals: DKU04 no such billing customer (a member is answered as an unknown one); DKU05 the group changed since it was
-- read; DKU10 a code or a name that is missing or too long, or a group that is no object of named fields (detail `code`,
-- `name` or `group`); DKU11 another group of the business has the code; DKU12 no such group in the business; DKU13 the
-- group is archived.
--
-- ══ 2. partial delivery, allowed or stopped per level ══
-- (one table, two settings, four new functions the app calls, one key on each order's JSON and one optional key in an
--  order's header and in a document's line. No signature changes. An app of the last release delivers as before while
--  nothing is stopped; a delivery that a stop refuses is told in its generic words.)
--
-- A business allows or stops partial deliveries: for everybody, a customer group, a customer, an order or one line.
--   * A policy is a word (partial_delivery, delivery_charges) that is allowed, stopped or left to the level above it.
--     The most specific level that says something wins: line, order, customer, group, the business's setting, else the
--     setting's default, which allows. delivery_charges is accepted and answered, and nothing acts on it yet.
--   * The order's and the line's word is the key policies of the revision's header and of its lines, frozen with the
--     revision: the one in force counts. The words of the customer, the group and the business are read on the day of the
--     delivery, so a stop set after the confirmation holds for what is still to deliver.
--   * A stopped line leaves with everything that is left of it (DKJ05). When the order itself is stopped, one delivery
--     takes every line that still has something left, except the lines that allow a part by their own word (DKJ06).
--     Only deliveries of an order are held to it; those of a quote and of an invoice are as they were.
--   * customer_order_json tells delivery: the state of the order (none, partial, complete) and per line what is ordered,
--     delivered and left, whether a part may leave, and which level says so. order_backlog_v1 lists every line of the
--     business's orders with something left.
-- Who may: a customer's and a group's policy, whoever manages the billing customers, in the app (billing_manage_guard:
-- DKN01, DKU02); an order's and a line's, whoever saves the order; the business's, whoever changes its settings.
-- Refusals: DKJ05 a part of a stopped line (detail <line>:<left>); DKJ06 lines missing from the one delivery of a stopped
-- order (detail <line>:<left>, separated by commas); DKQ06 policies and line_<n>_policies of a wrong shape; DKU04 no such
-- customer; DKU12 no such group.

-- ── the groups ──────────────────────────────────────────────────────────────────────────────────────────────────────
create table public.customer_groups (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  code text not null check (code = btrim(code) and char_length(code) between 1 and 20),
  name text not null check (name = btrim(name) and char_length(name) between 1 and 80),
  archived_at timestamptz,
  revision integer not null default 1 check (revision >= 1),
  -- what a customer refers to: a group of its own business
  unique (workspace_id, id)
);
select public.ensure_system_columns('customer_groups');
select public.ensure_table_guards('public.customer_groups',
  array['manageBillingCustomers', 'issueInvoices', 'viewFinances']);
-- read through customer_groups_v1 and billing_customers_v1 alone: a direct read gives no row to anybody
drop policy customer_groups_select on public.customer_groups;
create unique index customer_groups_code on public.customer_groups (workspace_id, lower(code));

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('customer_groups', null);
-- END EXPORT TABLE ROWS

-- ── the group of a customer ─────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (the row names the group by its id alone; its code and name are read through the functions)
alter table public.members
  add column if not exists customer_group_id uuid,
  add constraint members_customer_group_id_fkey
    foreign key (workspace_id, customer_group_id) references public.customer_groups (workspace_id, id),
  add constraint members_group_only_on_customer check (customer_group_id is null or status = 'customer');
-- a compiled form of the stamp function cached earlier in the session rebuilds a row without the new column
alter function public.system_columns_stamp() cost 100;
create index members_customer_group on public.members (workspace_id, customer_group_id) where customer_group_id is not null;
comment on column public.members.customer_group_id is
  'The group the business sorts this billing customer into (set_customer_group_v1). Null: none, and always null for a '
  'subject that is no billing customer.';

-- A customer that stops being one leaves its group, so no change of status is refused for the group's sake; and the group
-- changes through its command, never by a direct write from the API. It runs as the caller: inside a command, the definer.
create or replace function public.members_customer_group_rules()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if new.status <> 'customer' then
    new.customer_group_id := null;
  elsif current_user in ('authenticated', 'anon') and new.customer_group_id is distinct from old.customer_group_id then
    raise exception 'the group of a customer changes through its command' using errcode = 'DKN01';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.members_customer_group_rules() from public, anon, authenticated;
create trigger members_customer_group_rules
  before update of status, customer_group_id on public.members
  for each row execute function public.members_customer_group_rules();

-- What a member who left and comes back keeps and what starts again: a group is a customer's, so a returning member has
-- none.
-- restates 1013
create or replace function public.house_member_return_columns()
returns jsonb language sql immutable set search_path = public as $fn$
  select '{"kept": ["id", "workspace_id", "user_id", "joined_at", "member_number", "origin", "person_id",
                    "managed_identity", "managed_name", "claimed_at", "preferred_locale_override",
                    "customer_capacity", "vies_vat_id", "vies_status", "vies_consultation",
                    "vies_checked_at", "vies_detail", "einvoice_endpoint_id",
                    "einvoice_endpoint_scheme", "billing_subdivision", "default_payment_method",
                    "created_datetime", "modified_datetime", "company_id", "site_id",
                    "created_by_user", "modified_by_user"],
           "reset": ["status", "is_admin", "is_owner", "co_owner", "managed_access", "managed_by",
                     "plan_id", "subscription_pct", "overage_policy", "is_kiosk",
                     "max_active_reservations", "max_simultaneous_reservations",
                     "can_reserve_level", "payment_terms", "home_site_id",
                     "vat_treatment", "vat_exemption_reason", "payment_term_profile_id", "one_time",
                     "customer_group_id"]}'::jsonb
$fn$;
revoke execute on function public.house_member_return_columns() from public, anon, authenticated;

-- ── reading ─────────────────────────────────────────────────────────────────────────────────────────────────────────
-- The group [g] as its commands, its list and a customer's row answer it.
create or replace function public.customer_group_json(g public.customer_groups)
returns jsonb
language sql immutable set search_path = public as $fn$
  select jsonb_build_object('id', g.id, 'code', g.code, 'name', g.name, 'archived', g.archived_at is not null,
                            'revision', g.revision);
$fn$;
revoke execute on function public.customer_group_json(public.customer_groups) from public, anon, authenticated;

-- Every customer group of [p_workspace_id], archived ones included (said so) and last, then by name. Read by whoever
-- reads the billing customers (DKN01).
create or replace function public.customer_groups_v1(p_workspace_id uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'reading billing customers needs its right' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(public.customer_group_json(g)
                     order by g.archived_at is not null, lower(g.name), lower(g.code))
      from public.customer_groups g
     where g.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.customer_groups_v1(uuid) from public, anon;
grant execute on function public.customer_groups_v1(uuid) to authenticated;

-- ── writing ─────────────────────────────────────────────────────────────────────────────────────────────────────────
-- Makes a group of [p_workspace_id], or edits the one [p_group] names by `id` at the `revision` it was read. `code` and
-- `name` are both sent, and stored without the spaces around them. Once per [p_request_id]: the same request again
-- answers the group it saved. An archived group may be edited: it is still read on its customers.
create or replace function public.save_customer_group_v1(p_workspace_id uuid, p_request_id uuid, p_group jsonb)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_id text;
  v_code text;
  v_name text;
  v_digest text;
  v_done jsonb;
  v_row public.customer_groups;
begin
  perform public.billing_manage_guard(p_workspace_id);
  if p_group is null or jsonb_typeof(p_group) <> 'object' then
    raise exception 'a customer group is an object of named fields' using errcode = 'DKU10', detail = 'group';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_group::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_group_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  v_id := nullif(p_group ->> 'id', '');
  v_code := btrim(coalesce(p_group ->> 'code', ''));
  v_name := btrim(coalesce(p_group ->> 'name', ''));
  if char_length(v_code) not between 1 and 20 then
    raise exception 'a customer group has a code of 1 to 20 characters' using errcode = 'DKU10', detail = 'code';
  end if;
  if char_length(v_name) not between 1 and 80 then
    raise exception 'a customer group has a name of 1 to 80 characters' using errcode = 'DKU10', detail = 'name';
  end if;
  if v_id is not null then
    -- a text that is no id names no group of the business
    if v_id ~ v_uuid then
      select * into v_row from public.customer_groups g
       where g.id = v_id::uuid and g.workspace_id = p_workspace_id
       for update;
    end if;
    if v_row.id is null then raise exception 'unknown customer group' using errcode = 'DKU12'; end if;
    if v_row.revision::text is distinct from (p_group ->> 'revision') then
      raise exception 'the customer group changed since it was read' using errcode = 'DKU05', detail = v_row.revision::text;
    end if;
  end if;
  -- the unique index decides, so two groups made at the same moment cannot both have the code
  begin
    if v_row.id is null then
      insert into public.customer_groups (workspace_id, code, name)
      values (p_workspace_id, v_code, v_name)
      returning * into v_row;
    else
      update public.customer_groups set code = v_code, name = v_name, revision = revision + 1
       where id = v_row.id
      returning * into v_row;
    end if;
  exception when unique_violation then
    raise exception 'another customer group has this code' using errcode = 'DKU11';
  end;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_group_save', v_digest,
                               public.customer_group_json(v_row));
end;
$fn$;
revoke execute on function public.save_customer_group_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.save_customer_group_v1(uuid, uuid, jsonb) to authenticated;

-- Archives the group [p_id] of [p_workspace_id] ([p_archived] true) or takes it back (false), at the revision it was read.
-- Its customers keep it. Once per [p_request_id].
create or replace function public.archive_customer_group_v1(
  p_workspace_id uuid, p_request_id uuid, p_id uuid, p_archived boolean, p_expected_revision integer)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_row public.customer_groups;
begin
  perform public.billing_manage_guard(p_workspace_id);
  v_digest := md5(concat_ws('|', p_workspace_id, coalesce(p_id::text, ''), coalesce(p_archived, true),
                            coalesce(p_expected_revision::text, '')));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_group_archive', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.customer_groups g
   where g.id = p_id and g.workspace_id = p_workspace_id
   for update;
  if v_row.id is null then raise exception 'unknown customer group' using errcode = 'DKU12'; end if;
  if v_row.revision is distinct from p_expected_revision then
    raise exception 'the customer group changed since it was read' using errcode = 'DKU05', detail = v_row.revision::text;
  end if;
  update public.customer_groups
     set archived_at = case when coalesce(p_archived, true) then coalesce(archived_at, now()) end,
         revision = revision + 1
   where id = v_row.id
  returning * into v_row;
  return public.request_finish(p_workspace_id, p_request_id, 'customer_group_archive', v_digest,
                               public.customer_group_json(v_row));
end;
$fn$;
revoke execute on function public.archive_customer_group_v1(uuid, uuid, uuid, boolean, integer) from public, anon;
grant execute on function public.archive_customer_group_v1(uuid, uuid, uuid, boolean, integer) to authenticated;

-- Puts the billing customer [p_subject] of [p_workspace_id] in the group [p_group_id], or in none (null). Answers the
-- customer and the group it now has. The group it already has is accepted again, archived or not: nothing changes.
create or replace function public.set_customer_group_v1(p_workspace_id uuid, p_subject uuid, p_group_id uuid)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_member public.members;
  v_group public.customer_groups;
begin
  perform public.billing_manage_guard(p_workspace_id);
  select * into v_member from public.members m
   where m.id = p_subject and m.workspace_id = p_workspace_id and m.status = 'customer'
   for update;
  if v_member.id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if p_group_id is not null then
    -- held until the end, so the group is not archived between this check and the write
    select * into v_group from public.customer_groups g
     where g.id = p_group_id and g.workspace_id = p_workspace_id
     for share;
    if v_group.id is null then raise exception 'unknown customer group' using errcode = 'DKU12'; end if;
    if v_group.archived_at is not null and v_member.customer_group_id is distinct from v_group.id then
      raise exception 'an archived customer group is given to no customer' using errcode = 'DKU13';
    end if;
  end if;
  update public.members set customer_group_id = p_group_id
   where id = v_member.id and customer_group_id is distinct from p_group_id;
  return jsonb_build_object('subject_id', v_member.id,
                            'group', case when v_group.id is not null then public.customer_group_json(v_group) end);
end;
$fn$;
revoke execute on function public.set_customer_group_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.set_customer_group_v1(uuid, uuid, uuid) to authenticated;

-- ── the customer list names the group ───────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- billing_customers_v1: each row gains `group`, the customer's group, or null
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.billing_customers_v1(uuid, boolean)'::regprocedure),
    $o$'one_time', m.one_time)$o$,
    $n$'one_time', m.one_time,
                                           'group', (select public.customer_group_json(g) from public.customer_groups g
                                                      where g.id = m.customer_group_id))$n$);
  if v_def is null then
    raise exception '1279: billing_customers_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sales.partial_delivery', 'bool', 'true'::jsonb, null, null, '', 'billing', array['workspace'], 'workspaceSettings', null, true, null, 'deliver_goods_v1 (sales_policy_effective)', 'Whether an order may be delivered in parts. Off: an order leaves in one delivery with everything that is left of it, unless its group, its customer, the order or one of its lines says otherwise.'),
('sales.delivery_charges', 'bool', 'true'::jsonb, null, null, '', 'billing', array['workspace'], 'workspaceSettings', null, false, null, 'sales_policy_effective', 'Whether an order is charged for its delivery. Nothing is charged by it yet.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── the words of a group and of a customer ──────────────────────────────────────────────────────────────────────────
create table public.sales_policy_overrides (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  scope text not null check (scope in ('group', 'customer')),
  customer_group_id uuid,
  member_id uuid,
  policy text not null check (policy in ('partial_delivery', 'delivery_charges')),
  allowed boolean not null,
  -- the scope names the one identity the row has
  check ((scope = 'group') = (customer_group_id is not null) and (scope = 'customer') = (member_id is not null)),
  foreign key (workspace_id, customer_group_id) references public.customer_groups (workspace_id, id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('sales_policy_overrides');
select public.ensure_table_guards('public.sales_policy_overrides',
  array['manageBillingCustomers', 'issueInvoices', 'viewFinances']);
-- read through sales_policies_v1 and the orders alone: a direct read gives no row to anybody
drop policy sales_policy_overrides_select on public.sales_policy_overrides;
create unique index sales_policy_overrides_group on public.sales_policy_overrides (workspace_id, customer_group_id, policy)
  where customer_group_id is not null;
create unique index sales_policy_overrides_customer on public.sales_policy_overrides (workspace_id, member_id, policy)
  where member_id is not null;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('sales_policy_overrides', null);
-- END EXPORT TABLE ROWS

-- ── the policies an order or a line carries ─────────────────────────────────────────────────────────────────────────
-- Whether [p_policies] may be stored: nothing, or an object of the known policies, each on, off or null (inherit).
create or replace function public.sales_policies_valid(p_policies jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select case
    when p_policies is null or p_policies = 'null'::jsonb then true
    when jsonb_typeof(p_policies) <> 'object' then false
    else not exists (select 1 from jsonb_each(p_policies) e
                      where e.key not in ('partial_delivery', 'delivery_charges')
                         or jsonb_typeof(e.value) not in ('boolean', 'null'))
  end;
$fn$;
revoke execute on function public.sales_policies_valid(jsonb) from public, anon, authenticated;

-- [p_policies] as they are stored: only the ones that say something, null when none does.
create or replace function public.sales_policies_clean(p_policies jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select case when jsonb_typeof(p_policies) = 'object' then nullif(jsonb_strip_nulls(p_policies), '{}'::jsonb) end;
$fn$;
revoke execute on function public.sales_policies_clean(jsonb) from public, anon, authenticated;

-- ── which level wins ────────────────────────────────────────────────────────────────────────────────────────────────
-- Whether [p_policy] is allowed for the member [p_member_id], given the policies its order and one of its lines carry
-- (null: none), and the level that says so: line, order, customer, group, workspace or default. Only a billing customer
-- has a word of its own or of its group.
create or replace function public.sales_policy_effective(p_workspace_id uuid, p_policy text, p_member_id uuid,
  p_order_policies jsonb, p_line_policies jsonb)
returns table (allowed boolean, source text)
language sql stable security definer set search_path = public as $fn$
  select l.allowed, l.source
    from (
      select 1 as level, (p_line_policies ->> p_policy)::boolean as allowed, 'line' as source
      union all
      select 2, (p_order_policies ->> p_policy)::boolean, 'order'
      union all
      select case when v.scope = 'customer' then 3 else 4 end, v.allowed, v.scope
        from public.members m
        join public.sales_policy_overrides v on v.workspace_id = m.workspace_id
         and (v.member_id = m.id or v.customer_group_id = m.customer_group_id)
       where m.id = p_member_id and m.workspace_id = p_workspace_id and m.status = 'customer' and v.policy = p_policy
      union all
      select 5, (public.setting_value(p_workspace_id, 'sales.' || p_policy) #>> '{}')::boolean,
             case when public.setting_origin(p_workspace_id, 'sales.' || p_policy) = 'default' then 'default' else 'workspace' end
    ) l
   where l.allowed is not null
   order by l.level
   limit 1;
$fn$;
revoke execute on function public.sales_policy_effective(uuid, text, uuid, jsonb, jsonb) from public, anon, authenticated;

-- Each policy at the scope [p_scope] (workspace, group or customer) with the identity [p_id]: own (what that scope itself
-- says, null when it inherits), allowed and source. The scope's identity is the caller's to have checked.
create or replace function public.sales_policies_json(p_workspace_id uuid, p_scope text, p_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_object_agg(k.policy, jsonb_build_object('own', o.allowed,
           'allowed', case when p_scope = 'group' then coalesce(o.allowed, e.allowed) else e.allowed end,
           'source', case when p_scope = 'group' and o.allowed is not null then 'group' else e.source end))
    from (values ('partial_delivery'), ('delivery_charges')) k (policy)
    left join public.sales_policy_overrides o on o.workspace_id = p_workspace_id and o.policy = k.policy
     and o.scope = p_scope and coalesce(o.member_id, o.customer_group_id) = p_id
    -- a group has no customer to ask for: without a word of its own it is the business's
   cross join lateral public.sales_policy_effective(p_workspace_id, k.policy,
     case when p_scope = 'customer' then p_id end, null, null) e;
$fn$;
revoke execute on function public.sales_policies_json(uuid, text, uuid) from public, anon, authenticated;

-- ── reading and writing ─────────────────────────────────────────────────────────────────────────────────────────────
-- The policies of the business (scope workspace), of one of its groups or of one of its customers, each with what the
-- scope itself says and what holds there. Read by whoever reads the billing customers or the orders (DKN01). A member who
-- is no billing customer has the business's.
create or replace function public.sales_policies_v1(p_workspace_id uuid, p_scope text, p_id uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if not (public.billing_customers_readable(p_workspace_id) or public.customer_orders_readable(p_workspace_id)) then
    raise exception 'reading the sales policies needs the right to read customers or orders' using errcode = 'DKN01';
  end if;
  if p_scope is null or p_scope not in ('workspace', 'group', 'customer') then
    raise exception 'a sales policy is the business''s, a group''s or a customer''s' using errcode = 'DKQ06', detail = 'scope';
  end if;
  if p_scope = 'group' and not exists (select 1 from public.customer_groups g
                                        where g.id = p_id and g.workspace_id = p_workspace_id) then
    raise exception 'unknown customer group' using errcode = 'DKU12';
  end if;
  if p_scope = 'customer' and not exists (select 1 from public.members m
                                           where m.id = p_id and m.workspace_id = p_workspace_id) then
    raise exception 'unknown billing subject' using errcode = 'DKU04';
  end if;
  return public.sales_policies_json(p_workspace_id, p_scope, p_id);
end;
$fn$;
revoke execute on function public.sales_policies_v1(uuid, text, uuid) from public, anon;
grant execute on function public.sales_policies_v1(uuid, text, uuid) to authenticated;

-- Allows ([p_allowed] true) or stops (false) the policy [p_policy] for a group or a customer of the business, or leaves it
-- to the level above (null). Answers what sales_policies_v1 then says of it. Sent again it changes nothing more.
create or replace function public.set_sales_policy_v1(p_workspace_id uuid, p_scope text, p_id uuid, p_policy text,
  p_allowed boolean)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
begin
  perform public.billing_manage_guard(p_workspace_id);
  if p_scope is null or p_scope not in ('group', 'customer') or p_policy is null
     or p_policy not in ('partial_delivery', 'delivery_charges') then
    raise exception 'a known sales policy is set on a group or a customer' using errcode = 'DKQ06', detail = 'policies';
  end if;
  -- the group or the customer is the lock: two changes of one policy take turns
  if p_scope = 'group' then
    perform 1 from public.customer_groups g where g.id = p_id and g.workspace_id = p_workspace_id for update;
    if not found then raise exception 'unknown customer group' using errcode = 'DKU12'; end if;
  else
    perform 1 from public.members m
     where m.id = p_id and m.workspace_id = p_workspace_id and m.status = 'customer' for update;
    if not found then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  end if;
  if p_allowed is null then
    delete from public.sales_policy_overrides o
     where o.workspace_id = p_workspace_id and o.scope = p_scope and o.policy = p_policy
       and coalesce(o.member_id, o.customer_group_id) = p_id;
  else
    update public.sales_policy_overrides o set allowed = p_allowed
     where o.workspace_id = p_workspace_id and o.scope = p_scope and o.policy = p_policy
       and coalesce(o.member_id, o.customer_group_id) = p_id;
    if not found then
      insert into public.sales_policy_overrides (workspace_id, scope, customer_group_id, member_id, policy, allowed)
      values (p_workspace_id, p_scope, case when p_scope = 'group' then p_id end, case when p_scope = 'customer' then p_id end,
              p_policy, p_allowed);
    end if;
  end if;
  return public.sales_policies_json(p_workspace_id, p_scope, p_id);
end;
$fn$;
revoke execute on function public.set_sales_policy_v1(uuid, text, uuid, text, boolean) from public, anon;
grant execute on function public.set_sales_policy_v1(uuid, text, uuid, text, boolean) to authenticated;

-- ── what an order still has to deliver ──────────────────────────────────────────────────────────────────────────────
-- The delivery of order [o], by its revision in force: state (none, partial or complete) and its goods lines in order,
-- each with ordered, delivered and left, allowed and source (may a part of it leave, and which level says so) and together
-- (true: it leaves with every other line of the order that says so). Null where the business delivers no goods on their
-- own, and for an order that delivers none: a draft, a cancelled one, a return, one without goods.
create or replace function public.customer_order_delivery(o public.customer_orders)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with lines as (
    select x.pos, g.line_id, (x.e ->> 'quantity')::numeric as ordered, g.quantity_left as still,
           -- goods that left with the invoice are no delivery, so what is not left counts as delivered too
           greatest(coalesce(d.delivered, 0), (x.e ->> 'quantity')::numeric - g.quantity_left) as delivered,
           p.allowed, p.source, not p.allowed and not whole.allowed as together
      from public.customer_order_revisions r
     cross join lateral public.sales_policy_effective(o.workspace_id, 'partial_delivery', o.subject_member_id,
                                                      r.header -> 'policies', null) whole
     cross join lateral jsonb_array_elements(r.lines) with ordinality x (e, pos)
      join public.order_goods_left(o.id) g on g.line_id = x.e ->> 'line_id'
      left join public.goods_delivered(o.workspace_id, 'order', o.id) d on d.line_id::text = g.line_id
     cross join lateral public.sales_policy_effective(o.workspace_id, 'partial_delivery', o.subject_member_id,
                                                      r.header -> 'policies', x.e -> 'policies') p
     where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
       and o.order_type <> 'return' and o.status in ('confirmed', 'invoiced')
       and public.feature_effective(o.workspace_id, 'goodsDelivery') is true
  )
  select case when count(*) > 0 then jsonb_build_object(
           'state', case when bool_and(l.still = 0) then 'complete'
                         when bool_and(l.delivered = 0) then 'none' else 'partial' end,
           'lines', jsonb_agg(jsonb_build_object(
             'line_id', l.line_id, 'ordered', trim_scale(l.ordered)::text, 'delivered', trim_scale(l.delivered)::text,
             'left', trim_scale(l.still)::text, 'allowed', l.allowed, 'source', l.source, 'together', l.together)
             order by l.pos)) end
    from lines l;
$fn$;
revoke execute on function public.customer_order_delivery(public.customer_orders) from public, anon, authenticated;

-- Every line of the business's confirmed and invoiced orders with something left to deliver, the earliest day wanted
-- first: the order, the line and its figures as customer_order_delivery tells them. Read by whoever reads the orders
-- (DKN01), while the business delivers goods (DKJ01).
create or replace function public.order_backlog_v1(p_workspace_id uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  if public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then
    raise exception 'goods deliveries are not switched on in this business' using errcode = 'DKJ01';
  end if;
  return coalesce((
    select jsonb_agg(d.line || jsonb_build_object(
             'order_id', o.id, 'reference', o.reference, 'status', o.status, 'subject_id', o.subject_member_id,
             'line_number', public.document_line_numbers(r.lines) -> (x.e ->> 'line_id'),
             'description', x.e ->> 'description', 'unit', x.e -> 'unit', 'item_id', x.e ->> 'item_id',
             'requested_on', day.wanted)
           order by day.wanted nulls last, o.created_datetime, o.id, x.pos)
      from public.customer_orders o
      join public.customer_order_revisions r on r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
     cross join lateral jsonb_array_elements(public.customer_order_delivery(o) -> 'lines') d (line)
     cross join lateral jsonb_array_elements(r.lines) with ordinality x (e, pos)
     cross join lateral (select coalesce(r.requested_on, public.document_day(x.e ->> 'requested_on')) as wanted) day
     where o.workspace_id = p_workspace_id and o.status in ('confirmed', 'invoiced')
       and x.e ->> 'line_id' = d.line ->> 'line_id' and (d.line ->> 'left')::numeric > 0), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.order_backlog_v1(uuid) from public, anon;
grant execute on function public.order_backlog_v1(uuid) to authenticated;

-- Refuses a delivery of order [p_order_id] that takes a part of a stopped line (DKJ05) or, of a stopped order, leaves
-- behind a line that must go with the others (DKJ06). [p_lines] as deliver_goods_v1 takes them; a line it cannot deliver
-- at all, or too much of one, is left to that function's own refusals. Called while the order is locked.
create or replace function public.order_delivery_policy_check(p_order_id uuid, p_lines jsonb)
returns void
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_due jsonb;
  v_part text;
  v_missing text;
begin
  select public.customer_order_delivery(o) -> 'lines' into v_due from public.customer_orders o where o.id = p_order_id;
  with due as (
    select d.line_id, d."left", d.allowed, d.together, w.quantity
      from jsonb_to_recordset(coalesce(v_due, '[]'::jsonb))
             as d (line_id text, "left" numeric, allowed boolean, together boolean)
      left join (select nullif(e ->> 'line_id', '')::uuid::text as line_id, nullif(e ->> 'quantity', '')::numeric as quantity
                   from jsonb_array_elements(p_lines) e) w on w.line_id = d.line_id
     where d."left" > 0
  )
  select min(due.line_id || ':' || trim_scale(due."left")::text)
           filter (where not due.allowed and due.quantity > 0 and due.quantity < due."left"),
         string_agg(due.line_id || ':' || trim_scale(due."left")::text, ',' order by due.line_id)
           filter (where due.together and due.quantity is null)
    into v_part, v_missing
    from due;
  if v_part is not null then
    raise exception 'a line without partial delivery leaves whole' using errcode = 'DKJ05', detail = v_part;
  end if;
  if v_missing is not null then
    raise exception 'an order without partial delivery leaves in one delivery' using errcode = 'DKJ06', detail = v_missing;
  end if;
end;
$fn$;
revoke execute on function public.order_delivery_policy_check(uuid, jsonb) from public, anon, authenticated;

-- ── the functions that learn of it ──────────────────────────────────────────────────────────────────────────────────

-- deliver_goods_v1: an order's delivery is held to the policies, once the order and its items are locked
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid)'::regprocedure),
    $o$  insert into public.goods_deliveries (id, workspace_id, source_kind,$o$,
    $n$  -- a stopped line leaves whole, and a stopped order in one delivery
  if p_source_kind = 'order' then
    perform public.order_delivery_policy_check(p_source_id, p_lines);
  end if;
  insert into public.goods_deliveries (id, workspace_id, source_kind,$n$);
  if v_def is null then
    raise exception '1279: deliver_goods_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- customer_order_json: the order says what it delivered and what is left; stated whole from its snapshot, with one key more
-- restates 1258
CREATE OR REPLACE FUNCTION public.customer_order_json(o customer_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'order_id', o.id, 'subject_id', o.subject_member_id, 'reference', o.reference, 'status', o.status,
    'origin_quote_id', o.origin_quote_id,
    -- what kind the order is, and the order or the project it names
    'order_type', o.order_type,
    'returns_order_id', o.returns_order_id,
    'returns_order_reference', (select r.reference from public.customer_orders r where r.id = o.returns_order_id),
    'project_id', o.project_id,
    'project_title', (select p.title from public.freelance_projects p
                       where p.workspace_id = o.workspace_id and p.id = o.project_id),
    'origin_quote_reference', (select q.reference from public.customer_quotes q where q.id = o.origin_quote_id),
    'cancelled_at', o.cancelled_at, 'cancel_reason', o.cancel_reason,
    -- a confirmed order whose amendment is open: the confirmed revision still holds, the change waits
    'has_open_change', o.status = 'confirmed' and exists (
      select 1 from public.customer_order_revisions d where d.order_id = o.id and d.status = 'draft'),
    'created_at', o.created_datetime,
    'revisions', coalesce((select jsonb_agg(jsonb_build_object(
        'revision', r.revision, 'status', r.status, 'draft_version', r.draft_version,
        'ordered_on', r.ordered_on, 'requested_on', r.requested_on,
        'buyer_reference', r.buyer_reference, 'notes', r.notes,
        'payment_term_profile_id', r.payment_term_profile_id,
        'header', r.header,
        'currency', public.customer_order_revision_currency(r),
        'lines', case when r.status = 'confirmed' then r.frozen -> 'lines' else r.lines end,
        -- each line's number by its identity (a confirmed revision's lines are the frozen ones, which carry none)
        'line_numbers', public.document_line_numbers(r.lines),
        -- where each line came from: its quote and the quote's own line, whatever the order's number
        'line_origins', public.customer_order_line_origins(o, r.lines),
        -- each line's day wanted and ship day, and where each comes from
        'line_dates', public.customer_order_line_dates(o, r),
        -- where each line's price comes from, its list price and the percentage taken off it
        'line_prices', public.document_line_prices(r.lines),
        -- the draft's lines whose price the customer accepted, which no save works out again
        'accepted_lines', case when r.status = 'draft'
          then public.document_lines_accepted(o.workspace_id, r.lines, o.returns_order_id::text, o.id,
                                              public.customer_order_revision_currency(r)) else '[]'::jsonb end,
        'totals', case when r.status = 'confirmed' then r.frozen -> 'totals' else null end,
        'content_digest', r.content_digest, 'confirmed_at', r.confirmed_at, 'superseded', r.superseded_at is not null)
        order by r.revision)
      from public.customer_order_revisions r where r.order_id = o.id), '[]'::jsonb),
    'invoicing', (select jsonb_build_object('invoice_id', i.invoice_id, 'number', v.number, 'invoiced_at', i.invoiced_at)
      from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id where i.order_id = o.id),
    -- the payment of the order's invoice, read from it: none while there is no invoice
    'payment', public.customer_order_payment(o),
    -- the seller's ship day, moved without a revision, at the version a change names
    'ship_confirmed_on', (select s.ship_confirmed_on from public.customer_order_ship_dates s
                           where s.order_id = o.id and s.line_id = ''),
    'ship_dates_version', o.ship_dates_version,
    'late', public.customer_order_late(o),
    -- what is delivered and left, per line, and whether a part of it may leave
    'delivery', public.customer_order_delivery(o),
    'goods_to_deliver', o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists (
      select 1 from public.order_goods_left(o.id) g where g.quantity_left > 0));
$function$;
revoke execute on function public.customer_order_json(public.customer_orders) from public, anon, authenticated;

-- customer_order_header_clean: the header key policies; sent with nothing in it, it is removed as a key sent as null is
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_order_header_clean(uuid, jsonb)'::regprocedure),
    $o$  -- A key sent as JSON null is let through$o$,
    $n$  -- whether parts of the order may be delivered, and charges asked for: each on, off or left to the customer
  if not public.sales_policies_valid(p_header -> 'policies') then
    raise exception 'the policies of an order are the known ones, each on or off' using errcode = 'DKQ06', detail = 'policies';
  end if;
  -- A key sent as JSON null is let through$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$- 'payment_method' - 'contact' - 'discount_percent') loop$o$,
    $n$- 'payment_method' - 'contact' - 'discount_percent' - 'policies') loop$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$trim_scale((p_header ->> 'discount_percent')::numeric)::text) end;$o$,
    $n$trim_scale((p_header ->> 'discount_percent')::numeric)::text) end
         || case when p_header ? 'policies'
                 then jsonb_build_object('policies', public.sales_policies_clean(p_header -> 'policies'))
                 else '{}'::jsonb end;$n$);
  if v_def is null then
    raise exception '1279: a customer_order_header_clean anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- customer_quote_line_clean: the line key policies, of a quote and of an order
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_quote_line_clean(jsonb, integer)'::regprocedure),
    $o$  if cardinality(v_missing) > 0 then$o$,
    $n$  if not public.sales_policies_valid(p_line -> 'policies') then v_missing := v_missing || (v_pre || 'policies'); end if;
  if cardinality(v_missing) > 0 then$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    'price_source', nullif(p_line ->> 'price_source', ''))));$o$,
    $n$    'price_source', nullif(p_line ->> 'price_source', ''),
    'policies', public.sales_policies_clean(p_line -> 'policies'))));$n$);
  if v_def is null then
    raise exception '1279: a customer_quote_line_clean anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- document_lines_dated: what a line keeps from its stored self, its policies as its day
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.document_lines_dated(jsonb, jsonb, jsonb, date, date)'::regprocedure),
    $o$    v_out := v_out || jsonb_build_array(case when v_day is null$o$,
    $n$    -- the same for its policies: an app that does not know the key takes no stop away
    if (jsonb_typeof(v_sent) = 'object' and v_sent ? 'policies') is not true then
      v_line := v_line || coalesce((
        select jsonb_build_object('policies', s -> 'policies')
          from jsonb_array_elements(case when jsonb_typeof(p_stored) = 'array' then p_stored else '[]'::jsonb end) s
         where jsonb_typeof(s) = 'object' and s ->> 'line_id' = v_line ->> 'line_id' and s ? 'policies'
         limit 1), '{}'::jsonb);
    end if;
    v_out := v_out || jsonb_build_array(case when v_day is null$n$);
  if v_def is null then
    raise exception '1279: document_lines_dated anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1279);
