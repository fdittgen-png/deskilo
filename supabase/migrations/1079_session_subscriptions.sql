-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three new tables; four commands; the activation on settlement keeps a billed month's own dates; no row changes)
--
-- #3633 (v3, studio S4.B3) -- the explicit monthly studio subscription: the studio's own finite monthly producer, never a
-- general recurring-invoice engine, never derived from a member row, a community status or a default percentage.
--   * session_subscriptions: one opt-in -- a person (members.id: a customer without an account holds one too, outside the
--     community's counts and its plans), a membership product as it was, from a start date to an optional end, active,
--     paused or cancelled from a date; who opened it (its invoices are issued in their name) and, opened on credit, who
--     decided and why.
--   * session_subscription_periods: one billed month (YYYY-MM) of one subscription -- its standalone invoice of #4165 and
--     the entitlement it gives for that month (from its first day to its last, the product's quota). One per subscription
--     and month: a retry, an overlap or a second run never bills a month twice. The entitlement waits for the invoice to be
--     settled (1075's rule), or is active at once when the subscription was opened on credit.
--   * session_subscription_open_v1 (whoever issues invoices; on credit also whoever manages the billing, with a reason).
--   * session_subscription_change_v1: pause, resume or cancel from a date (from today on), at the revision the person saw;
--     a stale revision is refused; the same request answers the same dated outcome. A pause or a cancel bills no month that
--     starts on or after its date; the months billed, their invoices and the sessions delivered stay as they are.
--   * session_subscriptions_bill_due(workspace): bills, for every active subscription, the month it is in and the coming
--     month once the business's advance window opens (its billing rule subscription_advance_days, its own calendar).
--     The community's billing sweep is not touched and does not see a studio subscription.
-- Refusals: DKO07 a subscription refused (the detail names why); DKO08 a change at a revision that moved; DKN01.

-- ── the subscriptions, their billed months and their changes ──────────────────────────────────────────
create table public.session_subscriptions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  product_id uuid not null,
  -- the product as it was opened: kind, name, quota_period, quota, category_ids, revision, price_minor, currency
  product jsonb not null check (jsonb_typeof(product) = 'object'),
  start_date date not null,
  end_date date,
  state text not null default 'active' check (state in ('active', 'paused', 'cancelled')),
  state_from date,
  opened_by_member_id uuid not null,
  credit_by_member_id uuid,
  credit_reason text check (char_length(credit_reason) <= 200),
  request_id uuid not null,
  revision int not null default 1,
  check (end_date is null or end_date >= start_date),
  check ((state = 'active') = (state_from is null)),
  check ((credit_by_member_id is null) = (credit_reason is null)),
  unique (workspace_id, id),
  unique (workspace_id, request_id),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id),
  foreign key (workspace_id, product_id) references public.session_entitlement_products (workspace_id, id),
  foreign key (workspace_id, opened_by_member_id) references public.members (workspace_id, id),
  foreign key (workspace_id, credit_by_member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('session_subscriptions');

create table public.session_subscription_periods (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  subscription_id uuid not null,
  period text not null check (period ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
  invoice_id uuid not null,
  entitlement_id uuid not null,
  unique (workspace_id, id),
  unique (subscription_id, period),
  foreign key (workspace_id, subscription_id) references public.session_subscriptions (workspace_id, id),
  foreign key (workspace_id, invoice_id) references public.invoices (workspace_id, id),
  foreign key (workspace_id, entitlement_id) references public.session_entitlements (workspace_id, id)
);
select public.ensure_system_columns('session_subscription_periods');

create table public.session_subscription_changes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  subscription_id uuid not null,
  request_id uuid not null,
  action text not null check (action in ('pause', 'resume', 'cancel')),
  effective_from date not null,
  changed_by_member_id uuid,
  unique (workspace_id, id),
  unique (workspace_id, request_id),
  foreign key (workspace_id, subscription_id) references public.session_subscriptions (workspace_id, id),
  foreign key (workspace_id, changed_by_member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('session_subscription_changes');

create trigger session_subscriptions_rules before insert or update or delete on public.session_subscriptions
  for each row execute function public.session_entitlement_rules();
create trigger session_subscription_periods_rules before insert or update or delete on public.session_subscription_periods
  for each row execute function public.session_entitlement_rules();
create trigger session_subscription_changes_rules before insert or update or delete on public.session_subscription_changes
  for each row execute function public.session_entitlement_rules();
select public.ensure_table_guards('public.session_subscriptions', array['manageServices'], null);
select public.ensure_table_guards('public.session_subscription_periods', array['manageServices'], null);
select public.ensure_table_guards('public.session_subscription_changes', array['manageServices'], null);
-- a person reads their own subscription, its billed months and its changes
create policy session_subscriptions_own on public.session_subscriptions for select to authenticated
  using (member_id in (select m.id from public.members m where m.user_id = (select auth.uid())));
create policy session_subscription_periods_own on public.session_subscription_periods for select to authenticated
  using (subscription_id in (select s.id from public.session_subscriptions s join public.members m on m.workspace_id = s.workspace_id
                              and m.id = s.member_id where m.user_id = (select auth.uid())));
create policy session_subscription_changes_own on public.session_subscription_changes for select to authenticated
  using (subscription_id in (select s.id from public.session_subscriptions s join public.members m on m.workspace_id = s.workspace_id
                              and m.id = s.member_id where m.user_id = (select auth.uid())));

-- ── a settled month keeps its own dates ───────────────────────────────────────────────────────────────
-- restates 1075
create or replace function public.session_entitlements_follow_settlement(p_workspace_id uuid, p_invoice_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_today date;
begin
  if p_invoice_id is null
     or not exists (select 1 from public.session_entitlements e where e.source_invoice_id = p_invoice_id)
     or not public.feature_effective(p_workspace_id, 'sessionPasses') then
    return;
  end if;
  if exists (select 1 from public.invoice_matches m join public.invoices i on i.id = m.invoice_id
              where m.invoice_id = p_invoice_id and m.status = 'confirmed'
                and (m.paid_cents >= i.total_cents or m.writeoff_at is not null)) then
    v_today := public.workspace_today(p_workspace_id);
    -- #3633 S4.B3: a billed month keeps its month; a pass is valid from its activation for its days
    update public.session_entitlements e
       set state = 'active',
           valid_from = case when e.product ->> 'validity_days' is null then e.valid_from else v_today end,
           valid_until = case when e.product ->> 'validity_days' is null then e.valid_until
                              else v_today + (e.product ->> 'validity_days')::int - 1 end,
           revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'pending';
  else
    update public.session_entitlements e
       set state = 'pending', revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'active' and e.credit_by_member_id is null
       and not exists (select 1 from public.session_entitlement_uses u where u.entitlement_id = e.id and u.state = 'used');
  end if;
end;
$fn$;
revoke execute on function public.session_entitlements_follow_settlement(uuid, uuid) from public, anon, authenticated;

-- ── billing one month ─────────────────────────────────────────────────────────────────────────────────
-- The month [p_period] of [p_sub]: its standalone invoice (issued in the name of who opened the subscription) and its
-- entitlement; nothing when the month is billed already.
create or replace function public.session_subscription_bill(p_sub public.session_subscriptions, p_period text)
returns boolean language plpgsql security definer set search_path = public as $fn$
declare
  v_start date := to_date(p_period || '-01', 'YYYY-MM-DD');
  v_end date := (to_date(p_period || '-01', 'YYYY-MM-DD') + interval '1 month' - interval '1 day')::date;
  v_actor public.members;
  v_draft public.standalone_invoice_drafts;
  v_digits int;
  v_line_id uuid := gen_random_uuid();
  v_invoice uuid;
  v_e uuid;
begin
  if exists (select 1 from public.session_subscription_periods p where p.subscription_id = p_sub.id and p.period = p_period) then
    return false;
  end if;
  select * into v_actor from public.members m where m.workspace_id = p_sub.workspace_id and m.id = p_sub.opened_by_member_id;
  v_digits := public.currency_minor_digits(p_sub.product ->> 'currency');
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
  values (p_sub.workspace_id, p_sub.member_id, v_start, greatest(v_start, public.workspace_today(p_sub.workspace_id)),
          jsonb_build_array(jsonb_build_object(
    'line_id', v_line_id, 'description', (p_sub.product ->> 'name') || ' ' || p_period, 'quantity', '1',
    'unit_price', trim_scale((p_sub.product ->> 'price_minor')::numeric / power(10::numeric, v_digits))::text,
    'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'month', 'label', 'mo', 'un_ece_code', 'MON'))))
  returning * into v_draft;
  v_invoice := public.standalone_invoice_issue_core(p_sub.workspace_id, v_actor, v_draft);
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, source_line_id, source_invoice_id, credit_by_member_id, credit_reason)
  values (p_sub.workspace_id, p_sub.member_id, p_sub.product_id, p_sub.product - 'price_minor' - 'currency', null, v_start,
          v_end, case when p_sub.credit_by_member_id is null then 'pending' else 'active' end, 'sale',
          (select (i.lines -> 0 -> 'commercial' ->> 'line_id')::uuid from public.invoices i where i.id = v_invoice), v_invoice,
          p_sub.credit_by_member_id, p_sub.credit_reason)
  returning id into v_e;
  insert into public.session_subscription_periods (workspace_id, subscription_id, period, invoice_id, entitlement_id)
  values (p_sub.workspace_id, p_sub.id, p_period, v_invoice, v_e);
  return true;
end;
$fn$;
revoke execute on function public.session_subscription_bill(public.session_subscriptions, text) from public, anon, authenticated;

-- The months due of every active subscription of [p_workspace_id]: the month it is in, and the coming month once the
-- advance window opens; a month starting on or after a pause or a cancel, or after the end, is not billed. Answers how
-- many months it billed.
create or replace function public.session_subscriptions_bill_due(p_workspace_id uuid)
returns int language plpgsql security definer set search_path = public as $fn$
declare
  v_today date;
  v_next date;
  v_advance int;
  s public.session_subscriptions;
  v_period date;
  v_count int := 0;
begin
  if auth.uid() is not null and not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'the subscriptions are billed by whoever issues invoices');
  end if;
  if not public.feature_effective(p_workspace_id, 'sessionPasses') then
    return 0;
  end if;
  v_today := public.workspace_today(p_workspace_id);
  v_next := date_trunc('month', v_today + interval '1 month')::date;
  v_advance := least(greatest(coalesce((select (w.billing_rules ->> 'subscription_advance_days')::int
                                           from public.workspaces w where w.id = p_workspace_id), 3), 0), 28);
  for s in select * from public.session_subscriptions x where x.workspace_id = p_workspace_id and x.start_date <= v_next
            order by x.id for update loop
    for v_period in select unnest(array[date_trunc('month', v_today)::date] ||
                                  case when v_today >= v_next - v_advance then array[v_next] else '{}'::date[] end) loop
      continue when (v_period + interval '1 month' - interval '1 day')::date < s.start_date;
      continue when s.end_date is not null and v_period > s.end_date;
      continue when s.state <> 'active' and s.state_from <= v_period;
      if public.session_subscription_bill(s, to_char(v_period, 'YYYY-MM')) then
        v_count := v_count + 1;
      end if;
    end loop;
  end loop;
  return v_count;
end;
$fn$;
revoke execute on function public.session_subscriptions_bill_due(uuid) from public, anon;
grant execute on function public.session_subscriptions_bill_due(uuid) to authenticated;

-- ── opening one ───────────────────────────────────────────────────────────────────────────────────────
create or replace function public.session_subscription_open_v1(p_workspace_id uuid, p_request_id uuid, p_holder uuid,
                                                               p_product_id uuid, p_start date, p_policy text, p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_s public.session_subscriptions;
  v_p public.session_entitlement_products;
  v_me uuid;
  v_policy text := coalesce(nullif(p_policy, ''), 'settled');
begin
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'a subscription is opened by whoever issues invoices');
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) > 200 then
    perform public.refuse('DKO07', '{"reason": "reason_too_long"}'::jsonb, 'a reason is at most 200 characters');
  end if;
  if p_request_id is null or p_start is null or v_policy not in ('settled', 'credit') then
    perform public.refuse('DKO07', '{"reason": "subscription_shape"}'::jsonb, 'a subscription names its request, its start and its policy');
  end if;
  select * into v_s from public.session_subscriptions s where s.workspace_id = p_workspace_id and s.request_id = p_request_id;
  if v_s.id is not null then
    return jsonb_build_object('subscription_id', v_s.id, 'state', v_s.state, 'replayed', true);
  end if;
  v_p := public.session_entitlement_product_for_sale(p_workspace_id, p_product_id, p_holder);
  if v_p.kind <> 'membership' then
    perform public.refuse('DKO07', '{"reason": "not_a_membership"}'::jsonb, 'a monthly subscription is of a membership');
  end if;
  if p_start < public.workspace_today(p_workspace_id) then
    perform public.refuse('DKO07', '{"reason": "in_the_past"}'::jsonb, 'a subscription starts today or later');
  end if;
  if v_policy = 'credit' and not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKN01', null, 'a subscription on credit is decided by whoever manages the billing');
  end if;
  if v_policy = 'credit' and btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKO07', '{"reason": "credit_reason"}'::jsonb, 'a subscription on credit says why');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  insert into public.session_subscriptions (workspace_id, member_id, product_id, product, start_date, opened_by_member_id,
                                            credit_by_member_id, credit_reason, request_id)
  values (p_workspace_id, p_holder, v_p.id,
          public.session_entitlement_snapshot(v_p) || jsonb_build_object('price_minor', v_p.price_minor, 'currency', v_p.currency),
          p_start, v_me, case when v_policy = 'credit' then v_me end,
          case when v_policy = 'credit' then btrim(p_reason) end, p_request_id)
  returning * into v_s;
  return jsonb_build_object('subscription_id', v_s.id, 'state', v_s.state, 'replayed', false);
end;
$fn$;
revoke execute on function public.session_subscription_open_v1(uuid, uuid, uuid, uuid, date, text, text) from public, anon;
grant execute on function public.session_subscription_open_v1(uuid, uuid, uuid, uuid, date, text, text) to authenticated;

-- ── pausing, resuming, cancelling ─────────────────────────────────────────────────────────────────────
create or replace function public.session_subscription_change_v1(p_workspace_id uuid, p_request_id uuid, p_subscription_id uuid,
                                                                 p_expected_revision int, p_action text, p_from date)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_c public.session_subscription_changes;
  v_s public.session_subscriptions;
  v_me uuid;
begin
  if not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'a subscription is changed by whoever issues invoices');
  end if;
  select * into v_c from public.session_subscription_changes c where c.workspace_id = p_workspace_id and c.request_id = p_request_id;
  if v_c.id is not null then
    select * into v_s from public.session_subscriptions s where s.id = v_c.subscription_id;
    return jsonb_build_object('state', v_s.state, 'from', v_c.effective_from, 'revision', v_s.revision, 'replayed', true);
  end if;
  if p_request_id is null or coalesce(p_action, '') not in ('pause', 'resume', 'cancel') or p_from is null then
    perform public.refuse('DKO07', '{"reason": "change_shape"}'::jsonb, 'a change names its request, its action and its date');
  end if;
  if p_from < public.workspace_today(p_workspace_id) then
    perform public.refuse('DKO07', '{"reason": "in_the_past"}'::jsonb, 'a change takes effect today or later');
  end if;
  select * into v_s from public.session_subscriptions s where s.workspace_id = p_workspace_id and s.id = p_subscription_id for update;
  if v_s.id is null then
    perform public.refuse('DKO07', '{"reason": "subscription_unknown"}'::jsonb, 'no such subscription');
  end if;
  if v_s.revision is distinct from p_expected_revision then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'revision', 'revision', v_s.revision), 'the subscription moved');
  end if;
  if v_s.state = 'cancelled' or (p_action = 'resume') = (v_s.state = 'active') then
    perform public.refuse('DKO07', jsonb_build_object('reason', 'not_now', 'state', v_s.state), 'the subscription is not in a state for this');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  update public.session_subscriptions
     set state = case p_action when 'pause' then 'paused' when 'cancel' then 'cancelled' else 'active' end,
         state_from = case when p_action = 'resume' then null else p_from end,
         end_date = case when p_action = 'cancel' then greatest(p_from - 1, start_date) else end_date end,
         revision = revision + 1
   where id = v_s.id
  returning * into v_s;
  insert into public.session_subscription_changes (workspace_id, subscription_id, request_id, action, effective_from, changed_by_member_id)
  values (p_workspace_id, v_s.id, p_request_id, p_action, p_from, v_me);
  return jsonb_build_object('state', v_s.state, 'from', p_from, 'revision', v_s.revision, 'replayed', false);
end;
$fn$;
revoke execute on function public.session_subscription_change_v1(uuid, uuid, uuid, int, text, date) from public, anon;
grant execute on function public.session_subscription_change_v1(uuid, uuid, uuid, int, text, date) to authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_subscriptions', 'manageServices'),
('session_subscription_periods', 'manageServices'),
('session_subscription_changes', 'manageServices');
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1079);
