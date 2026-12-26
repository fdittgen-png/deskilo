-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one function is new, and no signature an app calls changes. An app of the last release shows the new member among the
--  members, and goes on listing their billing record as it lists every other.)
--
-- A billing customer becomes a member, and it stays the one record they have.
--
--   * billing_customer_becomes_member_v1 is the only way. It needs the right to manage customers and the right to manage
--     members, and it gives no role, no plan and no login: those follow by the ways every member has.
--   * An archived customer is brought back first (DKU17), a customer met once is kept first (DKU18). An unknown record and
--     somebody who is a member already get the same answer (DKU04).
--   * The billing record stays, and says that this member was a customer. As long as it is there, the invoices print it, and
--     it can still be read and saved, with the addresses, the group, the item codes and the sales policies that hang on it.
--     customer_record_kept answers that in one place.
--   * A place that was rented before is checked in as it was agreed. Its rent goes on an invoice of its own or on the month
--     of the member (1408, 1315), never on both.
--   * An access to the invoices given before stays or ends as whoever makes the change says (DKU19 asks for it). It shows
--     invoices and payments; what the member used is read by the member alone.
--   * The account of a guest who bought online goes on with the same record as long as nobody else signs in with it.

create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- ── whose billing record the business keeps ─────────────────────────────────────────────────────────────────────────

-- Whether this business keeps a billing record of its own for this person: a billing customer, or a member (also a paused
-- one) who was one and whose record is still there. Somebody who left has none that is kept up.
create function public.customer_record_kept(p_member public.members)
returns boolean language sql stable set search_path = public as $$
  select p_member.status = 'customer'
      or (p_member.status in ('active', 'paused')
          and exists (select 1 from public.billing_parties b
                       where b.member_id = p_member.id and b.workspace_id = p_member.workspace_id));
$$;
revoke execute on function public.customer_record_kept(public.members) from public, anon, authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.billing_party_save_v1(uuid, uuid, jsonb, integer, text)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$from\s+public\.members\s+where\s+id\s*=\s*p_subject\s+and\s+workspace_id\s*=\s*p_workspace\s+and\s+status\s*=\s*'customer'$p$,
    $n$from public.members m
   where m.id = p_subject and m.workspace_id = p_workspace and public.customer_record_kept(m)$n$);
  if v_def is null then
    raise exception '1410: a place of billing_party_save_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.save_customer_address_v1(uuid, uuid, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$m\.status\s*=\s*'customer'$p$,
    $n$public.customer_record_kept(m)$n$);
  if v_def is null then
    raise exception '1410: a place of save_customer_address_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.archive_customer_address_v1(uuid, uuid, uuid, boolean, integer)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$m\.status\s*=\s*'customer'$p$,
    $n$public.customer_record_kept(m)$n$);
  if v_def is null then
    raise exception '1410: a place of archive_customer_address_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.customer_addresses_v1(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$m\.status\s*=\s*'customer'$p$,
    $n$public.customer_record_kept(m)$n$);
  if v_def is null then
    raise exception '1410: a place of customer_addresses_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.set_customer_group_v1(uuid, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$m\.status\s*=\s*'customer'$p$,
    $n$public.customer_record_kept(m)$n$);
  if v_def is null then
    raise exception '1410: a place of set_customer_group_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.save_customer_item_code_v1(uuid, uuid, integer, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$m\.status\s*=\s*'customer'$p$,
    $n$public.customer_record_kept(m)$n$);
  if v_def is null then
    raise exception '1410: a place of save_customer_item_code_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.set_sales_policy_v1(uuid, text, uuid, text, boolean)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$m\.status\s*=\s*'customer'$p$,
    $n$public.customer_record_kept(m)$n$);
  if v_def is null then
    raise exception '1410: a place of set_sales_policy_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.sales_policy_effective(uuid, text, uuid, jsonb, jsonb)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$m\.status\s*=\s*'customer'$p$,
    $n$public.customer_record_kept(m)$n$);
  if v_def is null then
    raise exception '1410: a place of sales_policy_effective is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A group belongs to whoever has a billing record: a customer, or the member they became. The trigger below says who that
