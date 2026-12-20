-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; the booking core gains a defaulted hold; the pass sale gains a core the buyer's own purchase issues
--  through; triggers on the invoice matches and the payment intents; a job; the
--  late deposits' list and settlement also carry a class purchase's late money)
--
-- Buying a place in a class: the place is held while its pass is paid.
--   * class_buy_offer_v1: what a person may buy for one class -- the seller, the passes on sale that pay for it, the
--     free cancellation and how long a place is held while it is paid (the appointments' hold setting,
--     sessions.appointment_hold_minutes, read as it stands: one hold time for every place paid after it is taken),
--     whether something the person holds already pays for it, their pending purchase of it and money that arrived
--     after one of their holds ended.
--   * class_buy_v1: a free class, or one the person holds a right for, is booked directly through the booking core.
--     Otherwise the core holds the place (`held`, until the hold time or the class's start, whichever is first), the
--     pass is sold through the pass sale for the caller, a member of the business, and the answer names the invoice
--     to pay through the existing payment path. A signed-in account that is no member is refused: it buys nothing.
--   * Settled in time (its match confirmed and paying the total, or its remainder written off): the pass is active, is
--     used once for this class, and the booking is `booked`. Settled twice: nothing more.
--   * The hold ends unpaid (session_place_purchase_holds_tick, every minute) or the person releases it
--     (class_buy_cancel_v1): the place is cancelled once through the cancellation core, which moves the waiting
--     list; an open online claim on the invoice is withdrawn; the invoice is credited in full; the pass is revoked.
--   * Money after that never takes a place again: it is the deposits' late money (session_deposit_reconciliations_v1
--     lists it, session_deposit_reconcile_v1 settles it as refunded or kept as credit), and the person reads it in
--     the offer. Nothing is refunded and nothing is charged again automatically.
-- Refusals: DKO08 a booking refused (the core's reasons; not_allowed); DKO08 guest_purchase_off for an account that is
-- no member; DKO07 product_unknown for a pass that does not
-- pay for this class; DKO08 payment_needed where a purchase cannot be invoiced and credited here; DKN01 a class not
-- open to the caller, or the passes are off.

-- ── 0. the settings ─────────────────────────────────────────────────────────────────────────────────────────────────
-- How many unpaid places one person may hold and how long before they hold a class again after a hold ended: each hold
-- issues an invoice, so a business caps them.
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.class_max_unpaid_purchases', 'int', '1'::jsonb, 1, 20, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'class place purchase', 'How many class places with an unpaid pass one person may hold at a time; another is refused until one is paid or its hold ends.'),
('sessions.class_rehold_cooldown_minutes', 'int', '15'::jsonb, 0, 1440, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'class place purchase', 'How long a person waits before holding any class again after one of their unpaid holds ended or was released; 0 lets them hold one again at once.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 1. the purchases ────────────────────────────────────────────────────────────────────────────────────────────────
-- One per place bought: the held booking, the pass sold for it and its invoice, until when the place is held and what
-- became of it -- paid, or lapsed (its hold ended, or the person released it) with its credit note -- and money that
-- arrived after it lapsed, for whoever manages the billing. The person is the booking's: no member column of its own.
create table public.session_place_purchases (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  session_id uuid not null,
  booking_id uuid not null,
  entitlement_id uuid not null,
  invoice_id uuid not null,
  request_id uuid not null,
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  hold_until timestamptz not null,
  state text not null default 'held' check (state in ('held', 'paid', 'lapsed')),
  settled_at timestamptz,
  lapsed_at timestamptz,
  lapse_reason text check (lapse_reason in ('expired', 'released')),
  credit_note_id uuid,
  late_minor bigint not null default 0 check (late_minor >= 0),
  late_sources jsonb not null default '[]'::jsonb check (jsonb_typeof(late_sources) = 'array'),
  reconcile_state text check (reconcile_state in ('open', 'refunded', 'kept_as_credit')),
  reconciled_by uuid,
  reconciled_at timestamptz,
  reconcile_note text check (char_length(reconcile_note) <= 200),
  check ((state = 'paid') = (settled_at is not null)),
  check ((state = 'lapsed') = (lapsed_at is not null)),
  check ((state = 'lapsed') = (lapse_reason is not null)),
  check ((reconcile_state is null) = (late_minor = 0)),
  check ((reconciled_at is null) = (reconcile_state is distinct from 'refunded' and reconcile_state is distinct from 'kept_as_credit')),
  unique (workspace_id, id),
  -- one purchase per booking, per pass and per invoice: a settlement or a lapse finds exactly one
  unique (booking_id),
  unique (entitlement_id),
  unique (invoice_id),
  unique (workspace_id, request_id),
  foreign key (workspace_id, session_id) references public.sessions (workspace_id, id),
  foreign key (workspace_id, booking_id) references public.session_bookings (workspace_id, id),
  foreign key (workspace_id, entitlement_id) references public.session_entitlements (workspace_id, id),
  foreign key (workspace_id, invoice_id) references public.invoices (workspace_id, id),
  foreign key (workspace_id, credit_note_id) references public.invoices (workspace_id, id),
  foreign key (workspace_id, reconciled_by) references public.members (workspace_id, id) on delete set null (reconciled_by)
);
select public.ensure_system_columns('session_place_purchases');
-- read as the deposits are: by whoever reads the finances or bills; the person reads their own through the offer
select public.ensure_table_guards('public.session_place_purchases', array['viewFinances', 'issueInvoices', 'manageBilling']);
create index session_place_purchases_held on public.session_place_purchases (hold_until) where state = 'held';
create index session_place_purchases_open on public.session_place_purchases (workspace_id) where reconcile_state = 'open';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_place_purchases', 'viewFinances');
-- END EXPORT TABLE ROWS

-- ── 2. the booking core holds a place ───────────────────────────────────────────────────────────────────────────────
-- The booking core gains [p_hold_until] (null for every earlier caller): given, the place is taken as `held` until then
-- and nothing is taken from what the person holds -- the purchase pays for it once settled. A place offered to the
-- person is held the same way. Every other rule of the core judges a held place as a booking: it stays the one writer
-- of a person's place in a session.
drop function if exists public.session_book_core(uuid, uuid, uuid, boolean, boolean);
-- restates 1199: 13 of 98 lines change
create or replace function public.session_book_core(p_workspace_id uuid, p_session_id uuid, p_member_id uuid,
  p_may_wait boolean, p_at_door boolean default false, p_hold_until timestamptz default null)
returns public.session_bookings language plpgsql security definer set search_path = public as $fn$
declare
  v_s public.sessions;
  v_version public.session_rule_versions;
  v_rules jsonb;
  v_live int;
  v_held int;
  v_b public.session_bookings;
begin
  -- the person's lock first, then the session's, in that order for every booking: two bookings of one person (another
  -- session at the same hour, one place too many) are judged one after the other; the session's lock gives its last
  -- place to one person
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_member_id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  if v_s.id is null or v_s.state <> 'scheduled' then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this session cannot be booked');
  end if;
  -- a place held for this person: accepting it is paying for it
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.member_id = p_member_id and b.state = 'offered'
   for update;
  if v_b.id is not null then
    if now() > v_b.offered_until then
      perform public.refuse('DKO08', '{"reason": "offer_expired"}'::jsonb, 'the place held for this person has gone');
    end if;
    -- bought rather than paid from what the person holds: the offer becomes a hold until the purchase is settled
    if p_hold_until is not null then
      update public.session_bookings set state = 'held', held_until = p_hold_until, offered_until = null
       where id = v_b.id returning * into v_b;
      return v_b;
    end if;
    if coalesce(v_s.offered_price_minor, 0) > 0 then
      perform public.session_entitlement_take(p_workspace_id, v_b.id);
    end if;
    update public.session_bookings set state = 'booked', offered_until = null where id = v_b.id returning * into v_b;
    return v_b;
  end if;
  v_version := public.session_rule_version(p_workspace_id, v_s.service_id);
  v_rules := v_version.rules;
  -- the booking window is for bookings made ahead; a person added at the door is judged by the check-in window
  if not p_at_door and now() < v_s.starts_at - make_interval(days => (v_rules ->> 'opens_days')::int) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'not_open',
      'opens_at', v_s.starts_at - make_interval(days => (v_rules ->> 'opens_days')::int)), 'booking is not open yet');
  end if;
  if not p_at_door and now() >= v_s.starts_at - make_interval(mins => (v_rules ->> 'closes_minutes')::int) then
    perform public.refuse('DKO08', '{"reason": "closed"}'::jsonb, 'booking this session is closed');
  end if;
  -- the same person in another session at the same time
  if exists (select 1 from public.session_bookings b join public.sessions o on o.workspace_id = b.workspace_id and o.id = b.session_id
              where b.workspace_id = p_workspace_id and b.member_id = p_member_id and b.state in ('booked', 'held', 'offered')
                and o.id <> v_s.id and o.state = 'scheduled'
                and tstzrange(o.starts_at, o.ends_at) && tstzrange(v_s.starts_at, v_s.ends_at)) then
    perform public.refuse('DKO08', '{"reason": "clash"}'::jsonb, 'this person is booked in another session at that time');
  end if;
  if (v_rules ->> 'max_places')::int > 0 then
    select count(*)::int into v_held from public.session_bookings b join public.sessions o on o.workspace_id = b.workspace_id and o.id = b.session_id
     where b.workspace_id = p_workspace_id and b.member_id = p_member_id and b.state in ('booked', 'held', 'offered')
       and o.starts_at > now();
    if v_held >= (v_rules ->> 'max_places')::int then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'too_many', 'max', (v_rules ->> 'max_places')::int),
        'this person holds as many places as the business allows');
    end if;
  end if;
  -- a priced session without the session passes would be a debt nobody approved
  if coalesce(v_s.offered_price_minor, 0) > 0 and not public.feature_effective(p_workspace_id, 'sessionPasses') then
    perform public.refuse('DKO08', '{"reason": "payment_needed"}'::jsonb, 'this session is paid for and nothing here pays for it');
  end if;
  -- a person checked in holds their place: once people come in (from the check-in's opening on), they count
  select count(*)::int into v_live from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state in ('booked', 'held', 'offered', 'attended');
  if v_live >= v_s.capacity then
    if not p_may_wait or not (v_rules ->> 'waiting_list')::boolean then
      perform public.refuse('DKO08', '{"reason": "full"}'::jsonb, 'this session is full');
    end if;
    -- waiting consumes nothing
    insert into public.session_bookings (workspace_id, session_id, member_id, state, waiting_position, rule_version)
    values (p_workspace_id, v_s.id, p_member_id, 'waiting',
            coalesce((select max(b.waiting_position) from public.session_bookings b
                       where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state = 'waiting'), 0) + 1,
            v_version.version)
    returning * into v_b;
    return v_b;
  end if;
  -- a held place counts as taken from here on, so the session's lock gives a last place to one hold or one booking
  insert into public.session_bookings (workspace_id, session_id, member_id, state, held_until, rule_version, cancel_deadline)
  values (p_workspace_id, v_s.id, p_member_id, case when p_hold_until is null then 'booked' else 'held' end, p_hold_until,
          v_version.version, v_s.starts_at - make_interval(hours => (v_rules ->> 'cancel_hours')::int))
  returning * into v_b;
  -- what pays, in the same transaction: nothing to take refuses the whole booking (DKO03); a held place is paid by its
  -- purchase once settled
  if coalesce(v_s.offered_price_minor, 0) > 0 and p_hold_until is null then
    perform public.session_entitlement_take(p_workspace_id, v_b.id);
  end if;
  return v_b;
end;
$fn$;
revoke execute on function public.session_book_core(uuid, uuid, uuid, boolean, boolean, timestamptz) from public, anon, authenticated;

-- ── 3. the pass sale, issued on the buyer's own action ──────────────────────────────────────────────────────────────
-- The sale of [p_product_id] to [p_holder] under [p_request_id]; [p_credit_reason] given, on credit for that reason.
-- [p_actor] null: issued by the caller, who must hold the right to issue invoices (the pass sale as it always was).
-- [p_actor] given: issued on that person's own purchase, its issuer the buyer, as an appointment's deposit is -- a
-- person paying for themselves needs no issuing right, and only the server's own commands pass one. Answers the
-- entitlement and its invoice, or those the same request made before.
create or replace function public.session_entitlement_sell_core(p_workspace_id uuid, p_request_id uuid, p_holder uuid,
                                                                p_product_id uuid, p_credit_reason text, p_actor public.members)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_e public.session_entitlements;
  v_p public.session_entitlement_products;
  v_credit boolean := p_credit_reason is not null;
  v_me uuid;
  v_today date;
  v_digits int;
  v_line jsonb;
  v_draft jsonb;
  v_d public.standalone_invoice_drafts;
  v_invoice uuid;
  v_line_id uuid;
begin
  select * into v_e from public.session_entitlements e where e.workspace_id = p_workspace_id and e.request_id = p_request_id;
  -- a replay answers only the same sale: the same holder, the same product, sold. Otherwise a request id seen once
  -- would hand someone else's pass, or another product's, to whoever repeats it.
  if v_e.id is not null and (v_e.member_id is distinct from p_holder or v_e.product_id is distinct from p_product_id
                             or v_e.source_kind is distinct from 'sale') then
    perform public.refuse('DKO10', null, 'this request id already holds another sale');
  end if;
  if v_e.id is not null then
    return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_e.source_invoice_id, 'state', v_e.state, 'replayed', true);
  end if;
  v_p := public.session_entitlement_product_for_sale(p_workspace_id, p_product_id, p_holder);
  if v_p.currency is distinct from (select w.currency_code from public.workspaces w where w.id = p_workspace_id) then
    perform public.refuse('DKO07', '{"reason": "currency"}'::jsonb, 'a product is sold in the business''s currency');
  end if;
  if v_credit then
    if not public.has_permission(p_workspace_id, 'manageBilling') then
      perform public.refuse('DKN01', null, 'a sale on credit is decided by whoever manages the billing');
    end if;
    if btrim(p_credit_reason) = '' then
      perform public.refuse('DKO07', '{"reason": "credit_reason"}'::jsonb, 'a sale on credit says why');
    end if;
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  v_today := public.workspace_today(p_workspace_id);
  v_digits := public.currency_minor_digits(v_p.currency);
  -- one pass: quantity 1 at its price as charged; the service of its catalogue mapping, and that service's VAT rate
  v_line := jsonb_strip_nulls(jsonb_build_object(
    'description', v_p.name, 'quantity', '1',
    'unit_price', trim_scale(v_p.price_minor::numeric / power(10::numeric, v_digits))::text,
    'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
    'service_id', v_p.catalogue_item_id,
    'vat_rate_id', (select s.vat_rate_id from public.services s
                     where s.workspace_id = p_workspace_id and s.id = v_p.catalogue_item_id)));
  if p_actor.id is null then
    v_draft := public.save_standalone_invoice_draft_v1(p_workspace_id, null, null, p_holder, v_today, v_today, '', '',
                                                       jsonb_build_array(v_line));
    v_invoice := (public.issue_standalone_invoice_v1(p_workspace_id, (v_draft ->> 'draft_id')::uuid,
                                                     (v_draft ->> 'revision')::int, p_request_id) ->> 'invoice_id')::uuid;
  else
    -- the draft and its issue in one step, as the deposit invoice is made: the issuing checks of the core (the
    -- feature, the subject, the essentials) still refuse it, only the caller's issuing right is not asked
    insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
    values (p_workspace_id, p_holder, v_today, v_today, jsonb_build_array(v_line || jsonb_build_object('line_id', gen_random_uuid())))
    returning * into v_d;
    perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
    v_invoice := public.standalone_invoice_issue_core(p_workspace_id, p_actor, v_d);
    perform public.standalone_invoice_goods_post(p_workspace_id, p_actor.id, v_invoice);
  end if;
  select (i.lines -> 0 -> 'commercial' ->> 'line_id')::uuid into v_line_id from public.invoices i where i.id = v_invoice;
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, source_line_id, source_invoice_id, request_id,
                                           credit_by_member_id, credit_reason)
  values (p_workspace_id, p_holder, v_p.id, public.session_entitlement_snapshot(v_p), v_p.sessions, v_today,
          v_today + v_p.validity_days - 1, case when v_credit then 'active' else 'pending' end, 'sale', v_line_id,
          v_invoice, p_request_id, case when v_credit then v_me end, case when v_credit then btrim(p_credit_reason) end)
  returning * into v_e;
  return jsonb_build_object('entitlement_id', v_e.id, 'invoice_id', v_invoice, 'state', v_e.state, 'replayed', false);
