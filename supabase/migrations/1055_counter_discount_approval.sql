-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #4575 -- a till line's discount above the business's limit (counter.max_discount_percent), approved at the till: by
-- the cashier when they hold the new right approveCounterDiscounts, or by a supervisor who holds it, with their PIN, for
-- this receipt, this item and at most this percent. The line keeps who approved it and when.
--
--   approveCounterDiscounts         a new right, an admin default: role_permission_catalog, has_permission_raw and
--                                   member_permission_raw restated from their live definitions with it added; the
--                                   template field rows of the role lists.
--   counter_discount_approvals      each approval asked at the till: the receipt at its revision, the item, the percent,
--                                   the quantity the sale held of it, the supervisor and who asked; a wrong PIN is a row
--                                   too, counted for the lockout per person across their businesses
--                                   (security.badge_lockout_failures / _minutes, grown as the badge's: x2 an hour, x3 a day).
--   counter_discount_approvers_v1   the members a cashier may ask: active, holding the right.
--   counter_discount_approve_v1     the supervisor's PIN checked (the account badge PIN) for an open draft at the revision
--                                   the till holds; refused in words: not_allowed, wrong_pin, locked.
--   counter_line_prices             restated from its live definition (1053): above the limit, the cashier's own right or an
--                                   approval of this receipt, item and a percent at least the line's; stamped on the line.
--   counter_receipt_draft_v1        restated from its live body (0894 + 0908 + 0965): the receipt it drafts is named to
--                                   the transaction before its lines are priced.

-- ── approveCounterDiscounts ──────────────────────────────────────────────────
-- restates 0964: its live definition, approveCounterDiscounts appended, nothing else changed
CREATE OR REPLACE FUNCTION public.role_permission_catalog()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select array[
    'manageRoles','manageMembers','manageValidation','workspaceSettings',
    'issueInvoices','viewFinances','manageDocuments','manageServices',
    'approveExpenses','viewNegotiations','manageNegotiations','paymentTermsEdit',
    'manageSites','manageBilling','manageReservations','operateKiosk','exportData',
    'designDocuments','viewPersonalData','manageIntegrations','manageConfiguration',
    'deployToProd','deployToDev','accessProd','viewAnalytics',
    'useMessages','makeReservations','viewCalendar','viewDirectory',
    'viewMyMoney','viewDocuments','managePurchases','recordOutgoingPayments',
    'manageLease','managePrivacy','viewStock','manageStock','approveStockAdjustments',
    'manageBillingCustomers','countStock','configureTill', 'overrideTillPrice', 'approveCounterDiscounts'];
$function$;

-- approveCounterDiscounts is an admin default: both readers of the admin defaults, restated from their live definitions
-- (0964) with it added, nothing else
-- restates 0964: its live definition, approveCounterDiscounts added to the admin defaults, nothing else
CREATE OR REPLACE FUNCTION public.has_permission_raw(ws uuid, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.members m join public.workspaces w on w.id = ws
     where m.workspace_id = ws and m.user_id = auth.uid() and m.status = 'active'
       and public.feature_effective_in(w.feature_flags, 'customRoles')
       and perm = any(public.member_custom_permissions(m.id)))
  or exists (
    select 1 from public.members m join public.workspaces w on w.id = ws
    where m.workspace_id = ws and m.user_id = auth.uid() and m.status = 'active'
      and ( m.is_owner
        or (m.co_owner = 'active' and (case when w.role_permissions ? 'co_owner' then w.role_permissions->'co_owner' ? perm else true end))
        or (m.is_admin and (
             (case when w.role_permissions ? 'admin' then w.role_permissions->'admin' ? perm
                   else perm in ('manageMembers','manageDocuments','manageServices','approveExpenses',
                                 'viewFinances','viewNegotiations','manageNegotiations','paymentTermsEdit',
                                 'manageSites','manageReservations','operateKiosk','exportData','viewPersonalData',
                                 'deployToDev','accessProd','viewAnalytics','configureTill', 'overrideTillPrice', 'approveCounterDiscounts') end)
             or (perm = 'issueInvoices' and public.feature_effective_in(w.feature_flags, 'adminInvoicing'))))
        or (not m.is_admin and not m.is_owner and m.co_owner <> 'active' and w.role_permissions ? 'member' and w.role_permissions->'member' ? perm)));
$function$;

-- restates 0964: its live definition, approveCounterDiscounts added to the admin defaults, nothing else
CREATE OR REPLACE FUNCTION public.member_permission_raw(p_member_id uuid, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.members m join public.workspaces w on w.id = m.workspace_id
     where m.id = p_member_id and m.status = 'active'
       and public.feature_effective_in(w.feature_flags, 'customRoles')
       and perm = any(public.member_custom_permissions(m.id)))
  or exists (
    select 1 from public.members m join public.workspaces w on w.id = m.workspace_id
    where m.id = p_member_id and m.status = 'active'
      and ( m.is_owner
        or (m.co_owner = 'active' and (case when w.role_permissions ? 'co_owner' then w.role_permissions->'co_owner' ? perm else true end))
        or (m.is_admin and (
             (case when w.role_permissions ? 'admin' then w.role_permissions->'admin' ? perm
                   else perm in ('manageMembers','manageDocuments','manageServices','approveExpenses',
                                 'viewFinances','viewNegotiations','manageNegotiations','paymentTermsEdit',
                                 'manageSites','manageReservations','operateKiosk','exportData','viewPersonalData',
                                 'deployToDev','accessProd','viewAnalytics','configureTill', 'overrideTillPrice', 'approveCounterDiscounts') end)
             or (perm = 'issueInvoices' and public.feature_effective_in(w.feature_flags, 'adminInvoicing'))))
        or (not m.is_admin and not m.is_owner and m.co_owner <> 'active' and w.role_permissions ? 'member' and w.role_permissions->'member' ? perm)));
$function$;
-- the restated functions keep the posture they had
revoke execute on function public.role_permission_catalog() from public, anon;
revoke execute on function public.has_permission_raw(uuid, text) from public, anon;
revoke execute on function public.member_permission_raw(uuid, text) from public, anon;

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.workspace_roles[].permissions', '{"entity":"workspace_roles","type":"list","portability":"literal","absent":"inherit","key":"key","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts"],"process":"workspaceAccess"}'),
('workspace.role_permissions.admin', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts"],"process":"workspaceAccess"}'),
('workspace.role_permissions.co_owner', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts"],"process":"workspaceAccess"}'),
('workspace.role_permissions.member', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts"],"process":"workspaceAccess"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- ── the approvals ────────────────────────────────────────────────────────────
create table public.counter_discount_approvals (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  receipt_id uuid not null references public.counter_receipts(id) on delete cascade,
  receipt_revision int not null,
  item_id uuid not null references public.services(id) on delete cascade,
  discount_percent numeric(5,2) not null check (discount_percent > 0 and discount_percent <= 100),
  quantity numeric not null check (quantity > 0),
  approver_member_id uuid not null references public.members(id) on delete cascade,
  asked_by_member_id uuid not null references public.members(id) on delete cascade,
  outcome text not null check (outcome in ('approved', 'wrong_pin')),
  decided_at timestamptz not null default now()
);
select public.ensure_system_columns('counter_discount_approvals');
create index counter_discount_approvals_receipt on public.counter_discount_approvals (receipt_id);
create index counter_discount_approvals_pin on public.counter_discount_approvals (approver_member_id, decided_at desc)
  where outcome = 'wrong_pin';

-- who approved which discount is the finances' to read; the till writes only through counter_discount_approve_v1
select public.ensure_table_guards('public.counter_discount_approvals', array['viewFinances']);

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('counter_discount_approvals', 'viewFinances');
-- END EXPORT TABLE ROWS

-- ── whom to ask ──────────────────────────────────────────────────────────────
create or replace function public.counter_discount_approvers_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.counter_actor(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('member_id', m.id, 'name', public.profile_full_name(p)) order by public.profile_full_name(p), m.id)
      from public.members m join public.profiles p on p.id = m.user_id
     where m.workspace_id = p_workspace_id and m.status = 'active'
       and public.member_has_permission(m.id, 'approveCounterDiscounts')), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.counter_discount_approvers_v1(uuid) from public, anon;
grant execute on function public.counter_discount_approvers_v1(uuid) to authenticated;

-- ── the supervisor's PIN ─────────────────────────────────────────────────────
create or replace function public.counter_discount_approve_v1(
  p_workspace_id uuid, p_receipt_id uuid, p_expected_revision int, p_item_id uuid, p_discount_percent text,
  p_approver_member_id uuid, p_pin text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_rec public.counter_receipts;
  v_pct numeric;
  v_approver public.members;
  v_pin_hash text;
  v_ok boolean;
  v_failures int := (public.setting_value(null, 'security.badge_lockout_failures') #>> '{}')::int;
  v_window int := (public.setting_value(null, 'security.badge_lockout_minutes') #>> '{}')::int;
  v_recent int;
  v_hour int;
  v_day int;
  v_id uuid;
  v_qty numeric;
begin
  v_me := public.counter_actor(p_workspace_id);
  if coalesce(p_discount_percent, '') !~ '^[0-9]{1,3}(\.[0-9]{1,2})?$' then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
  end if;
  v_pct := p_discount_percent::numeric;
  if v_pct <= 0 or v_pct > 100 then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
  end if;
  -- the approval is for the sale the till shows: one that changed meanwhile is asked again
  if p_expected_revision is distinct from v_rec.revision then
    raise exception 'this receipt changed meanwhile' using errcode = 'DKL10';
  end if;
  -- the approval covers the quantity the sale holds of the item now, never more
  select sum(l.quantity) into v_qty from public.counter_receipt_lines l where l.receipt_id = v_rec.id and l.item_id = p_item_id;
  if v_qty is null or v_qty <= 0 then
    perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is taken off an item''s price');
  end if;
  select * into v_approver from public.members m
   where m.id = p_approver_member_id and m.workspace_id = p_workspace_id and m.status = 'active';
  if v_approver.id is null or not public.member_has_permission(v_approver.id, 'approveCounterDiscounts') then
    return jsonb_build_object('ok', false, 'reason', 'not_allowed');
  end if;
  -- one bcrypt operation for every attempt, a PIN set or not; the dummy is not a credential and matches nothing
  select k.pin_hash into v_pin_hash from public.account_badge_pins k where k.user_id = v_approver.user_id;
  v_ok := coalesce(extensions.crypt(coalesce(p_pin, ''), coalesce(nullif(v_pin_hash, ''),
    '$2a$10$2plMicy7EHI.UoIbbvMoN.1Qo8HHEaVimd3U1x43GzYgUfyETw.H.')) = v_pin_hash, false);
  -- the wrong PINs of this person, in every business they approve in, lock their approvals as a badge's lock it: the
  -- window, twice as many in an hour, three times as many in a day
  perform pg_advisory_xact_lock(hashtextextended('counter-discount-pin:' || v_approver.user_id::text, 0));
  select count(*) filter (where a.decided_at > now() - make_interval(mins => v_window)),
         count(*) filter (where a.decided_at > now() - make_interval(hours => 1)), count(*)
    into v_recent, v_hour, v_day
    from public.counter_discount_approvals a join public.members m on m.id = a.approver_member_id
   where m.user_id = v_approver.user_id and a.outcome = 'wrong_pin' and a.decided_at > now() - make_interval(days => 1);
  if v_recent >= v_failures or v_hour >= 2 * v_failures or v_day >= 3 * v_failures then
    return jsonb_build_object('ok', false, 'reason', 'locked');
  end if;
  insert into public.counter_discount_approvals (workspace_id, receipt_id, receipt_revision, item_id, discount_percent,
                                                 quantity, approver_member_id, asked_by_member_id, outcome)
  values (p_workspace_id, v_rec.id, v_rec.revision, p_item_id, v_pct, v_qty, v_approver.id, v_me,
          case when v_ok then 'approved' else 'wrong_pin' end)
  returning id into v_id;
  if not v_ok then
    return jsonb_build_object('ok', false, 'reason', 'wrong_pin');
  end if;
  return jsonb_build_object('ok', true, 'approval_id', v_id);
end;
$fn$;
revoke execute on function public.counter_discount_approve_v1(uuid, uuid, int, uuid, text, uuid, text) from public, anon;
grant execute on function public.counter_discount_approve_v1(uuid, uuid, int, uuid, text, uuid, text) to authenticated;

-- ── the line's price ─────────────────────────────────────────────────────────
-- restates 1053: 41 of 159 lines change
-- (its live definition): above the limit, the cashier's right or an approval of this receipt and item
CREATE OR REPLACE FUNCTION public.counter_line_prices(p_workspace_id uuid, p_kind text, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e jsonb;
  v_out jsonb := '[]'::jsonb;
  v_item public.services;
  v_item_id uuid;
  v_digits int := public.currency_minor_digits((select w.currency_code from public.workspaces w where w.id = p_workspace_id));
  v_scale numeric;
  v_list numeric;
  v_price numeric;
  v_base numeric;
  v_pct numeric;
  v_max int := coalesce((public.setting_value(p_workspace_id, 'counter.max_discount_percent') #>> '{}')::int, 0);
  v_tolerance int := coalesce((public.setting_value(p_workspace_id, 'counter.offline_price_tolerance_percent') #>> '{}')::int, 0);
  v_reason text;
  v_reason_code text;
  v_approval uuid;
  v_by uuid;
  v_at timestamptz;
  v_given numeric;
  v_qty numeric;
  v_used jsonb := '{}'::jsonb;
  -- the offline tolerance holds only for the server's own sync (0944), which marks its transaction; a body's word is not enough
  v_offline boolean := p_kind = 'offline_till' and coalesce(current_setting('deskilo.counter_offline_sync', true), '') = 'on';
begin
  if coalesce(jsonb_typeof(p_lines), '') <> 'array' then
    return p_lines;   -- counter_lines_of names what is missing
  end if;
  v_scale := 10::numeric ^ coalesce(v_digits, 2);
  for e in select value from jsonb_array_elements(p_lines) loop
    if jsonb_typeof(e) <> 'object' then
      v_out := v_out || jsonb_build_array(e);
      continue;
    end if;
    -- #4575: who approved a discount above the limit, and when, is the server's word; the body names only the approval
    e := e - 'discount_approved_by' - 'discount_approved_at';
    begin v_approval := nullif(e ->> 'discount_approval_id', '')::uuid; exception when invalid_text_representation then v_approval := null; end;
    e := e - 'discount_approval_id';
    v_by := null;
    v_at := null;
    e := e - 'age_confirmed_by';   -- #4573: who confirmed an age is the server's word, never the body's
    v_item := null;
    -- #4537: the coded reason sent is kept only where the price changed, below
    v_reason_code := nullif(btrim(coalesce(e ->> 'price_reason_code', '')), '');
    e := e - 'price_reason_code';
    begin v_item_id := nullif(e ->> 'item_id', '')::uuid; exception when invalid_text_representation then v_item_id := null; end;
    if v_item_id is not null then
      select * into v_item from public.services s where s.id = v_item_id and s.workspace_id = p_workspace_id and s.active;
    end if;
    v_list := case when v_item.id is not null then v_item.price_cents::numeric / v_scale end;
    -- #4478: a returned deposit is money leaving the sale: the right to change a price, never offline; its price is the
    -- deposit item's, and counter_lines_of refuses any other
    if e ->> 'returned' = 'true' then
      if v_offline or p_kind = 'offline_till' then
        perform public.refuse('DKL02', '{"reason": "deposit_return_offline"}'::jsonb, 'a deposit is not returned offline');
      end if;
      if not public.has_permission(p_workspace_id, 'overrideTillPrice') then
        perform public.refuse('DKN01', '{"reason": "deposit_return"}'::jsonb, 'not allowed to return a deposit at the till');
      end if;
      v_out := v_out || jsonb_build_array(e);
      continue;
    end if;
    if coalesce(e ->> 'discount_percent', '') <> '' then
      if coalesce(e ->> 'unit_price', '') <> '' then
        perform public.refuse('DKL02', '{"reason": "price_and_discount"}'::jsonb, 'a till line takes a discount or a price, not both');
      end if;
      if v_list is null then
        perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is taken off an item''s price');
      end if;
      if (e ->> 'discount_percent') !~ '^[0-9]{1,3}(\.[0-9]{1,2})?$' then
        perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
      end if;
      v_pct := (e ->> 'discount_percent')::numeric;
      if v_pct <= 0 or v_pct > 100 then
        perform public.refuse('DKL02', '{"reason": "discount"}'::jsonb, 'a discount is a percentage');
      end if;
      if v_pct > v_max then
        -- #4575: above the limit, someone who holds approveCounterDiscounts gives it: the cashier who does, or a supervisor
        -- at the till with their PIN (counter_discount_approve_v1) for this receipt, this item and at most this percent
        if public.has_permission(p_workspace_id, 'approveCounterDiscounts') then
          select m.id into v_by from public.members m
           where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
          v_at := now();
        elsif v_approval is not null then
          select a.approver_member_id, a.decided_at, a.quantity into v_by, v_at, v_given
            from public.counter_discount_approvals a
           where a.id = v_approval and a.workspace_id = p_workspace_id and a.outcome = 'approved'
             and a.receipt_id::text = coalesce(nullif(current_setting('deskilo.counter_receipt', true), ''), '-')
             and a.item_id = v_item.id and a.discount_percent >= v_pct;
          -- and for the quantity it was given for, once across the sale's lines
          begin
            v_qty := coalesce(nullif(e ->> 'quantity', ''), '1')::numeric;
          exception when invalid_text_representation or numeric_value_out_of_range then
            v_qty := null;
          end;
          v_qty := v_qty + coalesce((v_used ->> v_approval::text)::numeric, 0);
          if v_by is not null and (v_qty is null or v_qty > v_given) then
            v_by := null;
          elsif v_by is not null then
            v_used := v_used || jsonb_build_object(v_approval::text, v_qty);
          end if;
        end if;
        if v_by is null then
          perform public.refuse('DKN01', jsonb_build_object('reason', 'discount_limit', 'max', v_max), 'this discount is beyond what the business allows');
        end if;
        e := e || jsonb_build_object('discount_approved_by', v_by, 'discount_approved_at', v_at);
      end if;
      e := e || jsonb_build_object(
        'unit_price', trim_scale(round(v_item.price_cents * (100 - v_pct) / 100) / v_scale)::text,
        'base_quantity', '1',
        'list_price', trim_scale(v_list)::text);
    else
      -- the price one base unit sells at: the one sent, or the item's, over the base quantity sent (absent reads 1)
      begin
        v_base := coalesce(nullif(e ->> 'base_quantity', ''), '1')::numeric;
        v_price := case when v_base > 0 then coalesce(nullif(e ->> 'unit_price', '')::numeric, v_list) / v_base end;
      exception when invalid_text_representation or numeric_value_out_of_range or division_by_zero then
        v_price := null;   -- counter_lines_of refuses a price or a base quantity it cannot read
      end;
      if v_price is not null and (v_list is null or v_price <> v_list) then
        if v_offline and v_list is not null and v_list > 0 and abs(v_price - v_list) * 100 <= v_tolerance * v_list then
          null;   -- the offline till sold at the price it held, within the business's tolerance
        else
          if not public.has_permission(p_workspace_id, 'overrideTillPrice') then
            perform public.refuse('DKN01', '{"reason": "price"}'::jsonb, 'not allowed to change a price at the till');
          end if;
          -- an item's price changed says why; a line without an item has no price to change, only its own
          v_reason := btrim(coalesce(e ->> 'price_reason', ''));
          -- #4537: a coded reason of the business, active for a changed price; its name stands for words not typed
          if v_reason_code is not null then
            if not public.counter_cash_reason_active(p_workspace_id, v_reason_code, 'price_override') then
              perform public.refuse('DKL13', '{"reason": "reason_unknown"}'::jsonb, 'this reason is not on the business''s list');
            end if;
            if v_reason = '' then
              v_reason := coalesce((select r.name from public.counter_cash_reasons r
                                     where r.workspace_id = p_workspace_id and r.code = v_reason_code), v_reason_code);
            end if;
            e := e || jsonb_build_object('price_reason_code', v_reason_code);
          end if;
          if v_list is not null and char_length(v_reason) not between 1 and 200 then
            perform public.refuse('DKL02', '{"reason": "price_reason"}'::jsonb, 'a changed price needs its reason');
          end if;
          if v_reason <> '' then e := e || jsonb_build_object('price_reason', left(v_reason, 200)); end if;
        end if;
      end if;
      if v_list is not null then
        e := e || jsonb_build_object('list_price', trim_scale(v_list)::text);
      end if;
    end if;
    v_out := v_out || jsonb_build_array(e);
  end loop;
  return v_out;
end;
$function$;
revoke execute on function public.counter_line_prices(uuid, text, jsonb) from public, anon, authenticated;

-- ── the draft names its receipt ──────────────────────────────────────────────
-- restates 0894: 4 of 114 lines change
-- (its live definition: 0894 with 0908's session and 0965's line prices patched in): the receipt it drafts is named to
-- the transaction before its lines are priced
CREATE OR REPLACE FUNCTION public.counter_receipt_draft_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid, p_expected_revision integer, p_body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_ws public.workspaces;
  v_rec public.counter_receipts;
  v_cur text;
  v_basis text;
  v_subject uuid;
  v_kind text;
  v_ref text;
  v_tp date;
  v_calc jsonb;
  r jsonb;
  v_no int := 0;
  v_id uuid;
  v_result jsonb;
  v_state text;
  v_session uuid;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_body), '') <> 'object' then
    perform public.refuse('DKL02', '{"reason": "request"}'::jsonb, 'a draft is made with a request id and its fields');
  end if;
  v_digest := md5(coalesce(p_receipt_id::text, '') || '|' || coalesce(p_expected_revision::text, '') || '|' || p_body::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_draft', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  -- the business's own currency: a sale in another one is not a counter sale of this business
  v_cur := upper(coalesce(nullif(p_body ->> 'currency', ''), v_ws.currency_code));
  if v_cur is distinct from upper(v_ws.currency_code) then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'currency';
  end if;
  v_basis := coalesce(nullif(p_body ->> 'price_basis', ''), 'gross');
  v_kind := coalesce(nullif(p_body ->> 'source_kind', ''), 'counter');
  v_ref := coalesce(p_body ->> 'source_ref', '');
  if v_basis not in ('gross', 'net') or v_cur !~ '^[A-Z]{3}$' or v_kind !~ '^[a-z_]{1,32}$' or char_length(v_ref) > 200 then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'header';
  end if;
  begin v_subject := nullif(p_body ->> 'financial_subject_id', '')::uuid; exception when invalid_text_representation then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'financial_subject';
  end;
  if v_subject is not null and not exists (select 1 from public.members m where m.id = v_subject and m.workspace_id = p_workspace_id) then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'financial_subject';
  end if;
  -- with the till sessions on, a sale belongs to the open session of its till
  if public.feature_effective(p_workspace_id, 'counterTillSessions') then
    v_session := public.counter_open_session(p_workspace_id, p_body ->> 'till_id');
  end if;
  v_tp := public.workspace_today(p_workspace_id);
  -- #4575: the receipt a supervisor's discount approval names, for counter_line_prices (a new sale has none yet)
  perform set_config('deskilo.counter_receipt', coalesce(p_receipt_id::text, ''), true);
  v_calc := public.counter_lines_of(p_workspace_id, public.counter_line_prices(p_workspace_id, v_kind, p_body -> 'lines'), v_cur, v_basis, v_tp);
  if jsonb_array_length(v_calc -> 'missing') > 0 then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02',
      detail = (select string_agg(x, ',') from jsonb_array_elements_text(v_calc -> 'missing') x);
  end if;
  if p_receipt_id is null then
    insert into public.counter_receipts (workspace_id, currency, price_basis, financial_subject_id, source_kind, source_ref, created_by_member_id,
                                         total_minor, tax_minor)
    values (p_workspace_id, v_cur, v_basis, v_subject, v_kind, v_ref, v_me,
            (v_calc #>> '{totals,gross_minor}')::bigint, (v_calc #>> '{totals,tax_minor}')::bigint)
    returning * into v_rec;
  else
    select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
    if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
      raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
    end if;
    if p_expected_revision is distinct from v_rec.revision then
      raise exception 'this receipt changed meanwhile' using errcode = 'DKL10';
    end if;
    -- a card authorization of this sale was asked for the offer as it was: the lines may change, but never below what the
    -- card holds (the sale could not be settled), and money already accepted is flagged for an explicit reconciliation
    -- (an authorization still out is flagged when its answer comes, 0895)
    if coalesce((select sum(t.amount_minor) from public.counter_tenders t
                  where t.receipt_id = v_rec.id and t.kind = 'card' and t.state in ('requested', 'accepted', 'unknown')), 0)
       > (v_calc #>> '{totals,gross_minor}')::bigint then
      raise exception 'the card tenders of this sale exceed the new total' using errcode = 'DKL06', detail = 'tender_sum';
    end if;
    update public.counter_tenders set reconciliation = 'needed'
     where receipt_id = v_rec.id and kind = 'card' and state = 'accepted' and reconciliation is null;
    update public.counter_receipts set currency = v_cur, price_basis = v_basis, financial_subject_id = v_subject,
           source_kind = v_kind, source_ref = v_ref, revision = revision + 1,
           total_minor = (v_calc #>> '{totals,gross_minor}')::bigint, tax_minor = (v_calc #>> '{totals,tax_minor}')::bigint
     where id = v_rec.id returning * into v_rec;
    delete from public.counter_receipt_lines where receipt_id = v_rec.id;
  end if;
  for r in select value from jsonb_array_elements(v_calc -> 'lines') loop
    v_no := v_no + 1;
    insert into public.counter_receipt_lines (workspace_id, receipt_id, line_no, item_id, variant_id, quantity, frozen, net_minor, tax_minor, gross_minor)
    values (p_workspace_id, v_rec.id, v_no, nullif(r ->> 'item_id', '')::uuid, nullif(r ->> 'variant_id', '')::uuid,
            (r #>> '{line,commercial,quantity}')::numeric, (r -> 'line') || jsonb_build_object('input', r -> 'input'),
            (r #>> '{line,commercial,amounts,net_minor}')::bigint, (r #>> '{line,commercial,amounts,tax_minor}')::bigint,
            (r #>> '{line,commercial,amounts,gross_minor}')::bigint);
  end loop;
  if v_session is not null then
    update public.counter_receipts set till_session_id = v_session where id = v_rec.id;
  end if;
  v_state := public.counter_operation_state(p_workspace_id, 'issue_receipt');
  v_result := jsonb_build_object('receipt_id', v_rec.id, 'revision', v_rec.revision, 'state', 'draft',
    'currency', v_cur, 'price_basis', v_basis, 'totals', v_calc -> 'totals',
    'lines', (select jsonb_agg(x -> 'line') from jsonb_array_elements(v_calc -> 'lines') x),
    'issue_receipt', v_state, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_draft', v_digest, v_result);
end;
$function$;
revoke execute on function public.counter_receipt_draft_v1(uuid, uuid, uuid, int, jsonb) from public, anon;
grant execute on function public.counter_receipt_draft_v1(uuid, uuid, uuid, int, jsonb) to authenticated;

select public.set_deskilo_schema_version(1055);
