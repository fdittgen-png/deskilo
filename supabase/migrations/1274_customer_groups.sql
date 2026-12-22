-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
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
    raise exception '1274: billing_customers_v1 anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1274);