end;
$fn$;
revoke execute on function public.session_entitlement_sell_core(uuid, uuid, uuid, uuid, text, public.members)
  from public, anon, authenticated;

-- The pass sale as whoever issues invoices makes it: its shape and its reason checked here, the sale in the core.
-- restates 1075
create or replace function public.session_entitlement_sell_v1(p_workspace_id uuid, p_request_id uuid, p_holder uuid,
                                                              p_product_id uuid, p_policy text, p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_policy text := coalesce(nullif(p_policy, ''), 'settled');
begin
  if char_length(btrim(coalesce(p_reason, ''))) > 200 then
    perform public.refuse('DKO07', '{"reason": "reason_too_long"}'::jsonb, 'a reason is at most 200 characters');
  end if;
  if p_request_id is null or v_policy not in ('settled', 'credit') then
    perform public.refuse('DKO07', '{"reason": "sale_shape"}'::jsonb, 'a sale names its request and its policy');
  end if;
  -- the reason travels only with a sale on credit, empty when none was given, so the core refuses it as before
  return public.session_entitlement_sell_core(p_workspace_id, p_request_id, p_holder, p_product_id,
                                              case when v_policy = 'credit' then coalesce(p_reason, '') end, null);
end;
$fn$;
revoke execute on function public.session_entitlement_sell_v1(uuid, uuid, uuid, uuid, text, text) from public, anon;
grant execute on function public.session_entitlement_sell_v1(uuid, uuid, uuid, uuid, text, text) to authenticated;

-- ── 4. who buys: a member of the business ──────────────────────────────────────────────────────────────────────────
-- The person [p_account] is in [p_workspace] for its classes: their active member record; an empty record when they
-- have none. A signed-in account that is no member buys no place: its purchase is a later item, and until then an
-- invoice is issued to members only. Read only by the class commands.
create or replace function public.class_buyer_of(p_workspace uuid, p_account uuid)
returns public.members language plpgsql stable security definer set search_path = public as $fn$
declare
  v_m public.members;
begin
  select * into v_m from public.members m
   where m.workspace_id = p_workspace and m.user_id = p_account and m.status = 'active';
  return v_m;
end;
$fn$;
revoke execute on function public.class_buyer_of(uuid, uuid) from public, anon, authenticated;

-- The private read of a business's booking rules also answers how long a bought place is held and the caps on unpaid
-- holds: a member who may not read the business's settings buys a place under them too.
create or replace function public.session_rule_setting(p_workspace_id uuid, p_key text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  d public.setting_definitions;
  v jsonb;
  v_n numeric;
begin
  if p_key is null or p_key <> all (array['sessions.booking_opens_days', 'sessions.booking_closes_minutes',
      'sessions.cancel_deadline_hours', 'sessions.late_cancel_cost', 'sessions.no_show_cost', 'sessions.min_participants',
      'sessions.min_participants_check_hours', 'sessions.max_places_per_person', 'sessions.waiting_list',
      'sessions.waiting_promote_until_minutes', 'sessions.offer_hold_minutes', 'sessions.appointment_hold_minutes',
      'sessions.class_max_unpaid_purchases', 'sessions.class_rehold_cooldown_minutes']) then
    return null; -- not a booking rule: never another setting's value
  end if;
  select * into d from public.setting_definitions where key = p_key;
  if not found then return null; end if;
  if p_workspace_id is not null and 'workspace' = any (d.scopes) then
    select s.value into v from public.setting_values s
     where s.scope = 'workspace' and s.workspace_id = p_workspace_id and s.key = p_key and s.valid_to is null;
  end if;
  if v is null and 'platform' = any (d.scopes) then
    select s.value into v from public.setting_values s
     where s.scope = 'platform' and s.key = p_key and s.valid_to is null;
  end if;
  v := coalesce(v, d.default_value);
  if d.type in ('int', 'duration') then
    v_n := (v #>> '{}')::numeric;
    v_n := greatest(v_n, coalesce(d.floor_value, v_n), coalesce(d.min_value, v_n));
    v_n := least(v_n, coalesce(d.max_value, v_n));
    v := to_jsonb(v_n::bigint);
  end if;
  return v;
end;
$fn$;
revoke execute on function public.session_rule_setting(uuid, text) from public, anon, authenticated;

-- ── 5. what pays for a class ────────────────────────────────────────────────────────────────────────────────────────
-- Whether the pass [p_p] pays for the session [p_s] once bought today: a session pass covering its service's category,
-- still valid on its day. The booking core's take stays the judge; this only keeps a pass that could not pay for it
-- off the offer and out of a purchase.
create or replace function public.session_place_product_applies(p_p public.session_entitlement_products, p_s public.sessions)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_p.unit = 'session' and p_p.active and p_p.price_minor > 0
     and (cardinality(coalesce(p_p.category_ids, '{}'::uuid[])) = 0
          or exists (select 1 from public.services sv where sv.workspace_id = p_s.workspace_id and sv.id = p_s.service_id
                        and sv.category_id = any (p_p.category_ids)))
     and (p_p.validity_days is null
          or (select (p_s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date
                from public.workspaces w where w.id = p_s.workspace_id)
             <= public.workspace_today(p_s.workspace_id) + p_p.validity_days - 1)
$fn$;
revoke execute on function public.session_place_product_applies(public.session_entitlement_products, public.sessions)
  from public, anon, authenticated;

-- Whether something [p_member_id] holds now pays for [p_session_id]: the entitlements the take would consider, in the
-- same order of tests. Read by the offer only; the take judges again when the place is booked.
create or replace function public.session_entitlement_covers(p_workspace_id uuid, p_member_id uuid, p_session_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  with c as (
    select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day, sv.category_id,
           case when public.use_catalogue_on(p_workspace_id)
                then greatest(coalesce(public.price_units_in('hour', s.starts_at, s.ends_at, p_workspace_id), 1), 1) end as hours
      from public.sessions s
      join public.workspaces w on w.id = s.workspace_id
      join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
     where s.workspace_id = p_workspace_id and s.id = p_session_id)
  select exists (
    select 1 from c, public.session_entitlements e
     where e.workspace_id = p_workspace_id and e.member_id = p_member_id and e.state = 'active'
       and (e.unit = 'session' or (c.hours is not null and e.unit = 'hour'))
       and e.valid_from <= c.day and (e.valid_until is null or e.valid_until >= c.day)
       and (jsonb_array_length(coalesce(e.product -> 'category_ids', '[]'::jsonb)) = 0
            or (c.category_id is not null and e.product -> 'category_ids' ? c.category_id::text))
       and not exists (select 1 from public.session_entitlement_freezes f
                        where f.entitlement_id = e.id and c.day between f.from_date and f.to_date)
       and (case when e.sessions_left is not null
                 then e.sessions_left >= case when e.unit = 'hour' then c.hours else 1 end
                 when (e.product ->> 'quota') is not null
                 then (select coalesce(sum(u.units), 0) from public.session_entitlement_uses u
                        where u.entitlement_id = e.id and u.state = 'used'
                          and date_trunc(e.product ->> 'quota_period', u.period_date)
                              = date_trunc(e.product ->> 'quota_period', c.day::timestamp))
                      + case when e.unit = 'hour' then c.hours else 1 end <= (e.product ->> 'quota')::int
                 else true end))
$fn$;
revoke execute on function public.session_entitlement_covers(uuid, uuid, uuid) from public, anon, authenticated;

-- ── 6. the purchase as the person reads it ──────────────────────────────────────────────────────────────────────────
-- [p_pp] as the buyer and the app read it: its state, the place held and until when, the invoice to pay and its total,
-- the pass it buys.
create or replace function public.session_place_purchase_answer(p_pp public.session_place_purchases)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('purchase_id', p_pp.id, 'state', p_pp.state, 'booking_id', p_pp.booking_id,
           'session_id', p_pp.session_id, 'hold_until', p_pp.hold_until, 'invoice_id', p_pp.invoice_id,
           'number', (select i.number from public.invoices i where i.id = p_pp.invoice_id),
           'total_minor', p_pp.amount_minor, 'currency', p_pp.currency,
           'product', (select e.product ->> 'name' from public.session_entitlements e where e.id = p_pp.entitlement_id),
           'late_minor', p_pp.late_minor, 'reconcile_state', p_pp.reconcile_state)
$fn$;
revoke execute on function public.session_place_purchase_answer(public.session_place_purchases) from public, anon, authenticated;

-- What the signed-in person may buy for the class [p_session] of [p_workspace]: the seller, the class, the free
-- cancellation and the hold time, whether what they hold already pays for it, the passes on sale that pay for it (none
-- where a purchase could not be invoiced and credited here, and none for an account that is no member, which buys
-- nothing), their pending purchase of it and their purchases of it whose money arrived after the hold ended.
create or replace function public.class_buy_offer_v1(p_workspace uuid, p_session uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  actor uuid := public.class_account_v1();
  v_who uuid := (public.class_buyer_of(p_workspace, actor)).id;
  v_s public.sessions;
  v_ws public.workspaces;
  v_sellable boolean;
begin
  select * into v_s from public.sessions s where s.workspace_id = p_workspace and s.id = p_session;
  -- the class as the directory shows it, or one the person already holds a place in
  if v_s.id is null or not (public.class_visible_v1(v_s)
                            or exists (select 1 from public.session_bookings b where b.session_id = v_s.id
                                          and b.member_id = v_who and b.state = 'held')) then
    perform public.refuse('DKN01', null, 'this class is not open to you');
  end if;
  select * into v_ws from public.workspaces w where w.id = p_workspace;
  -- nothing on sale to an account that is no member: class_buy_v1 refuses its purchase
  v_sellable := coalesce(v_s.offered_price_minor, 0) > 0 and public.feature_effective(p_workspace, 'sessionPasses')
    and v_who is not null
    and public.feature_effective(p_workspace, 'standaloneInvoicing') and public.feature_effective(p_workspace, 'invoiceCreditNotes');
  return jsonb_build_object(
    'seller', v_ws.name, 'session_id', v_s.id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at,
    'service', (select sv.name from public.services sv where sv.id = v_s.service_id),
    'price_minor', v_s.offered_price_minor, 'currency', v_s.currency,
    'cancel_hours', (public.session_booking_rules(p_workspace, v_s.service_id) ->> 'cancel_hours')::int,
    'hold_minutes', (public.session_rule_setting(p_workspace, 'sessions.appointment_hold_minutes') #>> '{}')::int,
    'covered', v_who is not null and public.session_entitlement_covers(p_workspace, v_who, v_s.id),
    'products', case when v_sellable then coalesce((
       select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'kind', p.kind, 'sessions', p.sessions,
                                           'validity_days', p.validity_days, 'price_minor', p.price_minor,
                                           'currency', p.currency)
                        order by p.price_minor, p.name, p.id)
         from public.session_entitlement_products p
        where p.workspace_id = p_workspace and p.currency = v_ws.currency_code
          and public.session_place_product_applies(p, v_s)), '[]'::jsonb) else '[]'::jsonb end,
    'pending', (select public.session_place_purchase_answer(pp) from public.session_place_purchases pp
                  join public.session_bookings b on b.id = pp.booking_id
                 where pp.session_id = v_s.id and pp.state = 'held' and b.member_id = v_who),
    'late', coalesce((select jsonb_agg(public.session_place_purchase_answer(pp) order by pp.lapsed_at desc, pp.id)
                        from public.session_place_purchases pp join public.session_bookings b on b.id = pp.booking_id
                       where pp.session_id = v_s.id and pp.reconcile_state is not null and b.member_id = v_who), '[]'::jsonb));
end;
$fn$;
revoke execute on function public.class_buy_offer_v1(uuid, uuid) from public, anon;
grant execute on function public.class_buy_offer_v1(uuid, uuid) to authenticated;

-- ── 7. buying a place ───────────────────────────────────────────────────────────────────────────────────────────────
-- The signed-in member buys the pass [p_product] to take a place in the class [p_session] of [p_workspace], under
-- [p_request_id]: a free class, or one what they hold pays for, is booked directly; otherwise the place is held and the
-- pass sold. Answers the booking, or the purchase with its invoice; the same request answers the same; a place already
-- held for this person answers its pending purchase. An account that is no member of the business is refused.
create or replace function public.class_buy_v1(p_workspace uuid, p_request_id uuid, p_session uuid, p_product uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  actor uuid := public.class_account_v1();
  v_who public.members;
  v_done jsonb;
  v_s public.sessions;
  v_p public.session_entitlement_products;
  v_b public.session_bookings;
  v_pp public.session_place_purchases;
  v_sale jsonb;
  v_hold timestamptz;
  v_max int;
  v_wait int;
begin
  if p_request_id is null or p_session is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'a purchase names its request and its class');
  end if;
  v_who := public.class_buyer_of(p_workspace, actor);
  -- an account that is no member of the business buys no place: buying as a guest is a later item, and until then a
  -- pass is invoiced to members only. Refused before anything is written.
  if v_who.id is null then
    perform public.refuse('DKO08', '{"reason": "guest_purchase_off"}'::jsonb, 'this business sells passes to its members only');
  end if;
  if not public.session_may_act_for(p_workspace, v_who.id) then
    perform public.refuse('DKN01', null, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace, p_request_id, 'book',
    md5(concat_ws('|', 'class_buy', actor, p_session, coalesce(p_product::text, 'none'))));
  if v_done is not null then
    return v_done;
  end if;
  -- the person's lock, then the session's, taken here as the booking core takes them, so they stay held for the whole
  -- purchase: the attempt below that is rolled back to its savepoint does not let them go between two judgements
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_who.id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace and s.id = p_session for update;
  if v_s.id is null or not public.class_visible_v1(v_s) then
    perform public.refuse('DKN01', null, 'this class is not open to you');
  end if;
  -- one hold per person and class: the pending purchase is resumed from the offer, never held a second time (the same
  -- request is answered above as it was)
  if exists (select 1 from public.session_place_purchases pp join public.session_bookings b on b.id = pp.booking_id
              where pp.session_id = v_s.id and pp.state = 'held' and b.member_id = v_who.id) then
    perform public.refuse('DKO08', '{"reason": "purchase_pending"}'::jsonb, 'this person already holds this class unpaid');
  end if;
  -- a place the person already has (or waits for) is answered as it stands: a second one would break the one live
  -- booking per person and session
  select * into v_b from public.session_bookings b
   where b.session_id = v_s.id and b.member_id = v_who.id and b.state in ('booked', 'attended', 'waiting');
  if v_b.id is not null then
    return public.session_request_end(p_workspace, p_request_id, jsonb_build_object('state', v_b.state,
      'booking_id', v_b.id, 'session_id', v_s.id, 'replayed', false));
  end if;
  -- a free class, or one what the person holds pays for, is booked as the directory books it; only "nothing pays for
  -- it" (DKO03) goes on to the purchase, every other refusal of the core stands
  begin
    v_b := public.session_book_core(p_workspace, v_s.id, v_who.id, false);
  exception when sqlstate 'DKO03' then
    v_b := null;
  end;
  if v_b.id is not null then
    return public.session_request_end(p_workspace, p_request_id, jsonb_build_object('state', v_b.state,
      'booking_id', v_b.id, 'session_id', v_s.id, 'replayed', false));
  end if;
  -- at most sessions.class_max_unpaid_purchases unpaid places per person, counted under the person's lock: each hold
  -- keeps a place from everyone else and issues an invoice, so one person cannot hold many classes at once unpaid
  v_max := (public.session_rule_setting(p_workspace, 'sessions.class_max_unpaid_purchases') #>> '{}')::int;
  if (select count(*) from public.session_place_purchases pp join public.session_bookings b on b.id = pp.booking_id
       where pp.workspace_id = p_workspace and pp.state = 'held' and b.member_id = v_who.id) >= v_max then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'too_many_unpaid', 'max', v_max),
                          'this person holds as many unpaid places as the business allows');
  end if;
  -- after a hold of any class that ended or was released, the person waits sessions.class_rehold_cooldown_minutes
  -- before the next one: holding and letting go in a loop, of one class or across several, would keep places from the
  -- waiting lists and issue an invoice each time. Per person, not per class, so turning from class to class is bounded.
  v_wait := (public.session_rule_setting(p_workspace, 'sessions.class_rehold_cooldown_minutes') #>> '{}')::int;
  if v_wait > 0 and exists (select 1 from public.session_place_purchases pp join public.session_bookings b on b.id = pp.booking_id
                             where pp.workspace_id = p_workspace and pp.state = 'lapsed' and b.member_id = v_who.id
                               and pp.lapsed_at > now() - make_interval(mins => v_wait)) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'purchase_cooldown', 'minutes', v_wait),
                          'this person let a held place go a moment ago');
  end if;
  -- refused before anything is written: a pass that does not pay for this class, or a purchase this business could not
  -- invoice and credit again when its hold ends
  v_p := public.session_entitlement_product_for_sale(p_workspace, p_product, v_who.id);
  if not public.session_place_product_applies(v_p, v_s) then
    perform public.refuse('DKO07', '{"reason": "product_unknown"}'::jsonb, 'this pass does not pay for this class');
  end if;
  if not (public.feature_effective(p_workspace, 'standaloneInvoicing')
          and public.feature_effective(p_workspace, 'invoiceCreditNotes')) then
    perform public.refuse('DKO08', '{"reason": "payment_needed"}'::jsonb,
                          'a place is bought where its invoice can be issued and credited');
  end if;
  -- held until the hold time ends, at most until the class starts
  v_hold := least(now() + make_interval(mins => (public.session_rule_setting(p_workspace, 'sessions.appointment_hold_minutes')
                                                 #>> '{}')::int), v_s.starts_at);
  v_b := public.session_book_core(p_workspace, v_s.id, v_who.id, false, false, v_hold);
  -- the sale's invoice is issued on the buyer's action, its issuer the buyer: nothing here waits on a payment provider,
  -- the person pays the invoice afterwards through the payment path, and the hold is a state, not a lock. It is issued
  -- now and not when the payment starts: the payment path (an online claim, a transfer matched to it) pays an issued
  -- invoice, never a draft, so the caps above bound how many a person can cause. The sale's request id is the
  -- purchase's own, per buyer: a client's request id never names another sale.
  v_sale := public.session_entitlement_sell_core(p_workspace, md5('class_buy_sale:' || p_request_id::text || actor::text)::uuid,
                                                 v_who.id, v_p.id, null, v_who);
  insert into public.session_place_purchases (workspace_id, session_id, booking_id, entitlement_id, invoice_id, request_id,
                                              amount_minor, currency, hold_until)
  select p_workspace, v_s.id, v_b.id, (v_sale ->> 'entitlement_id')::uuid, i.id, p_request_id, i.total_cents, i.currency,
         v_hold
    from public.invoices i where i.id = (v_sale ->> 'invoice_id')::uuid
  returning * into v_pp;
  return public.session_request_end(p_workspace, p_request_id, public.session_place_purchase_answer(v_pp)
                                    || '{"replayed": false}'::jsonb);
end;
$fn$;
revoke execute on function public.class_buy_v1(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.class_buy_v1(uuid, uuid, uuid, uuid) to authenticated;

-- ── 8. settlement ───────────────────────────────────────────────────────────────────────────────────────────────────
-- A pass sold for a class place is activated and used only once its purchase is paid: an unpaid or lapsed purchase's
-- pass pays for nothing, whatever money reaches its invoice later.
-- restates 1079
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
     where e.source_invoice_id = p_invoice_id and e.state = 'pending'
       -- a pass sold for a class place counts only once that place is paid: money after its hold ended activates nothing
       and not exists (select 1 from public.session_place_purchases pp where pp.entitlement_id = e.id and pp.state <> 'paid');
  else
    update public.session_entitlements e
       set state = 'pending', revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'active' and e.credit_by_member_id is null
       and not exists (select 1 from public.session_entitlement_uses u where u.entitlement_id = e.id and u.state = 'used');
  end if;
end;
$fn$;
revoke execute on function public.session_entitlements_follow_settlement(uuid, uuid) from public, anon, authenticated;

-- The take patched at its anchor (its live body carries earlier patches a restatement would have to repeat).
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_entitlement_take(uuid,uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$                        where f.entitlement_id = e.id and v_day between f.from_date and f.to_date)
     order by$o$,
    $n$                        where f.entitlement_id = e.id and v_day between f.from_date and f.to_date)
       -- a pass sold for a class place is used only once that place is paid
       and not exists (select 1 from public.session_place_purchases pp where pp.entitlement_id = e.id and pp.state <> 'paid')
     order by$n$);
  if v_def is null then raise exception 'session_entitlement_take: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.session_entitlement_take(uuid, uuid) from public, anon, authenticated;

-- [p_amount] arrived for the lapsed purchase [p_purchase] by [p_kind] [p_ref] (a payment intent, or the invoice's
-- match): once per source, the amount it carries now; the reconciliation is open again until whoever manages the
-- billing closes it. The deposits' late money, kept the same way.
create or replace function public.session_place_purchase_late(p_purchase uuid, p_kind text, p_ref uuid, p_amount bigint,
                                                              p_ledger uuid)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_sources jsonb;
begin
  select coalesce(jsonb_agg(e) filter (where not (e ->> 'kind' = p_kind and e ->> 'ref' = p_ref::text)), '[]'::jsonb)
    into v_sources
    from public.session_place_purchases d, jsonb_array_elements(d.late_sources) e
   where d.id = p_purchase;
  if p_amount > 0 then
    v_sources := v_sources || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('kind', p_kind, 'ref', p_ref,
                   'amount_minor', p_amount, 'ledger_entry_id', p_ledger, 'at', now())));
  end if;
  update public.session_place_purchases d
     set late_sources = coalesce(v_sources, '[]'::jsonb),
         late_minor = (select coalesce(sum((e ->> 'amount_minor')::bigint), 0)
                         from jsonb_array_elements(coalesce(v_sources, '[]'::jsonb)) e),
         reconcile_state = case when coalesce(jsonb_array_length(v_sources), 0) = 0 then null
                                when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then 'open'
                                else d.reconcile_state end,
         reconciled_by = case when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then null else d.reconciled_by end,
         reconciled_at = case when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then null else d.reconciled_at end,
         reconcile_note = case when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then null else d.reconcile_note end
   where d.id = p_purchase;
end;
$fn$;
revoke execute on function public.session_place_purchase_late(uuid, text, uuid, bigint, uuid) from public, anon, authenticated;

-- The purchase of [p_invoice_id] follows its match. Settled -- confirmed and paying the total, or its remainder written
-- off -- while the place is still held and its hold has not ended: the place is booked and the pass, active by then,
-- used once for it. After the hold ended (lapsed, or about to be), what the match holds is late money. Never refuses the
-- match.
-- One outcome for a payment and an expiry at the same instant: both decide under this purchase's row lock, the lapse
-- only for a hold that has ended and this only for one that has not, so whichever takes the lock first decides and the
-- other finds its state changed. A settlement told twice finds the purchase paid and does nothing.
create or replace function public.session_place_purchases_follow(p_invoice_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_pp public.session_place_purchases;
  v_m public.invoice_matches;
  v_total bigint;
  v_b public.session_bookings;
begin
  select * into v_pp from public.session_place_purchases d where d.invoice_id = p_invoice_id for update;
  if v_pp.id is null then
    return;
  end if;
  select * into v_m from public.invoice_matches m where m.invoice_id = p_invoice_id;
  select i.total_cents into v_total from public.invoices i where i.id = p_invoice_id;
  if v_pp.state = 'held' and v_pp.hold_until > now() and v_m.status = 'confirmed'
     and (v_m.paid_cents >= v_total or v_m.writeoff_at is not null) then
    select * into v_b from public.session_bookings b where b.id = v_pp.booking_id and b.state = 'held' for update;
    if v_b.id is not null then
      begin
        update public.session_bookings set state = 'booked', held_until = null where id = v_b.id;
        -- paid first: the pass counts only once its purchase is paid, so it is activated now and then used here
        update public.session_place_purchases set state = 'paid', settled_at = now() where id = v_pp.id;
        perform public.session_entitlements_follow_settlement(v_pp.workspace_id, p_invoice_id);
        perform public.session_entitlement_take(v_pp.workspace_id, v_b.id);
      exception when sqlstate 'DKO03' then
        -- nothing pays for it after all (the pass was revoked or the passes turned off meanwhile): the place stays held,
        -- its hold lapses as unpaid and the money becomes late money -- never a place nobody paid for
        null;
      end;
    end if;
  elsif v_pp.state = 'lapsed' then
    perform public.session_place_purchase_late(v_pp.id, 'match', p_invoice_id,
      case when v_m.status = 'confirmed' then coalesce(v_m.paid_cents, 0) else 0 end, null);
  end if;
end;
$fn$;
revoke execute on function public.session_place_purchases_follow(uuid) from public, anon, authenticated;

-- Fired after the pass's own activation (session_entitlements_on_settlement): triggers of one event fire in name
-- order, so the pass is active when this one takes it.
create or replace function public.session_place_purchases_on_settlement()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    perform public.session_place_purchases_follow(old.invoice_id);
  end if;
  if tg_op in ('INSERT', 'UPDATE') and (tg_op = 'INSERT' or new.invoice_id is distinct from old.invoice_id
                                        or new.status is distinct from old.status or new.paid_cents is distinct from old.paid_cents
                                        or new.writeoff_at is distinct from old.writeoff_at) then
    perform public.session_place_purchases_follow(new.invoice_id);
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_place_purchases_on_settlement() from public, anon, authenticated;
create trigger session_place_purchases_on_settlement after insert or update or delete on public.invoice_matches
  for each row execute function public.session_place_purchases_on_settlement();

-- A capture whose claim was withdrawn (by the lapse, or by the person) applies nothing: for a lapsed purchase its share
-- is late money, the person's unapplied credit.
create or replace function public.session_place_purchases_on_capture()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_i record;
  v_left bigint := new.amount_cents;
  v_share bigint;
begin
  -- shared over the invoices it claimed in the order a claim applies them, each taking at most what it still owes: a
  -- lapsed purchase's late money is its own share, never the whole payment
  for v_i in select i.id, public.invoice_still_due_cents(i.id) as due from public.invoices i
              where i.id = any (new.claimed_invoice_ids) order by i.issued_at nulls last, i.number, i.id
  loop
    v_share := greatest(least(coalesce(v_i.due, 0), v_left), 0);
    v_left := v_left - v_share;
    if exists (select 1 from public.session_place_purchases d where d.invoice_id = v_i.id and d.state = 'lapsed') then
      perform public.session_place_purchase_late(
        (select d.id from public.session_place_purchases d where d.invoice_id = v_i.id for update),
        'payment', new.id, v_share, new.ledger_entry_id);
    end if;
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.session_place_purchases_on_capture() from public, anon, authenticated;
create trigger session_place_purchases_on_capture after update of status on public.payment_intents
  for each row when (new.status = 'captured' and old.status is distinct from 'captured'
                     and new.claim_withdrawn_at is not null and new.claimed_invoice_ids is not null)
  execute function public.session_place_purchases_on_capture();

-- ── 9. the hold ends ────────────────────────────────────────────────────────────────────────────────────────────────
-- [p_purchase]'s place is let go: its hold ended unpaid, or [p_released] the person released it. In the payment path's
-- order -- the intents, the invoice, the purchase -- then the place through the cancellation core (once: it moves the
-- waiting list), the invoice credited in full by the server, the pass revoked. A purchase settled meanwhile is booked
-- instead. True when the place was let go.
create or replace function public.session_place_purchase_lapse(p_purchase uuid, p_released boolean)
returns boolean language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_pp public.session_place_purchases;
  v_inv public.invoices;
  v_actor public.members;
  v_note uuid;
begin
  select * into v_pp from public.session_place_purchases d where d.id = p_purchase;
  if v_pp.id is null then
    return false;
  end if;
  perform 1 from public.payment_intents p
   where p.workspace_id = v_pp.workspace_id and v_pp.invoice_id = any (p.claimed_invoice_ids) and p.status = 'created'
   order by p.id for update;
  select * into v_inv from public.invoices i where i.id = v_pp.invoice_id for update;
  select * into v_pp from public.session_place_purchases d where d.id = p_purchase for update;
  if v_pp.state <> 'held' or (not p_released and v_pp.hold_until > now()) then
    return false;
  end if;
  perform public.session_place_purchases_follow(v_pp.invoice_id);
  if (select d.state from public.session_place_purchases d where d.id = p_purchase) <> 'held' then
    return false;
  end if;
  update public.payment_intents p set claim_withdrawn_at = now()
   where p.workspace_id = v_pp.workspace_id and v_pp.invoice_id = any (p.claimed_invoice_ids) and p.status = 'created'
     and p.claim_withdrawn_at is null;
  -- the place before the credit note: the cancellation core takes the person's lock and then the session's, the order a
  -- purchase takes them in before it issues its invoice
  if exists (select 1 from public.session_bookings b where b.id = v_pp.booking_id and b.state = 'held') then
    perform public.session_cancel_core(v_pp.workspace_id, md5('class_purchase_lapse:' || v_pp.id::text)::uuid,
                                       v_pp.booking_id);
  end if;
  -- the whole invoice is credited only while nothing used its pass: a used part stays invoiced, and money for it is
  -- the late money the business settles. Unpaid, the pass is never active, so this holds for every lapse today.
  if not exists (select 1 from public.session_entitlement_uses u where u.entitlement_id = v_pp.entitlement_id
                    and u.state = 'used') then
    select * into v_actor from public.members m where m.id = v_inv.issuer_member_id;
    v_note := public.invoice_credit_note_whole_core(v_pp.workspace_id, v_pp.invoice_id, v_actor,
                                                    md5('class_purchase_credit:' || v_pp.id::text)::uuid);
  end if;
  update public.session_place_purchases
     set state = 'lapsed', lapsed_at = now(), lapse_reason = case when p_released then 'released' else 'expired' end,
         credit_note_id = v_note
   where id = v_pp.id;
  -- the pass goes with the lapsed purchase whatever it was used for: it never pays for another class
  update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
   where e.id = v_pp.entitlement_id and e.state <> 'revoked';
  -- money the invoice already holds (settled after the hold ended) is late money
  perform public.session_place_purchases_follow(v_pp.invoice_id);
  return true;
end;
$fn$;
revoke execute on function public.session_place_purchase_lapse(uuid, boolean) from public, anon, authenticated;

-- Every held purchase whose hold has ended is let go, once each; how many were.
create or replace function public.session_place_purchase_holds_tick()
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_id uuid;
  v_lapsed int := 0;
begin
  for v_id in select d.id from public.session_place_purchases d where d.state = 'held' and d.hold_until <= now()
               order by d.hold_until, d.id
  loop
    if public.session_place_purchase_lapse(v_id, false) then
      v_lapsed := v_lapsed + 1;
    end if;
  end loop;
  return jsonb_build_object('holds_lapsed', v_lapsed);
end;
$fn$;
revoke execute on function public.session_place_purchase_holds_tick() from public, anon, authenticated;
grant execute on function public.session_place_purchase_holds_tick() to service_role;
do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('deskilo-class-purchase-holds')
      where exists (select 1 from cron.job where jobname = 'deskilo-class-purchase-holds');
    perform cron.schedule('deskilo-class-purchase-holds', '* * * * *', $job$select public.session_place_purchase_holds_tick()$job$);
  else
    raise notice 'pg_cron unavailable: an operator runs session_place_purchase_holds_tick() instead';
  end if;
end
$cron$;

-- The signed-in person releases their held place [p_purchase] of [p_workspace] before paying it: let go as a hold that
-- ends. Answers the purchase as it now stands; a purchase already paid stays paid.
create or replace function public.class_buy_cancel_v1(p_workspace uuid, p_purchase uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  actor uuid := public.class_account_v1();
  v_who uuid := (public.class_buyer_of(p_workspace, actor)).id;
  v_pp public.session_place_purchases;
begin
  select pp.* into v_pp from public.session_place_purchases pp join public.session_bookings b on b.id = pp.booking_id
   where pp.workspace_id = p_workspace and pp.id = p_purchase and b.member_id = v_who;
  if v_pp.id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'no purchase of yours to release');
  end if;
  perform public.session_place_purchase_lapse(v_pp.id, true);
  select * into v_pp from public.session_place_purchases pp where pp.id = p_purchase;
  return public.session_place_purchase_answer(v_pp);
end;
$fn$;
revoke execute on function public.class_buy_cancel_v1(uuid, uuid) from public, anon;
grant execute on function public.class_buy_cancel_v1(uuid, uuid) to authenticated;

-- ── 10. the late money, beside the deposits' ────────────────────────────────────────────────────────────────────────
-- The deposits and the class purchases of [p_workspace] whose hold lapsed and for which money arrived, the open ones
-- first: the person (as the invoice names them), the service and the session, what was invoiced and credited, what
-- arrived and how, and how it was settled. `kind` tells a deposit from a class purchase; `deposit_id` is what
-- session_deposit_reconcile_v1 settles. For whoever reads the business's finances.
-- restates 1186
create or replace function public.session_deposit_reconciliations_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if not (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'manageBilling')) then
    perform public.refuse('DKN01', null, 'the deposits are read by whoever reads the finances');
  end if;
  return coalesce((
    select jsonb_agg(x.row order by x.open desc, x.lapsed_at desc, x.id)
      from (select d.id, d.lapsed_at, d.reconcile_state = 'open' as open,
                   jsonb_build_object(
                     'kind', 'deposit', 'deposit_id', d.id, 'member_id', b.member_id, 'member_name', i.member_name,
                     'service_name', sv.name, 'starts_at', s.starts_at,
                     'invoice_id', d.invoice_id, 'number', i.number, 'credit_note_id', d.credit_note_id,
                     'amount_minor', d.amount_minor, 'late_minor', d.late_minor, 'currency', d.currency,
                     'sources', d.late_sources, 'state', d.reconcile_state, 'reconciled_at', d.reconciled_at,
                     'note', d.reconcile_note) as row
              from public.session_deposits d
              join public.session_bookings b on b.id = d.booking_id
              join public.sessions s on s.id = d.session_id
              join public.services sv on sv.id = s.service_id
              join public.invoices i on i.id = d.invoice_id
             where d.workspace_id = p_workspace_id and d.reconcile_state is not null
            union all
            select d.id, d.lapsed_at, d.reconcile_state = 'open',
                   jsonb_build_object(
                     'kind', 'class_purchase', 'deposit_id', d.id, 'member_id', b.member_id, 'member_name', i.member_name,
                     'service_name', sv.name, 'starts_at', s.starts_at,
                     'invoice_id', d.invoice_id, 'number', i.number, 'credit_note_id', d.credit_note_id,
                     'amount_minor', d.amount_minor, 'late_minor', d.late_minor, 'currency', d.currency,
                     'sources', d.late_sources, 'state', d.reconcile_state, 'reconciled_at', d.reconciled_at,
                     'note', d.reconcile_note)
              from public.session_place_purchases d
              join public.session_bookings b on b.id = d.booking_id
              join public.sessions s on s.id = d.session_id
              join public.services sv on sv.id = s.service_id
              join public.invoices i on i.id = d.invoice_id
             where d.workspace_id = p_workspace_id and d.reconcile_state is not null) x), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_deposit_reconciliations_v1(uuid) from public, anon;
grant execute on function public.session_deposit_reconciliations_v1(uuid) to authenticated;

-- [p_outcome] (refunded, kept_as_credit) for the late money of [p_deposit_id] -- a deposit, or a class purchase as the
-- list names it -- by whoever manages the billing: said once; the same outcome again answers the same.
-- restates 1186
create or replace function public.session_deposit_reconcile_v1(p_workspace_id uuid, p_deposit_id uuid, p_outcome text,
                                                               p_note text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_d public.session_deposits;
  v_pp public.session_place_purchases;
  v_me uuid;
begin
  if not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'late money is settled by whoever manages the billing');
  end if;
  select * into v_d from public.session_deposits d where d.workspace_id = p_workspace_id and d.id = p_deposit_id for update;
  if v_d.id is null then
    select * into v_pp from public.session_place_purchases d
     where d.workspace_id = p_workspace_id and d.id = p_deposit_id for update;
  end if;
  if coalesce(v_d.reconcile_state, v_pp.reconcile_state) is null or p_outcome not in ('refunded', 'kept_as_credit')
     or char_length(btrim(coalesce(p_note, ''))) > 200 then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'no late money of this deposit to settle that way');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  if v_d.reconcile_state = 'open' then
    update public.session_deposits
       set reconcile_state = p_outcome, reconciled_by = v_me, reconciled_at = now(), reconcile_note = nullif(btrim(p_note), '')
     where id = v_d.id
    returning * into v_d;
  elsif v_pp.reconcile_state = 'open' then
    update public.session_place_purchases
       set reconcile_state = p_outcome, reconciled_by = v_me, reconciled_at = now(), reconcile_note = nullif(btrim(p_note), '')
     where id = v_pp.id
    returning * into v_pp;
  end if;
  return case when v_d.id is not null
              then jsonb_build_object('deposit_id', v_d.id, 'state', v_d.reconcile_state, 'late_minor', v_d.late_minor)
              else jsonb_build_object('deposit_id', v_pp.id, 'state', v_pp.reconcile_state, 'late_minor', v_pp.late_minor) end;
end;
$fn$;
revoke execute on function public.session_deposit_reconcile_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.session_deposit_reconcile_v1(uuid, uuid, text, text) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1236);