-- is; the table keeps a group from everybody who asks to join or left.
alter table public.members
  drop constraint members_group_only_on_customer,
  add constraint members_group_only_on_customer check (customer_group_id is null or status in ('customer', 'active', 'paused'));

-- The group of a customer is kept with their billing record and changes through its command alone. Whoever has no such
-- record is in no group.
-- restates 1283
create or replace function public.members_customer_group_rules()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.status = 'customer' or old.customer_group_id is not null then
    if current_user in ('authenticated', 'anon') and new.customer_group_id is distinct from old.customer_group_id then
      raise exception 'the group of a customer changes through its command' using errcode = 'DKN01';
    end if;
  end if;
  -- judged by the row as it will be: the table still holds the status of before
  if new.customer_group_id is not null and new.status <> 'customer'
     and (current_user in ('authenticated', 'anon') and old.customer_group_id is null
          or not (new.status in ('active', 'paused')
                  and exists (select 1 from public.billing_parties b where b.member_id = new.id))) then
    new.customer_group_id := null;
  end if;
  return new;
end;
$$;
revoke execute on function public.members_customer_group_rules() from public, anon;

-- ── what the month's invoice prints ─────────────────────────────────────────────────────────────────────────────────

-- The month's invoice names its buyer as every other invoice does (standalone_invoice_buyer): by the billing record as long
-- as there is one, then by the person's own profile, then by what the business keeps for them. Until now no member had a
-- billing record, so nothing changes for the others.
do $patch$
declare
  v_def text := pg_get_functiondef('public.create_invoice(uuid, uuid, text, uuid, boolean, text, boolean, text, text, text)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$coalesce\s*\(\s*\(select\s+to_jsonb\(p\)\s+from\s+public\.profiles\s+p\s+where\s+p\.id\s*=\s*v_subject\.user_id\)$p$,
    $n$coalesce(public.billing_party_buyer(p_workspace_id, v_subject.id),
                    (select to_jsonb(p) from public.profiles p where p.id = v_subject.user_id)$n$);
  if v_def is null then
    raise exception '1410: a place of create_invoice is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── what an access to the invoices shows ────────────────────────────────────────────────────────────────────────────

-- An access to the invoices of a record shows its invoices and payments. What somebody used is read by the person alone.
do $patch$
declare
  v_def text := pg_get_functiondef('public.my_financial_activity_v2(text, timestamptz, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$p_kind\s*=\s*'usage'\s+and\s+m\.id\s+in\s*\(\s*select\s+public\.my_finance_subjects\(\)\s*\)$p$,
    $n$p_kind='usage' and m.user_id=auth.uid()$n$);
  if v_def is null then
    raise exception '1410: a place of my_financial_activity_v2 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── what was rented before ──────────────────────────────────────────────────────────────────────────────────────────

-- A rental that is booked already is checked in as it was agreed, also when the customer became a member since. A new one is
-- judged by whom the room is open to, as every member's is.
do $patch$
declare
  v_def text := pg_get_functiondef('public.reservation_rental_guard()'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$m\.id\s*=\s*new\.member_id\s+and\s+m\.status\s*=\s*'customer'$p$,
    $n$m.id = new.member_id
                            and (m.status = 'customer' or (v_booked and public.customer_record_kept(m)))$n$);
  if v_def is null then
    raise exception '1410: a place of reservation_rental_guard is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── the next purchase online ────────────────────────────────────────────────────────────────────────────────────────

-- The records an account reaches with its key of a guest: each as long as nobody signs in with it, or when the account itself
-- does. Whatever reads the keys asks this.
create function public.class_guest_records(p_account uuid)
returns setof uuid language sql stable security definer set search_path = public as $$
  select m.id
    from public.class_guest_keys g join public.members m on m.workspace_id = g.workspace_id and m.id = g.member_id
   where g.account_id = p_account and (m.user_id is null or m.user_id = p_account)
$$;
revoke execute on function public.class_guest_records(uuid) from public, anon, authenticated;

-- The record of an account that signed in as a guest of the classes: the guest's, the customer's a purchase made of it, or
-- the member's this customer became, as long as nobody signs in with it and the account still has the access to its invoices
-- that the purchase gave it: where that was ended, the next purchase opens a record of its own. A member who left is not
-- found: they come back with a new record, as everybody does.
-- restates 1265
create or replace function public.class_guest_of(p_workspace uuid, p_account uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select m.id
    from public.class_guest_records(p_account) r(id) join public.members m on m.id = r.id
   where m.workspace_id = p_workspace and m.user_id is null
     and ((m.status = 'exited' and m.managed_by is null) or m.status = 'customer'
          or (public.customer_record_kept(m)
              and exists (select 1 from public.billing_access_grants g
                           where g.workspace_id = m.workspace_id and g.financial_subject_id = m.id
                             and g.principal_user_id = p_account and g.revoked_at is null)))
$$;
revoke execute on function public.class_guest_of(uuid, uuid) from public, anon;

-- The passes an account lists and the purchases it may withdraw from, by the same answer.
do $patch$
declare
  v_def text := pg_get_functiondef('public.class_passes_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$select\s+g\.member_id\s+from\s+public\.class_guest_keys\s+g\s+where\s+g\.account_id\s*=\s*actor$p$,
    $n$select r.id from public.class_guest_records(actor) r(id)$n$);
  if v_def is null then
    raise exception '1410: a place of class_passes_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.class_purchase_of_account(session_place_purchases, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$exists\s*\(\s*select\s+1\s+from\s+public\.class_guest_keys\s+g\s+where\s+g\.workspace_id\s*=\s*p_pp\.workspace_id\s+and\s+g\.member_id\s*=\s*m\.id\s+and\s+g\.account_id\s*=\s*p_account\s*\)$p$,
    $n$m.id in (select r.id from public.class_guest_records(p_account) r(id))$n$);
  if v_def is null then
    raise exception '1410: a place of class_purchase_of_account is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- An account has one key. When the record it opened belongs to somebody's login now, or its member left, the key goes to
-- the new record; before, there was no such case, and the second key would be refused.
do $patch$
declare
  v_def text := pg_get_functiondef('public.class_reserve_v1(uuid, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$insert\s+into\s+public\.class_guest_keys\s+values\s*\(\s*p_workspace\s*,\s*actor\s*,\s*guest\s*\)$p$,
    $n$insert into public.class_guest_keys values(p_workspace,actor,guest)
      on conflict (workspace_id, account_id) do update set member_id = excluded.member_id$n$);
  if v_def is null then
    raise exception '1410: a place of class_reserve_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.class_buy_v1(uuid, uuid, uuid, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def,
    $p$values\s*\(\s*p_workspace\s*,\s*actor\s*,\s*v_who\.id\s*\)$p$,
    $n$values (p_workspace, actor, v_who.id)
    on conflict (workspace_id, account_id) do update set member_id = excluded.member_id$n$);
  if v_def is null then
    raise exception '1410: a place of class_buy_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The commands whose request is kept: the list as it is, with one more. Added to what the installation has, so that a kind
