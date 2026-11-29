-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one table seeded from the clauses each business already prints; two nullable references; invoice_maturity_freeze,
--  apply_payment_terms_decision and export_workspace_records restated from their live definitions; save_supplier_terms_v1 patched
--  at asserted anchors of 1003's definition)
--
-- #4522 (FIN-15, PR a) -- the payment terms are the business's own profiles, and the due dates read them.
--   * payment_term_profiles(workspace_id, code, label, sort_order, built_in, is_default, retired_at): the days an invoice or a bill is
--     due after its date (0..365), optionally to the end of that month; an early-payment discount (percent and days, both or
--     neither); the late penalty (a yearly rate) and the recovery indemnity (an amount) as values; and the clause texts a profile
--     keeps from before (`clauses`, the four keys of payment_terms_clean). Never deleted, only retired; its code and business never
--     move. Two active profiles of a business do not share a label. At most one is the business's default, and the default is
--     never retired.
--   * members.payment_term_profile_id: a member's own profile, set only through the approved payment_terms_change request (right
--     paymentTermsEdit, the same validation and audit as the clause texts): request_payment_term_profile_change asks for it, and
--     apply_payment_terms_decision writes it on confirmation. null = the business's default. A member who returns starts on
--     the default: house_member_return_columns names it reset, as their clause texts are.
--   * suppliers.payment_term_profile_id, written by save_supplier_terms_v1 beside the supplier's days.
--   * payment_term_profile(workspace, profile) is the one reader of a profile; payment_term_due_on(profile, day) is the one rule for
--     the day a document falls due.
--   * invoice_maturity_freeze: an invoice of a business with the feature on is due after the profile of its member, else the
--     business's default profile (basis document_term), else the dunning days as before. Frozen at issue: editing a profile never
--     moves an issued invoice.
--   * The clauses each business prints today (workspaces.invoice_legal) become one built-in profile, workspace_default, whose clause
--     text is that text and whose days are the dunning days in force; it is the default only where those days were configured, so
--     an unconfigured business keeps its default_term maturity.
--   * The table joins the business's export.
-- After the two ADD COLUMNs, a no-op recompile of system_columns_stamp() (`alter function ... cost 100`): a compiled form cached
-- earlier in the session rebuilds a row without the new column and writes it as NULL.
-- A refusal carries DKX03 (the payment-term profile refusal; checked free in lib/core/codes/dk_code.dart).

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('paymentTermProfiles', 'invoicing', true, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- a default-on feature that is not core reads as off where the business's flags do not hold the key (feature_raw, 0227): the
-- existing businesses are given it
update public.workspaces set feature_flags = feature_flags || '{"paymentTermProfiles": true}'::jsonb
 where not (coalesce(feature_flags, '{}'::jsonb) ? 'paymentTermProfiles');

create table public.payment_term_profiles (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  code text not null check (code ~ '^[a-z][a-z0-9_]{0,39}$'),
  label text not null default '' check (char_length(label) <= 80),
  sort_order int not null default 1000 check (sort_order between 0 and 100000),
  built_in boolean not null default false,
  is_default boolean not null default false,
  retired_at timestamptz,
  due_days int not null default 30 check (due_days between 0 and 365),
  end_of_month boolean not null default false,
  discount_percent numeric(5, 2) check (discount_percent is null or (discount_percent > 0 and discount_percent < 100)),
  discount_days int check (discount_days is null or discount_days between 0 and 365),
  late_penalty_rate numeric(6, 3) check (late_penalty_rate is null or late_penalty_rate between 0 and 100),
  recovery_indemnity_minor int check (recovery_indemnity_minor is null or recovery_indemnity_minor between 0 and 100000000),
  clauses jsonb not null default '{}'::jsonb check (jsonb_typeof(clauses) = 'object'),
  check (built_in or btrim(label) <> ''),
  check ((discount_percent is null) = (discount_days is null)),
  check (not (is_default and retired_at is not null)),
  unique (workspace_id, code)
);
select public.ensure_system_columns('payment_term_profiles');
create unique index payment_term_profiles_active_label on public.payment_term_profiles (workspace_id, lower(btrim(label)))
  where retired_at is null and btrim(label) <> '';
create unique index payment_term_profiles_one_default on public.payment_term_profiles (workspace_id) where is_default;

-- the rules of a row: never deleted (but with its business), its code, business and built-in kind never move
create or replace function public.payment_term_profiles_guard()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' then
    if pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      return old;
    end if;
    raise exception 'a payment-term profile is retired, never deleted' using errcode = 'DKX03', detail = 'profile_fixed';
  end if;
  if new.workspace_id <> old.workspace_id or new.code <> old.code or new.built_in <> old.built_in then
    raise exception 'the code of a payment-term profile never changes' using errcode = 'DKX03', detail = 'profile_fixed';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.payment_term_profiles_guard() from public, anon, authenticated;
create trigger payment_term_profiles_rules before update or delete on public.payment_term_profiles
  for each row execute function public.payment_term_profiles_guard();

alter table public.payment_term_profiles enable row level security;
revoke all on table public.payment_term_profiles from public, anon, authenticated;
grant select on table public.payment_term_profiles to authenticated;
create policy payment_term_profiles_select on public.payment_term_profiles for select to authenticated
  using (public.is_member_of(workspace_id));
create policy mcp_delegated_deny on public.payment_term_profiles as restrictive for all to authenticated
  using (not public.mcp_is_delegated()) with check (not public.mcp_is_delegated());

-- ── the references ─────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (a member's profile is as readable as their payment_terms)
alter table public.members add column if not exists payment_term_profile_id uuid references public.payment_term_profiles (id);
-- audience: all row readers (a supplier's profile is as readable as its payment_term_days)
alter table public.suppliers add column if not exists payment_term_profile_id uuid references public.payment_term_profiles (id);
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that both tables have a new column
alter function public.system_columns_stamp() cost 100;

-- restates 0781 (house_member_return_columns, its live definition at 1012): a returning member starts on the business's
-- default payment terms (rejoin is first time), so their own profile is reset with their own clause texts
CREATE OR REPLACE FUNCTION public.house_member_return_columns()
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select '{"kept": ["id", "workspace_id", "user_id", "joined_at", "member_number", "origin", "person_id",
                    "managed_identity", "managed_name", "claimed_at", "preferred_locale_override",
                    "customer_capacity", "vies_vat_id", "vies_status", "vies_consultation",
                    "vies_checked_at", "vies_detail", "einvoice_endpoint_id",
                    "einvoice_endpoint_scheme", "billing_subdivision",
                    "created_datetime", "modified_datetime", "company_id", "site_id",
                    "created_by_user", "modified_by_user"],
           "reset": ["status", "is_admin", "is_owner", "co_owner", "managed_access", "managed_by",
                     "plan_id", "subscription_pct", "overage_policy", "is_kiosk",
                     "max_active_reservations", "max_simultaneous_reservations",
                     "can_reserve_level", "payment_terms", "home_site_id",
                     "vat_treatment", "vat_exemption_reason", "payment_term_profile_id"]}'::jsonb
$function$;
revoke execute on function public.house_member_return_columns() from public, anon, authenticated;

-- ── the clauses printed today become the business's first profile ──────────────────────────────────────
insert into public.payment_term_profiles (workspace_id, code, built_in, sort_order, due_days, clauses, is_default)
select w.id, 'workspace_default', true, 10,
       least(greatest(coalesce((public.setting_value(w.id, 'dunning.first_after_days') #>> '{}')::int, 30), 0), 365),
       public.payment_terms_clean(w.invoice_legal),
       public.setting_origin(w.id, 'dunning.first_after_days') = 'workspace'
  from public.workspaces w
 where public.payment_terms_clean(w.invoice_legal) <> '{}'::jsonb
on conflict (workspace_id, code) do nothing;

-- ── the one rule of a due date, and the one reader ─────────────────────────────────────────────────────
-- the day a document of [p_day] falls due under [p_days] (and [p_end_of_month]): its date plus the days, then to the end of that month
create or replace function public.payment_term_due_on(p_day date, p_days int, p_end_of_month boolean)
returns date language sql immutable set search_path = '' as $fn$
  select case when p_end_of_month
              then (date_trunc('month', p_day + p_days) + make_interval(months => 1))::date - 1
              else p_day + p_days end;
$fn$;
revoke execute on function public.payment_term_due_on(date, int, boolean) from public, anon;
grant execute on function public.payment_term_due_on(date, int, boolean) to authenticated;

-- the profile [p_profile_id] of [p_workspace_id], or the business's default when [p_profile_id] is null; null when there is none
create or replace function public.payment_term_profile(p_workspace_id uuid, p_profile_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v public.payment_term_profiles;
begin
  if auth.uid() is not null and not public.is_member_of(p_workspace_id) then
    raise exception 'a payment-term profile belongs to its business' using errcode = 'DKX03', detail = 'profile_unknown';
  end if;
  if p_profile_id is null then
    select * into v from public.payment_term_profiles p where p.workspace_id = p_workspace_id and p.is_default;
  else
    select * into v from public.payment_term_profiles p where p.workspace_id = p_workspace_id and p.id = p_profile_id;
  end if;
  if v.id is null then
    return null;
  end if;
  return jsonb_build_object('id', v.id, 'code', v.code, 'label', v.label, 'built_in', v.built_in, 'is_default', v.is_default,
    'retired', v.retired_at is not null, 'due_days', v.due_days, 'end_of_month', v.end_of_month,
    'discount_percent', v.discount_percent, 'discount_days', v.discount_days, 'late_penalty_rate', v.late_penalty_rate,
    'recovery_indemnity_minor', v.recovery_indemnity_minor, 'clauses', v.clauses);
end;
$fn$;
revoke execute on function public.payment_term_profile(uuid, uuid) from public, anon;
grant execute on function public.payment_term_profile(uuid, uuid) to authenticated;

-- ── writing: one command creates or edits, one retires or brings back ───────────────────────────────────
create or replace function public.payment_term_profile_save_v1(p_workspace_id uuid, p_request_id uuid, p_profile jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_row public.payment_term_profiles;
  v_label text;
  v_order int;
  v_days int;
  v_eom boolean;
  v_pct numeric;
  v_pct_days int;
  v_rate numeric;
  v_indemnity int;
  v_default boolean;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'paymentTermProfiles', 'not allowed to maintain the payment terms', 'the payment-term profiles are off');
  if p_profile is null or jsonb_typeof(p_profile) <> 'object' then
    raise exception 'a payment-term profile is an object' using errcode = 'DKX03', detail = 'profile_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_profile::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'payment_term_profile_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_profile ->> 'id', '') is not null then
    select * into v_row from public.payment_term_profiles where id = (p_profile ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'payment_term_profile_unknown' using errcode = 'DKX03', detail = 'profile_unknown';
    end if;
  end if;
  begin
    v_label := case when p_profile ? 'label' then btrim(coalesce(p_profile ->> 'label', '')) else coalesce(v_row.label, '') end;
    v_order := coalesce((p_profile ->> 'sort_order')::int, v_row.sort_order, 1000);
    v_days := case when p_profile ? 'due_days' then (p_profile ->> 'due_days')::int else coalesce(v_row.due_days, 30) end;
    v_eom := case when p_profile ? 'end_of_month' then coalesce((p_profile ->> 'end_of_month')::boolean, false) else coalesce(v_row.end_of_month, false) end;
    v_pct := case when p_profile ? 'discount_percent' then nullif(p_profile ->> 'discount_percent', '')::numeric else v_row.discount_percent end;
    v_pct_days := case when p_profile ? 'discount_days' then nullif(p_profile ->> 'discount_days', '')::int else v_row.discount_days end;
    v_rate := case when p_profile ? 'late_penalty_rate' then nullif(p_profile ->> 'late_penalty_rate', '')::numeric else v_row.late_penalty_rate end;
    v_indemnity := case when p_profile ? 'recovery_indemnity_minor' then nullif(p_profile ->> 'recovery_indemnity_minor', '')::int else v_row.recovery_indemnity_minor end;
    v_default := case when p_profile ? 'is_default' then coalesce((p_profile ->> 'is_default')::boolean, false) else coalesce(v_row.is_default, false) end;
  exception when invalid_text_representation or numeric_value_out_of_range then
    raise exception 'a value of the payment-term profile is not a number' using errcode = 'DKX03', detail = 'profile_malformed';
  end;
  if char_length(v_label) > 80 then
    raise exception 'the name of a payment-term profile is at most 80 characters' using errcode = 'DKX03', detail = 'label_too_long';
  end if;
  if v_label = '' and not coalesce(v_row.built_in, false) then
    raise exception 'a payment-term profile has a name' using errcode = 'DKX03', detail = 'label_required';
  end if;
  if v_days is null or v_days not between 0 and 365 or v_pct_days is not null and v_pct_days not between 0 and 365 then
    raise exception 'a term is between 0 and 365 days' using errcode = 'DKX03', detail = 'days_invalid';
  end if;
  if (v_pct is null) <> (v_pct_days is null) or v_pct is not null and (v_pct <= 0 or v_pct >= 100) then
    raise exception 'a discount has a percent and its days, or neither' using errcode = 'DKX03', detail = 'discount_invalid';
  end if;
  if v_rate is not null and v_rate not between 0 and 100 or v_indemnity is not null and v_indemnity not between 0 and 100000000 then
    raise exception 'a penalty or an indemnity is not negative' using errcode = 'DKX03', detail = 'penalty_invalid';
  end if;
  if v_default and v_row.retired_at is not null then
    raise exception 'a retired profile is not the default' using errcode = 'DKX03', detail = 'default_retired';
  end if;
  if v_label <> '' and exists (
       select 1 from public.payment_term_profiles p
        where p.workspace_id = p_workspace_id and p.retired_at is null and lower(btrim(p.label)) = lower(v_label)
          and p.id is distinct from v_row.id) then
    raise exception 'another active payment-term profile has this name' using errcode = 'DKX03', detail = 'label_taken';
  end if;
  if v_default then
    update public.payment_term_profiles set is_default = false
     where workspace_id = p_workspace_id and is_default and id is distinct from v_row.id;
  end if;
  if v_row.id is null then
    insert into public.payment_term_profiles (workspace_id, code, label, sort_order, is_default, due_days, end_of_month,
                                              discount_percent, discount_days, late_penalty_rate, recovery_indemnity_minor)
    values (p_workspace_id, 'p_' || replace(left(gen_random_uuid()::text, 8), '-', ''), v_label, v_order, v_default, v_days, v_eom,
            v_pct, v_pct_days, v_rate, v_indemnity)
    returning * into v_row;
  else
    update public.payment_term_profiles
       set label = v_label, sort_order = v_order, is_default = v_default, due_days = v_days, end_of_month = v_eom,
           discount_percent = v_pct, discount_days = v_pct_days, late_penalty_rate = v_rate, recovery_indemnity_minor = v_indemnity
     where id = v_row.id returning * into v_row;
  end if;
  v_out := public.payment_term_profile(p_workspace_id, v_row.id) || jsonb_build_object('sort_order', v_row.sort_order);
  return public.request_finish(p_workspace_id, p_request_id, 'payment_term_profile_save', v_digest, v_out);
end;
$fn$;
revoke execute on function public.payment_term_profile_save_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.payment_term_profile_save_v1(uuid, uuid, jsonb) to authenticated;

create or replace function public.payment_term_profile_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_row public.payment_term_profiles;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'paymentTermProfiles', 'not allowed to maintain the payment terms', 'the payment-term profiles are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'payment_term_profile_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.payment_term_profiles where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'payment_term_profile_unknown' using errcode = 'DKX03', detail = 'profile_unknown';
  end if;
  if coalesce(p_retired, true) and v_row.is_default then
    raise exception 'the default profile is not retired' using errcode = 'DKX03', detail = 'default_retired';
  end if;
  -- bringing one back must not meet another active profile of the same name
  if not coalesce(p_retired, true) and v_row.retired_at is not null and btrim(v_row.label) <> '' and exists (
       select 1 from public.payment_term_profiles p
        where p.workspace_id = p_workspace_id and p.retired_at is null and lower(btrim(p.label)) = lower(btrim(v_row.label))) then
    raise exception 'another active payment-term profile has this name' using errcode = 'DKX03', detail = 'label_taken';
  end if;
  update public.payment_term_profiles
     set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end
   where id = v_row.id returning * into v_row;
  v_out := jsonb_build_object('id', v_row.id, 'code', v_row.code, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'payment_term_profile_retire', v_digest, v_out);
end;
$fn$;
revoke execute on function public.payment_term_profile_retire_v1(uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.payment_term_profile_retire_v1(uuid, uuid, uuid, boolean) to authenticated;

-- ── a member's own profile: asked for and decided as the clause texts are ──────────────────────────────
-- the same right (paymentTermsEdit), the same event type and the same validation as request_payment_terms_change (0154, 0259): one
-- pending change per member, whichever part it asks for.
create or replace function public.request_payment_term_profile_change(p_member_id uuid, p_profile_id uuid, p_reason text default '')
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_member public.members;
  v_actor public.members;
  v_after jsonb;
  v_before jsonb;
  v_id uuid;
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then
    raise exception 'member_unknown' using errcode = 'DKX03', detail = 'member_unknown';
  end if;
  -- who asks: an active member with paymentTermsEdit, where the profiles are on (DKN01 otherwise)
  perform public.command_actor(v_member.workspace_id, 'paymentTermsEdit', 'paymentTermProfiles',
    'payment conditions are changed by an authorised admin', 'the payment-term profiles are off');
  select * into v_actor from public.members where workspace_id = v_member.workspace_id and user_id = auth.uid() and status = 'active';
  if p_profile_id is not null then
    v_after := public.payment_term_profile(v_member.workspace_id, p_profile_id);
    if v_after is null or (v_after ->> 'retired')::boolean then
      raise exception 'payment_term_profile_unknown' using errcode = 'DKX03', detail = 'profile_unknown';
    end if;
  end if;
  v_before := case when v_member.payment_term_profile_id is null then null
                   else public.payment_term_profile(v_member.workspace_id, v_member.payment_term_profile_id) end;
  update public.events set status = 'expired' where type = 'payment_terms_change' and status = 'pending' and subject_member_id = p_member_id;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_member.workspace_id, 'payment_terms_change', 'submitted', v_actor.id, p_member_id,
          jsonb_build_object('member_id', p_member_id, 'part', 'profile',
            'profile_before', v_before ->> 'id', 'profile_before_label', coalesce(nullif(v_before ->> 'label', ''), v_before ->> 'code'),
            'profile_after', p_profile_id, 'profile_after_label', coalesce(nullif(v_after ->> 'label', ''), v_after ->> 'code'),
            'inherit', p_profile_id is null, 'reason', left(coalesce(p_reason, ''), 300)), 'pending')
  returning id into v_id;
  return v_id;
end;
$fn$;
revoke execute on function public.request_payment_term_profile_change(uuid, uuid, text) from public, anon;
grant execute on function public.request_payment_term_profile_change(uuid, uuid, text) to authenticated;

-- restates 0154 (the live definition): a confirmed change of the profile part writes the member's profile; of the clause part, the
-- clause texts as before
create or replace function public.apply_payment_terms_decision()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.status = old.status then return new; end if;
  if new.type = 'payment_terms_change' and new.status = 'confirmed' then
    if new.payload ->> 'part' = 'profile' then
      update public.members
         set payment_term_profile_id = (select p.id from public.payment_term_profiles p
                                          where p.id = nullif(new.payload ->> 'profile_after', '')::uuid
                                            and p.workspace_id = new.workspace_id and p.retired_at is null)
       where id = (new.payload ->> 'member_id')::uuid;
    else
      update public.members
         set payment_terms = case when public.payment_terms_clean(new.payload->'after') = '{}'::jsonb then null else public.payment_terms_clean(new.payload->'after') end
       where id = (new.payload->>'member_id')::uuid;
    end if;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.apply_payment_terms_decision() from public, anon, authenticated;

-- ── the invoice falls due after its profile ────────────────────────────────────────────────────────────
-- restates 0820 (the live definition): after the standalone invoice's confirmed date, the member's profile, else the business's
-- default, gives the days where the feature is on; else the dunning days as before
create or replace function public.invoice_maturity_freeze()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_tz text;
  v_days int;
  v_member_profile uuid;
  v_profile public.payment_term_profiles;
  v_due date;
begin
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz
    from public.workspaces w where w.id = new.workspace_id;
  if new.source = 'standalone' and new.due_on is not null then
    insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
    values (new.workspace_id, new.id, new.due_on, 'document_term',
            greatest(new.due_on - (new.issued_at at time zone v_tz)::date, 0),
            'the due date confirmed on the standalone invoice draft');
    return new;
  end if;
  if public.feature_effective(new.workspace_id, 'paymentTermProfiles') then
    select m.payment_term_profile_id into v_member_profile from public.members m where m.id = new.member_id;
    select p.* into v_profile
      from public.payment_term_profiles p
     where p.workspace_id = new.workspace_id
       and (p.id = v_member_profile or v_member_profile is null and p.is_default);
    if v_profile.id is not null then
      v_due := public.payment_term_due_on((new.issued_at at time zone v_tz)::date, v_profile.due_days, v_profile.end_of_month);
      insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
      values (new.workspace_id, new.id, v_due, 'document_term', v_due - (new.issued_at at time zone v_tz)::date,
              format('the payment-term profile %s in force at issue', coalesce(nullif(v_profile.label, ''), v_profile.code)));
      return new;
    end if;
  end if;
  v_days := least(greatest((public.setting_value(new.workspace_id, 'dunning.first_after_days') #>> '{}')::int, 0), 365);
  if public.setting_origin(new.workspace_id, 'dunning.first_after_days') = 'workspace' then
    insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
    values (new.workspace_id, new.id,
            (new.issued_at at time zone v_tz)::date + v_days, 'document_term', v_days,
            format('the workspace payment term of %s days in force at issue', v_days));
  else
    insert into public.invoice_maturities (workspace_id, invoice_id, due_on, basis, terms_days, evidence)
    values (new.workspace_id, new.id,
            (new.issued_at at time zone v_tz)::date + v_days, 'default_term', v_days,
            format('no payment term configured; the default of %s days needs review', v_days));
  end if;
  return new;
end $fn$;
revoke execute on function public.invoice_maturity_freeze() from public, anon, authenticated;

-- ── the supplier's profile, and the export ─────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_once(p_def text, p_old text, p_new text, p_what text)
returns text
language plpgsql
as $f$
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then
    raise exception '1013: % is not found exactly once', p_what using errcode = 'P0001';
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;
revoke execute on function pg_temp.anchor_once(text, text, text, text) from public;

-- save_supplier_terms_v1 (1003): the terms name the supplier's profile, an active one of the business, or none
do $patch$
declare
  v_def text := pg_get_functiondef('public.save_supplier_terms_v1(uuid,uuid,uuid,jsonb)'::regprocedure);
begin
  if position('payment_term_profile_id' in v_def) = 0 then
    v_def := pg_temp.anchor_once(v_def, E'  v_lead int;\n',
      E'  v_lead int;\n  v_profile uuid;\n', 'the declarations');
    v_def := pg_temp.anchor_once(v_def,
      E'  if v_currency is not null and v_currency !~ ',
      E'  v_profile := case when p_terms ? ''payment_term_profile_id'' then nullif(p_terms ->> ''payment_term_profile_id'', '''')::uuid else v_row.payment_term_profile_id end;\n'
      || E'  if v_profile is distinct from v_row.payment_term_profile_id and v_profile is not null and not exists (\n'
      || E'       select 1 from public.payment_term_profiles p\n'
      || E'        where p.id = v_profile and p.workspace_id = p_workspace_id and p.retired_at is null) then\n'
      || E'    raise exception ''payment_term_profile_unknown'' using errcode = ''DKX03'', detail = ''profile_unknown'';\n'
      || E'  end if;\n'
      || E'  if v_currency is not null and v_currency !~ ', 'the checks');
    v_def := pg_temp.anchor_once(v_def,
      E'order_lead_days = v_lead where id = v_row.id;',
      E'order_lead_days = v_lead, payment_term_profile_id = v_profile where id = v_row.id;', 'the update');
    v_def := pg_temp.anchor_once(v_def,
      E'''order_lead_days'', v_lead);',
      E'''order_lead_days'', v_lead, ''payment_term_profile_id'', v_profile);', 'the answer');
    execute v_def;
  end if;
end
$patch$;

-- restates 1003 (export_workspace_records, its live definition at 1012): the profiles join the business's export
CREATE OR REPLACE FUNCTION public.export_workspace_records(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tables text[] := array[
    -- configuration, readable (the XML stays the re-importable copy)
    'sites', 'fee_bands', 'packages', 'credit_products', 'vat_rates',
    'accessories', 'seat_accessories', 'closure_days', 'validation_policies',
    'workspace_roles', 'workspace_role_members', 'workspace_field_definitions',
    'workspace_field_values', 'number_sequences', 'charging_stations',
    'plan_images', 'setting_values',
    -- member accounts
    'member_credits', 'member_credit_uses', 'price_negotiations',
    'quota_extensions', 'usage_records', 'invoice_matches', 'invoice_reminders',
    'invoice_dunning_holds', 'tax_exemption_certificates',
    -- purchases, premises, assets, books
    'suppliers', 'purchase_documents', 'purchase_lines', 'purchase_obligations',
    'outgoing_payments', 'expense_schedules', 'expense_occurrences',
    'expense_repartitions', 'premises_leases', 'lease_terms',
    'lease_settlements', 'room_rentals', 'room_rental_fees', 'workspace_assets',
    'asset_valuation_batches', 'asset_valuation_rows', 'book_profiles',
    'book_accounts', 'book_mappings', 'book_periods', 'vat_declarations',
    'einvoice_inbox',
    -- people the space is accountable to
    'guest_participations', 'rights_requests',
    -- #3307 the orders to the suppliers
    'purchase_orders', 'purchase_order_lines', 'purchase_order_sends',
    'purchase_order_receipts', 'purchase_order_receipt_lines',
    -- #3308 the passes the space sells and the passes it sold
    'guest_pass_offers', 'guest_passes',
    -- #3824 the goods ledger
    'item_units', 'item_codes', 'stock_locations', 'stock_lots', 'stock_movements',
    'stock_balances',
    -- #4362 the tags bound to items, places and pieces, and the named pieces
    'stock_tags', 'stock_tagged_units', 'stock_movement_units',
    'stock_handling_units', 'stock_handling_unit_lines', 'stock_handling_unit_pieces', 'stock_movement_handling_units',
    'stock_repacks', 'stock_repack_lines',
    -- #4184 the counter's receipts, their lines and their tenders
    'counter_receipts', 'counter_receipt_lines', 'counter_tenders', 'counter_refunds',
    -- #4367 the tills, their sessions, the cash entries and the day closes
    'counter_tills', 'counter_till_sessions', 'counter_cash_entries', 'counter_day_closes',
    -- #4373 the sales a till made offline, as the server received them
    'counter_offline_sales',
    -- #4164 the billing identity of each customer the business invoices
    'billing_parties',
    -- #4166 the customer quotes, their revisions, the decisions the issuer recorded and
    -- the conversions into invoices
    'customer_quotes', 'customer_quote_revisions', 'customer_quote_decisions',
    'customer_quote_conversions',
    -- #4169 the variants and the supplier's article
    'item_dimensions', 'item_dimension_values', 'item_variants', 'item_variant_values',
    'supplier_item_mappings',
    -- #4171 what was put away from a delivery
    'stock_receipt_allocations',
    -- #4170 the transfers between sites and what each loaded
    'stock_transfers', 'stock_transfer_lines',
    -- #4294 the reorder points
    'stock_reorder_points', 'item_groups', 'item_group_history',
    -- #4172 the returns, and what each line reversed
    'stock_returns', 'stock_reversals',
    -- #4172 the counts and their decisions
    'stock_counts',
    -- #4295 the plans, the tasks and their lines
    'stock_count_plans', 'stock_count_tasks', 'stock_count_task_lines',
    -- #4178 the engagements of the services ordered, their steps and the invoice
    -- lines that billed a direct commitment
    'service_fulfilments', 'service_fulfilment_transitions', 'service_fulfilment_invoice_links',
    -- #4436 the track IDs frozen on the goods lines of an issued invoice
    'invoice_line_tracks',
    -- #4442 the units of measure of the business and their conversions
    'workspace_units', 'unit_conversions', 'expense_categories', 'supplier_contact_roles', 'supplier_contacts', 'payment_term_profiles',
    -- #4476 the copies printed of a counter receipt
    'counter_receipt_copies'];
  v_left_out text[] := public.system_column_names() || array['workspace_id', 'source_xml'];
  v_table text;
  v_columns text[];
  v_rows jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only someone who may export this workspace''s data reads its records'
      using errcode = 'DKN01';
  end if;
  foreach v_table in array v_tables loop
    -- the sessions, their entries and the day closes carry the expected cash and the differences: the finances' to export
    if v_table in ('counter_till_sessions', 'counter_cash_entries', 'counter_day_closes', 'counter_offline_sales', 'invoice_line_tracks') and not public.has_permission(p_workspace_id, 'viewFinances') then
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
  return v_out;
end;
$function$;
revoke execute on function public.export_workspace_records(uuid) from public, anon;

-- ── the builtin association template writes the feature flags: it names every feature of the tree, paymentTermProfiles (#4522) among them (dart run tool/build_builtin_templates.dart) ──
-- restates 1010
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceFulfilment":false,"services":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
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

-- ── the setup levels name paymentTermProfiles (dart run tool/build_setup_steps.dart, #2923) ──
-- restates 1010
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1013);