-- another file adds meanwhile stays.
do $$
declare
  v_def text := (select pg_get_constraintdef(c.oid) from pg_constraint c
                  where c.conrelid = 'public.command_request'::regclass and c.conname = 'command_request_command_check');
  v_new text := pg_temp.place_replace(v_def, $p$'billing_customer_create'(::text)?$p$,
                                      $n$'billing_customer_create'\1, 'billing_customer_becomes_member'\1$n$);
begin
  if v_new is null then
    raise exception '1410: the list of the kept commands is not found' using errcode = 'P0001';
  end if;
  alter table public.command_request drop constraint command_request_command_check;
  execute 'alter table public.command_request add constraint command_request_command_check ' || v_new;
end
$$;

-- ── the command ─────────────────────────────────────────────────────────────────────────────────────────────────────

-- A billing customer becomes a member with the same record: number, invoices, open amounts, passes, bookings and terms stay
-- where they are. p_expected_revision is the revision of the billing record the question was read with. p_keep_access
-- answers for every access to the invoices that is open now, an invitation that can still be taken included: true leaves
-- them, false ends them. Where one is open and no answer is given, the command asks for it (DKU19, the detail says how many).
-- Without an open access it has no effect. The answer names the record and that revision, which this command does not change.
create function public.billing_customer_becomes_member_v1(p_workspace uuid, p_subject uuid, p_expected_revision integer,
                                                          p_request_id uuid, p_keep_access boolean default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_done jsonb;
  v_member public.members;
  v_party public.billing_parties;
  v_identity jsonb;
  v_open uuid[];
begin
  perform public.billing_manage_guard(p_workspace);
  if not public.has_permission(p_workspace, 'manageMembers') then
    raise exception 'a customer becomes a member by whoever manages the members too' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace, 'managedProfiles');
  v_done := public.command_request_begin(p_workspace, p_request_id, 'billing_customer_becomes_member',
    md5(jsonb_build_array(p_subject, p_expected_revision, p_keep_access)::text));
  if v_done is not null then return v_done; end if;
  -- the member's row first, as billing_party_save_v1 takes them, so the two never wait for each other
  select * into v_member from public.members m
   where m.id = p_subject and m.workspace_id = p_workspace and m.status = 'customer'
   for update;
  select * into v_party from public.billing_parties b
   where b.member_id = v_member.id and b.workspace_id = p_workspace
   for update;
  if v_party.member_id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if v_party.revision is distinct from p_expected_revision then
    raise exception 'the billing identity changed since it was read' using errcode = 'DKU05', detail = v_party.revision::text;
  end if;
  if v_party.archived_at is not null then
    raise exception 'an archived customer is brought back before they become a member' using errcode = 'DKU17';
  end if;
  if v_member.one_time then
    raise exception 'a customer met once is kept before they become a member' using errcode = 'DKU18';
  end if;
  select array_agg(g.id order by g.invited_at, g.id) into v_open from public.billing_access_grants g
   where g.workspace_id = p_workspace and g.financial_subject_id = v_member.id and g.revoked_at is null
     and (g.principal_user_id is not null or g.expires_at > now());
  if v_open is not null and p_keep_access is null then
    raise exception 'say whether the access to the invoices stays or ends' using errcode = 'DKU19',
      detail = cardinality(v_open)::text;
  end if;
  v_identity := public.managed_identity_clean(public.billing_party_buyer(p_workspace, v_member.id));
  if public.managed_identity_name(v_identity) = '' then
    raise exception 'a managed profile needs a name' using errcode = 'DKN02', detail = 'name';
  end if;
  perform set_config('deskilo.customer_handover', 'on', true);
  update public.members
     set status = 'active', managed_by = auth.uid(), managed_access = '{}'::jsonb,
         managed_identity = public.managed_identity_public(v_identity),
         managed_name = public.managed_identity_name(v_identity),
         subscription_pct = 0, overage_policy = public.new_member_overage(p_workspace, 0)
   where id = v_member.id;
  perform set_config('deskilo.customer_handover', '', true);
  if p_keep_access is false and v_open is not null then
    perform public.billing_access_revoke_v1(o.id, '') from unnest(v_open) as o(id);
  end if;
  insert into public.managed_identities (member_id, workspace_id, identity)
  values (v_member.id, p_workspace, v_identity)
  on conflict (member_id) do update set identity = excluded.identity;
  insert into public.data_access_log (workspace_id, actor_member_id, subject_member_id, category)
  select p_workspace, me.id, v_member.id, 'profile' from public.members me
   where me.workspace_id = p_workspace and me.user_id = auth.uid();
  return public.command_request_end(p_workspace, p_request_id,
    jsonb_build_object('subject_id', v_member.id, 'revision', v_party.revision));
end;
$$;
revoke execute on function public.billing_customer_becomes_member_v1(uuid, uuid, integer, uuid, boolean) from public, anon;
grant execute on function public.billing_customer_becomes_member_v1(uuid, uuid, integer, uuid, boolean) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1410);
