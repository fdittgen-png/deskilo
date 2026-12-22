-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one setting; one function new; class_buy_v1 gains a fifth parameter with a default, so a call naming four is
--  answered as before; the rest restated)
--
-- A signed-in person who is no member of a business buys a pass for one of its classes, where the business sells to
-- guests (sessions.guest_purchases, off unless it opts in). The place is held while they pay, under the caps, the hold
-- and the late-money rules a member's purchase has.
--   * The person stays outside the business: their guest record, the one a free class makes, becomes a billing customer.
--     It has no login, no role and no plan, before, during and after; the account reads and pays that customer's invoices
--     through one billing access grant, as a customer the business invited does.
--   * The invoice names a buyer the person confirmed: without a name, an address or a country the purchase is refused
--     before the place is held, naming what is missing (DKO08 buyer_incomplete).
--   * A guest record has no profile, so an invoice or a credit note issued on its action names the business as issuer.
--   * members_customer_frozen opens one road for it: exited to customer, for the record a marker of this transaction
--     names, with nothing else changed. Every other way stays refused.
--   * A hold that cannot be let go no longer keeps the others from ending.
-- An app of the last release offers a guest the passes where the setting is on and is refused by buyer_incomplete, for it
-- sends no buyer: nothing is held.

-- ── 0. the setting ────────────────────────────────────────────────────────────────────────────────────────────────────
-- Whether an account that is no member may buy a pass for a class here.
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.guest_purchases', 'bool', 'false'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'class guest purchase', 'Whether a signed-in person who is no member may buy a pass for a class open to all accounts; they become a billing customer, never a member.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 1. a guest of the classes ─────────────────────────────────────────────────────────────────────────────────────────
-- The guest record of [p_account] in [p_workspace]: a member row without a login, left as a guest of a free class or made a
-- billing customer by a purchase; null when they have none. The one place that says which record is a guest's, so a
-- purchase never hides their bookings or gives them a second record. Read only by the class commands.
create or replace function public.class_guest_of(p_workspace uuid, p_account uuid)
returns uuid language sql stable security definer set search_path = public as $fn$
  select m.id
    from public.class_guest_keys g join public.members m on m.workspace_id = g.workspace_id and m.id = g.member_id
   where g.workspace_id = p_workspace and g.account_id = p_account
     and m.user_id is null and m.status in ('exited', 'customer')
$fn$;
revoke execute on function public.class_guest_of(uuid, uuid) from public, anon, authenticated;

-- Books a place in a class of the directory for the signed-in person, or cancels [p_cancel]; a guest's record is found also
-- once a purchase made it a customer.
-- restates 1153
create or replace function public.class_reserve_v1(p_workspace uuid, p_id uuid, p_cancel uuid default null)
returns text language plpgsql security definer set search_path = public as $fn$
declare
  actor uuid := public.class_account_v1();
  subject uuid;
  guest uuid;
  s public.sessions;
  b public.session_bookings;
begin
  perform pg_advisory_xact_lock(hashtextextended('class:'||p_workspace::text||actor::text,0));
  select id into subject from public.members where workspace_id=p_workspace and user_id=actor and status='active' for share;
  -- the guest record of this account, also once a purchase made it a billing customer
  select m.id into guest from public.members m where m.id=public.class_guest_of(p_workspace,actor) for share;
  if p_cancel is not null then
    select * into strict b from public.session_bookings where workspace_id=p_workspace and session_id=p_id and id=p_cancel
      and member_id in (subject,guest) and state in ('booked','cancelled');
    if b.member_id=subject and not public.session_may_act_for(p_workspace,subject) then raise exception 'denied' using errcode='DKN01'; end if;
    if not exists(select from public.sessions where id=p_id and state='scheduled' and starts_at>now() and public.feature_effective(p_workspace,'sessions'))
      then raise exception 'closed' using errcode='DKO08'; end if;
    perform public.session_cancel_core(p_workspace,gen_random_uuid(),b.id);
    return 'cancelled';
  end if;
  if subject is not null and not public.session_may_act_for(p_workspace,subject) then raise exception 'denied' using errcode='DKN01'; end if;
  if not exists(select from public.sessions a where a.workspace_id=p_workspace and a.id=p_id and public.class_visible_v1(a))
    then raise exception 'unavailable' using errcode='DKN01'; end if;
  if subject is null and guest is null then
    insert into public.members(workspace_id,user_id,status,origin,subscription_pct,overage_policy,managed_name)
      values(p_workspace,null,'exited','guest',0,'blocked','Guest '||left(gen_random_uuid()::text,8)) returning id into guest;
    insert into public.class_guest_keys values(p_workspace,actor,guest);
  end if;
  subject := coalesce(subject,guest);
  perform pg_advisory_xact_lock(hashtextextended('session_member:'||subject::text,0));
  select * into strict s from public.sessions where workspace_id=p_workspace and id=p_id for update;
  if not public.class_visible_v1(s) then raise exception 'unavailable' using errcode='DKN01'; end if;
  if exists(select from public.session_bookings where session_id=p_id and member_id in (subject,guest) and state='booked') then return 'booked'; end if;
  b := public.session_book_core(p_workspace,p_id,subject,false);
  return b.state;
end $fn$;
revoke execute on function public.class_reserve_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.class_reserve_v1(uuid, uuid, uuid) to authenticated;

-- The class directory as the signed-in person or the business [p_workspace] reads it; a guest's own bookings are those of
-- their guest record.
-- restates 1169
create or replace function public.class_feed_v1(p_workspace uuid default null, p_offset int default 0, p_booking uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  actor uuid := public.class_account_v1();
  result jsonb;
begin
  if p_workspace is not null then perform public.session_timetable_guard(p_workspace); end if;
  select jsonb_build_object(
    'enabled',exists(select from public.class_public_workspaces where workspace_id=p_workspace),
    'configure',p_workspace is not null and public.has_permission(p_workspace,'workspaceSettings'),
    'teachers',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'workspace',w.id,'name',w.name,
        'enabled',exists(select from public.class_teacher_opt_ins t where t.practitioner_id=p.id and t.account_id=actor and t.member_id=m.id)))
      from public.session_practitioners p join public.members m on m.id=p.member_id join public.workspaces w on w.id=p.workspace_id
      where p_booking is null and p_workspace is null and m.user_id=actor and m.status='active' and p.retired_at is null and public.feature_effective(w.id,'sessions')),'[]'),
    'items',coalesce((select jsonb_agg(item order by starts_at,id) from (
      select s.starts_at,s.id,jsonb_build_object('id',s.id,'workspace',s.workspace_id,'name',w.name,'service',v.name,
        'teacher',case when p_workspace is not null or p.public_consent then p.display_name end,
        'service_id',v.id,'level',nullif(btrim(v.level),''),'time_zone',w.timezone,
        'practitioner',case when p_workspace is not null or p.public_consent then p.id end,
        'start',s.starts_at,'end',s.ends_at,'capacity',s.capacity,'price',s.offered_price_minor,'currency',s.currency,
        'left',greatest(0,s.capacity-(select count(*) from public.session_bookings b where b.session_id=s.id and b.state in ('booked','held','offered'))),
        'booking',mine.id,'deadline',mine.cancel_deadline,'state',mine.state,
        'public',public.class_open_v1(s),'audience',case when p_workspace is not null then coalesce(l.audience,'off') end) item
      from public.sessions s join public.workspaces w on w.id=s.workspace_id join public.services v on v.id=s.service_id
      join public.session_practitioners p on p.id=s.practitioner_id
      left join public.class_listings l on l.session_id=s.id and l.service_id=s.service_id and l.practitioner_id=s.practitioner_id
      left join lateral (select b.* from public.session_bookings b join public.members m on m.id=b.member_id
        where b.session_id=s.id and b.state in ('booked','held','offered','waiting')
          and (m.user_id=actor or m.id=(select public.class_guest_of(s.workspace_id,actor)))
        limit 1) mine on true
      where (p_booking is null or mine.id=p_booking) and s.state='scheduled' and s.starts_at>now() and v.offered_as='class'
        and (s.workspace_id=p_workspace or (p_workspace is null and (public.class_visible_v1(s)
          or (mine.id is not null and public.feature_effective(s.workspace_id,'sessions')))))
      order by s.starts_at,s.id limit 51 offset greatest(0,p_offset)
    ) q),'[]')) into result;
  return result;
end $fn$;
revoke execute on function public.class_feed_v1(uuid, int, uuid) from public, anon;
grant execute on function public.class_feed_v1(uuid, int, uuid) to authenticated;

-- One page of the calendar of [p_me] between two instants; the classes of their guest records with their own.
-- restates 1153: 1 of 102 lines change
create or replace function public.me_calendar_page(p_me uuid, p_from timestamptz, p_to timestamptz,
  p_after_at timestamptz default null, p_after_key text default null, p_limit integer default 200)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 200), 1), 500);
  v_items jsonb;
  v_count integer;
  v_last jsonb;
begin
  with mine as (
    select m.id, m.workspace_id from public.members m
     where m.user_id = p_me and m.status = 'active' and not m.is_kiosk
  ),
  received as (
    select distinct g.workspace_id, g.financial_subject_id from public.billing_access_grants g
     where g.principal_user_id = p_me and g.accepted_at is not null and g.revoked_at is null
       and not exists (select 1 from mine where mine.workspace_id = g.workspace_id)
  ),
  items as (
    select 'booking'::text as kind, r.id, r.workspace_id, true as member, r.starts_at as at, r.ends_at as until,
           coalesce(r.space_label, '') as title, r.status as state, null::integer as amount_minor, null::text as currency,
           null::text as number
      from public.reservations r join mine on mine.id = r.member_id
     where r.status <> 'cancelled' and r.starts_at < p_to and r.ends_at > p_from
    union all
    select 'class', b.id, s.workspace_id, mine.id is not null, s.starts_at, s.ends_at, coalesce(sv.name, ''), b.state, null, null, null
      from public.session_bookings b left join mine on mine.id = b.member_id
      left join public.class_guest_keys g on g.member_id=b.member_id and g.account_id=p_me
        and g.member_id=public.class_guest_of(g.workspace_id,p_me)
      join public.sessions s on s.id = b.session_id
      left join public.services sv on sv.id = s.service_id
     where (mine.id is not null or g.account_id is not null) and b.state <> 'cancelled' and s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'teaching', s.id, s.workspace_id, true, s.starts_at, s.ends_at, coalesce(sv.name, ''), s.state, null, null, null
      from public.sessions s join public.session_practitioners p on p.id = s.practitioner_id
      join mine on mine.id = p.member_id
      left join public.services sv on sv.id = s.service_id
     where s.state <> 'cancelled' and s.starts_at < p_to and s.ends_at > p_from
    union all
    select 'request', e.id, e.workspace_id, true, e.created_at, null, e.type || '.' || e.action, e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status = 'pending' and e.created_at >= p_from and e.created_at < p_to
       and public.event_readable_by(mine.id, e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
    union all
    select 'decision', e.id, e.workspace_id, true, e.decided_at, null, e.type || '.' || e.action, e.status, null, null, null
      from public.events e join mine on mine.id = e.actor_member_id
     where e.status <> 'pending' and e.decided_at >= p_from and e.decided_at < p_to
       and public.event_readable_by(mine.id, e.workspace_id, e.type, e.actor_member_id, e.subject_member_id)
    union all
    select 'invoice', i.id, i.workspace_id, false, i.issued_at, null, i.title, 'issued', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and i.number <> '' and i.issued_at >= p_from and i.issued_at < p_to
    union all
    select 'invoice_due', i.id, i.workspace_id, false, (i.due_on::timestamp at time zone w.timezone), null, i.title,
           'due', i.total_cents, i.currency, i.number
      from public.invoices i join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
      join public.workspaces w on w.id = i.workspace_id
     where i.voided_at is null and i.number <> '' and i.due_on is not null
       and (i.due_on::timestamp at time zone w.timezone) >= p_from and (i.due_on::timestamp at time zone w.timezone) < p_to
    union all
    select 'reminder', rm.id, i.workspace_id, false, rm.sent_at, null, i.title, 'level ' || rm.level, null, null, i.number
      from public.invoice_reminders rm join public.invoices i on i.id = rm.invoice_id
      join received g on g.workspace_id = i.workspace_id and g.financial_subject_id = i.member_id
     where i.voided_at is null and rm.sent_at >= p_from and rm.sent_at < p_to
    union all
    -- #4735 M3: the person's own meetings, those they organise and those they were invited to and did not decline; a
    -- meeting called off stays, said so, so that every invitee learns it. A meeting belongs to no business.
    select 'meeting', mt.id, null::uuid, true, mt.starts_at, mt.ends_at, mt.title,
           case when mt.cancelled_at is not null then 'cancelled'
                when mt.organiser = p_me then 'organiser'
                else coalesce(gu.answer, 'pending') end,
           null, null, null
      from public.me_meetings mt
      left join public.me_meeting_guests gu on gu.meeting_id = mt.id and gu.user_id = p_me
     where (mt.organiser = p_me or (gu.user_id is not null and gu.answer <> 'declined'
                                    and not public.account_blocked_between(mt.organiser, p_me)))
       and mt.starts_at < p_to and mt.ends_at > p_from
  ),
  page as (
    select it.*, it.kind || ':' || it.id::text as key from items it
     where p_after_at is null or (it.at, it.kind || ':' || it.id::text) > (p_after_at, coalesce(p_after_key, ''))
     order by it.at, it.kind || ':' || it.id::text
     limit v_limit + 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'kind', p.kind, 'id', p.id, 'business_id', p.workspace_id, 'business', coalesce(w.name, ''), 'member', p.member,
           'at', p.at, 'until', p.until, 'title', p.title, 'state', p.state, 'amount_minor', p.amount_minor,
           'currency', p.currency, 'number', p.number, 'key', p.key,
           'day', (p.at at time zone coalesce(w.timezone, 'UTC'))::date) order by p.at, p.key), '[]'::jsonb),
         count(*)
    into v_items, v_count
    from page p left join public.workspaces w on w.id = p.workspace_id;

  if v_count > v_limit then
    v_items := v_items - v_limit;
    v_last := v_items -> (v_limit - 1);
    return jsonb_build_object('items', v_items,
                              'next', jsonb_build_object('at', v_last ->> 'at', 'key', v_last ->> 'key'));
  end if;
  return jsonb_build_object('items', v_items, 'next', null);
end;
$fn$;
revoke execute on function public.me_calendar_page(uuid, timestamptz, timestamptz, timestamptz, text, integer)
  from public, anon, authenticated;

-- ── 2. a guest becomes a customer, by one road ────────────────────────────────────────────────────────────────────────
-- What a billing customer never is: it has no login, role, plan, door, booking limit or managed profile, and no member is
-- turned into one. The one exception is a class guest's purchase, for the record its transaction names.
-- restates 0821
create or replace function public.members_customer_frozen()
returns trigger language plpgsql set search_path = public as $fn$
begin
  -- Until the explicit handover (B2) a customer row never gains a login, by any
  -- path: an invitation bound to it, a claim, or a direct update.
  if tg_op = 'UPDATE' and old.status = 'customer' and new.user_id is not null then
    raise exception 'a billing customer has no login' using errcode = 'DKU01';
  end if;
  -- And it never changes status by a side road (a pause, an exit, a status
  -- command): becoming a member is the explicit handover (B2), which says so.
  if tg_op = 'UPDATE' and old.status = 'customer' and new.status <> 'customer'
     and coalesce(current_setting('deskilo.customer_handover', true), '') <> 'on' then
    raise exception 'a billing customer becomes a member only by the explicit handover' using errcode = 'DKU01';
  end if;
  if new.status <> 'customer' then return new; end if;
  if tg_op = 'INSERT' then
    if new.is_admin or new.is_owner or new.co_owner <> 'none' or new.is_kiosk then
      raise exception 'a billing customer holds no role or door' using errcode = 'DKU01';
    end if;
  -- One road turns a record into a customer: a class guest without a login, a role, a plan, a door or a managed
  -- profile, named by the purchase that sets this transaction's marker. Judged as one answer that is never null, so a
  -- missing value refuses; what the update changes besides the status is judged below with every customer's.
  elsif old.status <> 'customer' and not coalesce(
          old.status = 'exited' and old.origin = 'guest' and new.origin = 'guest' and new.id = old.id
          and old.user_id is null and new.user_id is null
          and not (old.is_admin or old.is_owner or old.co_owner <> 'none' or old.is_kiosk)
          and old.plan_id is null and old.managed_by is null and old.claimed_at is null
          and old.managed_identity = '{}'::jsonb and old.managed_access = '{}'::jsonb
          and current_setting('deskilo.guest_customer', true) = old.id::text, false) then
    raise exception 'a member is not turned into a billing customer' using errcode = 'DKU01';
  elsif (new.is_admin, new.is_owner, new.co_owner, new.is_kiosk, new.plan_id, new.subscription_pct,
         new.overage_policy, new.max_active_reservations, new.can_reserve_level,
         new.max_simultaneous_reservations, new.managed_identity, new.managed_by,
         new.managed_access, new.managed_name, new.claimed_at)
        is distinct from
        (old.is_admin, old.is_owner, old.co_owner, old.is_kiosk, old.plan_id, old.subscription_pct,
         old.overage_policy, old.max_active_reservations, old.can_reserve_level,
         old.max_simultaneous_reservations, old.managed_identity, old.managed_by,
         old.managed_access, old.managed_name, old.claimed_at) then
    raise exception 'a billing customer holds no role, plan, door, booking limit or managed profile'
      using errcode = 'DKU01';
  end if;
  return new;
end
$fn$;
revoke execute on function public.members_customer_frozen() from public, anon, authenticated;

-- ── 3. the issuer of a guest's invoice ────────────────────────────────────────────────────────────────────────────────
-- Issues the draft [p_draft] on the action of [p_actor]; the issuer is named by their profile, else by the business.
-- restates 1126: 4 of 260 lines change
create or replace function public.standalone_invoice_issue_core(p_workspace_id uuid, p_actor public.members,
  p_draft public.standalone_invoice_drafts)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  -- the issue instant, signed as its date (verify_invoice_signature reads issued_at::date), as 1043 does
  v_issued timestamptz := now();
  v_ws public.workspaces;
  v_subject public.members;
  v_site public.sites;
  v_buyer jsonb;
  v_tp date;
  v_zero text;
  v_regime text;
  v_treatment text;
  v_treatment_reason text;
  v_capacity text;
  v_seller_country text;
  v_buyer_country text;
  v_gate jsonb;
  v_default_rate uuid;
  v_rate uuid;
  v_pct numeric;
  v_cat text;
  v_supply text;
  v_in jsonb;
  v_out jsonb;
  v_lines jsonb := '[]'::jsonb;
  v_missing text[] := '{}';
  v_idx integer := 0;
  v_total bigint := 0;
  v_vat_totals jsonb;
  v_parties jsonb;
  v_essentials text[];
  v_issuer_name text;
  v_number text;
  v_id uuid;
  v_signature text;
  v_capacity_unknown boolean;
  v_reverse_charge boolean;
  v_goods jsonb;
begin
  if p_draft.status <> 'draft' then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_closed';
  end if;
  if not public.invoice_issuing_enabled(p_workspace_id, 'full') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  v_subject := public.standalone_invoice_subject(p_workspace_id, p_draft.subject_member_id);
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_regime := coalesce(v_ws.vat_regime, 'not_subject');

  if p_draft.service_date is null then v_missing := v_missing || 'service_date'::text; end if;
  if p_draft.due_on is null then v_missing := v_missing || 'due_on'::text;
  elsif p_draft.due_on < public.workspace_today(p_workspace_id) then v_missing := v_missing || 'due_on_before_issue'::text;
  elsif p_draft.due_on > public.workspace_today(p_workspace_id) + 365 then v_missing := v_missing || 'due_on_too_far'::text; end if;
  if jsonb_array_length(p_draft.lines) = 0 then v_missing := v_missing || 'lines'::text; end if;
  if jsonb_array_length(p_draft.lines) > 100 then v_missing := v_missing || 'lines_too_many'::text; end if;
  if v_ws.currency_code is null or v_ws.currency_code !~ '^[A-Z]{3}$' then
    v_missing := v_missing || 'currency'::text;
  end if;
  -- a seller that adds sales tax to net amounts is not supported by this producer
  v_seller_country := public.member_issuer_country(p_workspace_id, v_subject.id);
  v_gate := public.issuing_gate_on(v_seller_country, public.workspace_today(p_workspace_id));
  if coalesce(v_gate ->> 'tax_system', 'vat') = 'sales_tax'
     and coalesce((v_gate ->> 'supported')::boolean, false)
     and public.feature_effective(p_workspace_id, 'salesTax') then
    v_missing := v_missing || 'sales_tax_unsupported'::text;
  end if;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

  v_tp := least(p_draft.service_date, public.workspace_today(p_workspace_id));
  v_zero := public.vat_zero_category(p_workspace_id, v_regime, v_tp);
  v_buyer := public.standalone_invoice_buyer(p_workspace_id, v_subject.id);
  v_treatment := coalesce(v_buyer ->> 'vat_treatment', 'auto');
  v_treatment_reason := coalesce(v_buyer ->> 'tax_exemption_reason', '');
  v_buyer_country := coalesce(nullif(v_buyer ->> 'country', ''), v_ws.country_code);
  v_site := public.document_site_for_member(v_subject.id);
  v_seller_country := public.member_issuer_country(p_workspace_id, v_subject.id);
  v_capacity := coalesce(public.invoice_legal_snapshot(
                  p_workspace_id, v_subject.id, '{}'::jsonb) ->> 'buyer_capacity', 'unknown');
  select r.id into v_default_rate from public.vat_rates r
   where r.workspace_id = p_workspace_id and r.is_default and r.active
   order by r.valid_from desc limit 1;

  for v_in in select e from jsonb_array_elements(p_draft.lines) e loop
    v_idx := v_idx + 1;
    v_supply := coalesce(v_in ->> 'supply', '');
    v_pct := 0;
    -- #4433: a goods line names a stock item of this business; it leaves stock when the invoice is issued
    if v_supply = 'goods' then
      v_goods := public.standalone_invoice_goods_input(p_workspace_id, v_in, v_idx, v_seller_country,
                                                       v_buyer_country, v_treatment);
      if jsonb_array_length(v_goods -> 'missing') > 0 then
        v_missing := v_missing || array(select jsonb_array_elements_text(v_goods -> 'missing'));
        continue;
      end if;
      v_in := v_goods -> 'input';
    end if;
    if v_regime <> 'not_subject' then
      begin
        v_rate := coalesce((v_in ->> 'vat_rate_id')::uuid, v_default_rate);
      exception when invalid_text_representation then v_rate := null; end;
      if v_rate is null or not exists (select 1 from public.vat_rates r
                                        where r.id = v_rate and r.workspace_id = p_workspace_id) then
        v_missing := v_missing || ('line_' || v_idx || '_vat_rate');
        continue;
      end if;
      v_pct := public.vat_rate_percent_at(v_rate, v_tp);
      if v_pct is null then
        v_missing := v_missing || ('line_' || v_idx || '_vat_rate');
        continue;
      end if;
    end if;
    v_cat := case when v_supply in ('general', 'property', 'goods') then
                public.supply_vat_category_for(
                  p_workspace_id, v_tp, v_treatment,
                  case when v_supply = 'goods' then 'general' else v_supply end, v_regime, v_seller_country,
                  v_buyer_country, v_capacity,
                  coalesce((v_ws.invoice_legal ->> 'reverse_charge')::boolean, true))
              else '' end;
    if v_cat <> '' then v_pct := 0; end if;
    v_out := public.standalone_invoice_line_v1(
      case when v_supply = 'goods' then v_in || jsonb_build_object('supply', 'general') else v_in end, v_idx, v_ws.currency_code, v_pct,
      case when v_cat <> '' then v_cat when v_pct > 0 then 'S' else v_zero end, v_tp);
    if jsonb_array_length(v_out -> 'missing') > 0 then
      v_missing := v_missing || array(select jsonb_array_elements_text(v_out -> 'missing'));
    else
      if v_supply = 'goods' then
        v_out := jsonb_set(v_out, '{line}', public.standalone_invoice_goods_mark(v_out -> 'line', v_in));
      end if;
      v_lines := v_lines || jsonb_build_array(v_out -> 'line');
      v_total := v_total + (v_out #>> '{line,amount_cents}')::bigint;
    end if;
  end loop;
  if v_total > 2000000000 then v_missing := v_missing || 'total_amount'::text; end if;
  if v_total <= 0 and cardinality(v_missing) = 0 then v_missing := v_missing || 'total_not_positive'::text; end if;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

  v_reverse_charge := exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' = 'AE');
  v_capacity_unknown :=
        v_capacity not in ('business', 'consumer')
    and v_treatment not in ('domestic', 'reverse_charge', 'export', 'exempt')
    and v_regime = 'vat_registered'
    and public.eu_country_code(v_buyer_country) <> public.eu_country_code(v_seller_country)
    and exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'supply' = 'general');

  -- the breakdown is the sum of the frozen line amounts, per rate and category
  select coalesce(jsonb_agg(jsonb_build_object(
           'percent', g.pct, 'category', g.cat,
           'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net)
         || public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net, v_tp)
         || case when g.cat = 'E' and g.pct = 0 and v_regime = 'vat_registered'
                      and v_treatment in ('auto', 'domestic')
                      and public.vat_zero_exemption_reason(p_workspace_id, v_tp) <> ''
                 then jsonb_build_object('exemption_reason',
                        public.vat_zero_exemption_reason(p_workspace_id, v_tp))
                 else '{}'::jsonb end
         order by g.pct desc, g.cat), '[]'::jsonb)
    into v_vat_totals
    from (
      select (l ->> 'vat_percent')::numeric as pct, l ->> 'vat_category' as cat,
             sum((l #>> '{commercial,amounts,gross_minor}')::bigint)::int as gross,
             sum((l #>> '{commercial,amounts,net_minor}')::bigint)::int as net
        from jsonb_array_elements(v_lines) l group by 1, 2) g;

  v_parties := jsonb_build_object(
    'seller', jsonb_build_object(
      'name', v_ws.name,
      'site', coalesce(v_site.name, ''),
      'site_id', v_site.id,
      'site_default', coalesce(v_site.is_default, true),
      'street', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.street
                       else coalesce(nullif(v_ws.street, ''), coalesce(v_ws.address, '')) end,
      'city', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.city else coalesce(v_ws.city, '') end,
      'postal_code', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.postal_code else coalesce(v_ws.postal_code, '') end,
      'country', case when v_site.id is not null and not v_site.is_default and v_site.country_code <> '' then v_site.country_code else v_ws.country_code end,
      'vat_id', case when v_site.id is not null and not v_site.is_default and v_site.vat_id <> '' then v_site.vat_id else coalesce(v_ws.vat_id, '') end,
      'legal_id', case when v_site.id is not null and not v_site.is_default and v_site.legal_id <> '' then v_site.legal_id else coalesce(v_ws.legal_id, '') end,
      'vat_regime', v_regime,
      'tax_exemption_reason',
        case when v_site.id is not null and not v_site.is_default and v_site.tax_exemption_reason <> '' then v_site.tax_exemption_reason
             else coalesce(v_ws.tax_exemption_reason, '') end)
      || public.workspace_einvoice_address(p_workspace_id)
      -- #4736: an invoice made from a sales order names the order's reference (BT-14)
      || coalesce((select jsonb_build_object('order', o.reference) from public.customer_orders o
                    where o.workspace_id = p_workspace_id and o.id = p_draft.origin_order_id and o.reference is not null),
                  '{}'::jsonb),
    'buyer', (v_buyer || jsonb_build_object(
      'reference', left(btrim(coalesce(p_draft.buyer_reference, '')), 120),
      'order', left(btrim(coalesce(p_draft.purchase_order, '')), 120)))
      || public.member_einvoice_address(v_subject.id));

  v_essentials := public.invoice_essentials_missing(p_workspace_id, v_subject.id, v_parties, v_vat_totals);
  if v_capacity_unknown then v_essentials := array_append(v_essentials, 'buyer_capacity_unknown'::text); end if;
  if public.feature_effective(p_workspace_id, 'viesVerification')
     and v_treatment not in ('domestic', 'reverse_charge', 'export', 'exempt')
     and v_reverse_charge
     and not exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' in ('G', 'E')) then
    v_essentials := array_remove(v_essentials, 'vat_treatment_unreviewed'::text);
    if not public.member_vies_verified(v_subject.id, coalesce(v_buyer ->> 'vat_id', '')) then
      v_essentials := array_append(v_essentials, 'vies_unverified'::text);
    end if;
  end if;
  -- the workspace's policy may send this amount for approval: not bypassed here
  if public.validation_requires(p_workspace_id, 'invoice_issue', v_total::int) then
    v_essentials := array_append(v_essentials, 'approval_required'::text);
  end if;
  if cardinality(v_essentials) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_essentials, ',');
  end if;

  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;
  -- a guest who buys has no profile here: the business issues to them in its own name, never an invoice without an issuer
  if not found then
    v_issuer_name := v_ws.name;
  end if;
  v_number := public.next_document_number(p_workspace_id, 'invoice');
  v_id := gen_random_uuid();
  -- #4162: a line an integer reader cannot state truly carries its measure in its legacy label, in the language and
  -- format locale this invoice is frozen in (0753)
  v_lines := public.invoice_legacy_line_labels(v_lines,
    public.invoice_issue_format_locale(p_workspace_id, v_subject.id, v_parties, v_issued));
  -- the signature of algorithm 7, over the same facts; a standalone invoice has no period
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_subject.id::text,
      v_buyer ->> 'name', coalesce(v_buyer ->> 'street', ''), v_ws.name,
      case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_ws.address, '') end, v_issuer_name,
      null::text, v_lines::text, v_total::text, v_ws.currency_code,
      v_issued::date::text, '', '', '',
      v_parties::text, v_vat_totals::text, 'full'),
      'UTF8'), 'sha256'), 'hex');

  perform set_config('deskilo.document_terms', coalesce(p_draft.payment_term_profile_id::text, ''), true);
  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo, source, service_date, due_on)
  values
    (v_id, p_workspace_id, v_subject.id, p_actor.id, v_number, null,
     p_draft.service_date::text, v_lines, v_total::int, v_ws.currency_code,
     v_buyer ->> 'name', coalesce(v_buyer ->> 'street', ''), v_ws.name,
     case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_ws.address, '') end, v_issuer_name, v_signature,
     null, '', null, v_parties, v_vat_totals,
     'full', 7, 'standalone', p_draft.service_date, p_draft.due_on);
  perform set_config('deskilo.document_terms', '', true);
  update public.standalone_invoice_drafts
     set status = 'issued', issued_invoice_id = v_id
   where id = p_draft.id;
  return v_id;
end $fn$;
revoke execute on function public.standalone_invoice_issue_core(uuid, public.members, public.standalone_invoice_drafts)
  from public, anon, authenticated;

-- A credit note of the whole of [p_invoice_id], issued by [p_actor] under [p_request_id], or the one that request issued
-- before; the issuer is named by their profile, else as the business is named on the invoice it corrects.
-- restates 1186: 4 of 106 lines change
create or replace function public.invoice_credit_note_whole_core(p_workspace_id uuid, p_invoice_id uuid, p_actor public.members,
  p_request_id uuid)
returns uuid language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_inv public.invoices;
  v_digest text;
  v_id uuid;
  v_number text;
  v_lines jsonb;
  v_total bigint;
  v_seller_country text;
  v_vat_totals jsonb;
  v_issuer_name text;
  v_signature text;
  v_issued timestamptz := now();
begin
  v_digest := encode(sha256(convert_to(jsonb_build_object('invoice_id', p_invoice_id, 'whole', true)::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest);
  if v_id is not null then
    return v_id;
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_inv from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id for update;
  if v_inv.id is null or v_inv.source <> 'standalone' or v_inv.total_cents <= 0 or v_inv.credit_of_invoice_id is not null
     or v_inv.voided_at is not null
     or exists (select 1 from public.invoices c where c.workspace_id = p_workspace_id and c.credit_of_invoice_id = p_invoice_id
                                                  and c.voided_at is null) then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'not_creditable';
  end if;
  select coalesce(sum((l #>> '{commercial,amounts,gross_minor}')::bigint), 0) into v_total from jsonb_array_elements(v_inv.lines) l;
  -- each line whole, negated, naming the line it credits
  select jsonb_agg(l
           || jsonb_build_object('amount_cents', -(l #>> '{commercial,amounts,gross_minor}')::bigint)
           || jsonb_build_object('commercial', (l -> 'commercial') || jsonb_build_object(
                'line_id', md5('invoice_credit_line:' || p_request_id::text || ':' || (l #>> '{commercial,line_id}'))::uuid,
                'credits_line_id', l #>> '{commercial,line_id}',
                'amounts', (l #> '{commercial,amounts}') || jsonb_build_object(
                  'net_minor', (-(l #>> '{commercial,amounts,net_minor}')::bigint)::text,
                  'tax_minor', (-(l #>> '{commercial,amounts,tax_minor}')::bigint)::text,
                  'gross_minor', (-(l #>> '{commercial,amounts,gross_minor}')::bigint)::text)))
           order by o)
    into v_lines
    from jsonb_array_elements(v_inv.lines) with ordinality as x(l, o);
  select * into v_inv from public.invoices i where i.id = p_invoice_id;
  v_seller_country := coalesce(nullif(v_inv.parties #>> '{seller,country}', ''),
                               (select w.country_code from public.workspaces w where w.id = p_workspace_id), '');
  -- the breakdown is the sum of the credit's lines per rate and category, with the invoice's own exemption wording
  select coalesce(jsonb_agg(jsonb_build_object(
           'percent', g.pct, 'category', g.cat,
           'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net)
         || public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net,
           coalesce((v_inv.lines #>> '{0,commercial,tax_facts,tax_point}')::date, v_inv.service_date))
         || coalesce((select jsonb_build_object('exemption_reason', t ->> 'exemption_reason')
                        from jsonb_array_elements(v_inv.vat_totals) t
                       where (t ->> 'percent')::numeric = g.pct and t ->> 'category' = g.cat
                         and coalesce(t ->> 'exemption_reason', '') <> '' limit 1), '{}'::jsonb)
         order by g.pct desc, g.cat), '[]'::jsonb)
    into v_vat_totals
    from (
      select (l ->> 'vat_percent')::numeric as pct, l ->> 'vat_category' as cat,
             sum((l #>> '{commercial,amounts,gross_minor}')::bigint)::int as gross,
             sum((l #>> '{commercial,amounts,net_minor}')::bigint)::int as net
        from jsonb_array_elements(v_lines) l group by 1, 2) g;
  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;
  -- no profile behind the acting record (a guest's purchase): the business's name as the corrected invoice froze it
  if not found then
    v_issuer_name := v_inv.workspace_name;
  end if;
  -- #2356's rule: a credit note takes the series the owner set up for it
  v_number := public.next_document_number(p_workspace_id,
    case when public.feature_effective(p_workspace_id, 'numberSequences')
              and exists (select 1 from public.number_sequences s
                           where s.workspace_id = p_workspace_id and s.journal = 'credit_note')
         then 'credit_note' else 'invoice' end);
  v_id := gen_random_uuid();
  v_lines := public.invoice_legacy_line_labels(v_lines,
    public.invoice_issue_format_locale(p_workspace_id, v_inv.member_id, v_inv.parties, v_issued));
  -- algorithm 7, over the facts verify_invoice_signature reads back
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_inv.member_id::text,
      v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
      coalesce(v_inv.workspace_address, ''), v_issuer_name,
      null::text, v_lines::text, (-v_total)::text, v_inv.currency,
      v_issued::date::text, '', '', '',
      v_inv.parties::text, v_vat_totals::text, 'full'),
      'UTF8'), 'sha256'), 'hex');
  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo, source, service_date, due_on, credit_of_invoice_id, issued_at)
  values
    (v_id, p_workspace_id, v_inv.member_id, p_actor.id, v_number, null,
     v_inv.title, v_lines, (-v_total)::int, v_inv.currency,
     v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
     v_inv.workspace_address, v_issuer_name, v_signature,
     null, '', null, v_inv.parties, v_vat_totals,
     'full', 7, 'standalone', v_inv.service_date, public.workspace_today(p_workspace_id), p_invoice_id, v_issued);
  perform public.invoice_credit_goods_return(p_workspace_id, p_actor.id, p_invoice_id, v_id);
  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id, subject_invoice_id)
  values (p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest, 'applied', v_id, p_invoice_id);
  return v_id;
end;
$fn$;
revoke execute on function public.invoice_credit_note_whole_core(uuid, uuid, public.members, uuid)
  from public, anon, authenticated;

-- ── 4. who buys ───────────────────────────────────────────────────────────────────────────────────────────────────────
-- The private read of a business's booking rules, for the class commands: also whether it sells to guests.
-- restates 1236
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
      'sessions.class_max_unpaid_purchases', 'sessions.class_rehold_cooldown_minutes',
      'sessions.guest_purchases']) then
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

-- Who buys in [p_workspace] as [p_account]: their active member record, else, where the business sells to guests, their
-- guest record (told apart by its empty user_id); an empty record when they have none. Read only by the class commands.
-- restates 1236
create or replace function public.class_buyer_of(p_workspace uuid, p_account uuid)
returns public.members language plpgsql stable security definer set search_path = public as $fn$
declare
  v_m public.members;
begin
  select * into v_m from public.members m
   where m.workspace_id = p_workspace and m.user_id = p_account and m.status = 'active';
  if v_m.id is null and public.session_rule_setting(p_workspace, 'sessions.guest_purchases') = 'true'::jsonb then
    select * into v_m from public.members m where m.id = public.class_guest_of(p_workspace, p_account);
  end if;
  return v_m;
end;
$fn$;
revoke execute on function public.class_buyer_of(uuid, uuid) from public, anon, authenticated;

-- What the signed-in person may buy for the class [p_session] of [p_workspace]. A guest is offered the passes where the
-- business sells to guests, with the details an invoice would name them by ('guest', 'buyer'), to confirm before buying.
-- restates 1236
create or replace function public.class_buy_offer_v1(p_workspace uuid, p_session uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  actor uuid := public.class_account_v1();
  v_member public.members := public.class_buyer_of(p_workspace, actor);
  v_guest boolean := v_member.user_id is null;
  -- a guest's own purchases stay readable after the business stops selling to guests: they may still owe or be owed
  v_who uuid := coalesce(v_member.id, public.class_guest_of(p_workspace, actor));
  v_open boolean := not v_guest
    or coalesce(public.session_rule_setting(p_workspace, 'sessions.guest_purchases') = 'true'::jsonb, false);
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
  -- nothing on sale to an account that is no member unless the business sells to guests: class_buy_v1 refuses it
  v_sellable := coalesce(v_s.offered_price_minor, 0) > 0 and public.feature_effective(p_workspace, 'sessionPasses')
    and v_open
    and public.feature_effective(p_workspace, 'standaloneInvoicing') and public.feature_effective(p_workspace, 'invoiceCreditNotes');
  return jsonb_build_object(
    'seller', v_ws.name, 'session_id', v_s.id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at,
    'service', (select sv.name from public.services sv where sv.id = v_s.service_id),
    'price_minor', v_s.offered_price_minor, 'currency', v_s.currency,
    'cancel_hours', (public.session_booking_rules(p_workspace, v_s.service_id) ->> 'cancel_hours')::int,
    'hold_minutes', (public.session_rule_setting(p_workspace, 'sessions.appointment_hold_minutes') #>> '{}')::int,
    'covered', v_open and v_who is not null and public.session_entitlement_covers(p_workspace, v_who, v_s.id),
    -- who the invoice will name: a guest confirms it before buying. Their last confirmed details, else their own profile
    'guest', v_guest,
    'buyer', case when v_guest and v_sellable then public.billing_party_clean(coalesce(
       public.billing_party_buyer(p_workspace, v_who), (select to_jsonb(pr) from public.profiles pr where pr.id = actor))) end,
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

-- ── 5. buying a place ─────────────────────────────────────────────────────────────────────────────────────────────────
-- One function, not two overloads: a call that names four parameters reaches the one with the default.
drop function if exists public.class_buy_v1(uuid, uuid, uuid, uuid);
-- Buys a place in the class [p_session] of [p_workspace] under [p_request_id]: booked at once when it is free or something
-- the person holds pays for it, else held while the pass [p_product] is paid. [p_buyer] is who the invoice names, as a
-- guest confirmed it (the fields of a billing party); a member's own profile names them and it is ignored.
-- restates 1236: 86 of 196 lines change
create or replace function public.class_buy_v1(p_workspace uuid, p_request_id uuid, p_session uuid, p_product uuid,
  p_buyer jsonb default null)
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
  v_guest boolean;
  v_buyer jsonb;
  v_missing text[];
begin
  if p_request_id is null or p_session is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'a purchase names its request and its class');
  end if;
  v_who := public.class_buyer_of(p_workspace, actor);
  v_guest := v_who.user_id is null;
  -- a guest's calls one after the other, under the lock class_reserve_v1 takes, and who they are read again under it:
  -- two calls at once find or make one guest record
  if v_guest then
    perform pg_advisory_xact_lock(hashtextextended('class:'||p_workspace::text||actor::text,0));
    v_who := public.class_buyer_of(p_workspace, actor);
    v_guest := v_who.user_id is null;
  end if;
  -- an account that is no member buys only where the business sells to guests; refused before anything is written
  if v_guest and not coalesce(public.session_rule_setting(p_workspace, 'sessions.guest_purchases') = 'true'::jsonb, false) then
    perform public.refuse('DKO08', '{"reason": "guest_purchase_off"}'::jsonb, 'this business sells passes to its members only');
  end if;
  -- a guest acts for themselves alone: v_who is the record keyed to their own account, never one they name
  if not v_guest and not public.session_may_act_for(p_workspace, v_who.id) then
    perform public.refuse('DKN01', null, 'not allowed to book for this person');
  end if;
  -- the details a guest confirmed belong to the request; a member's purchase reads their own profile and ignores them
  v_buyer := case when v_guest then public.billing_party_clean(p_buyer) end;
  v_done := public.session_request_begin(p_workspace, p_request_id, 'book',
    md5(concat_ws('|', 'class_buy', actor, p_session, coalesce(p_product::text, 'none'), md5(v_buyer::text))));
  if v_done is not null then
    return v_done;
  end if;
  -- a first purchase or booking here: the record class_reserve_v1 makes for a guest, for a class open to them only
  if v_who.id is null then
    if not exists (select 1 from public.sessions s where s.workspace_id = p_workspace and s.id = p_session
                                                     and public.class_visible_v1(s)) then
      perform public.refuse('DKN01', null, 'this class is not open to you');
    end if;
    insert into public.members (workspace_id, user_id, status, origin, subscription_pct, overage_policy, managed_name)
    values (p_workspace, null, 'exited', 'guest', 0, 'blocked', 'Guest ' || left(gen_random_uuid()::text, 8))
    returning * into v_who;
    insert into public.class_guest_keys (workspace_id, account_id, member_id) values (p_workspace, actor, v_who.id);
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
  if v_guest then
    -- who the invoice names, complete before anything is held: no place is kept for a sale that cannot be invoiced
    v_missing := array_remove(array[
      case when coalesce(v_buyer ->> 'company', '') = '' and coalesce(v_buyer ->> 'first_name', '') = ''
                and coalesce(v_buyer ->> 'last_name', '') = '' then 'name' end,
      case when coalesce(v_buyer ->> 'street', '') = '' then 'street' end,
      case when coalesce(v_buyer ->> 'city', '') = '' then 'city' end,
      case when coalesce(v_buyer ->> 'country_code', '') !~ '^[A-Za-z]{2}$' then 'country' end], null);
    if cardinality(v_missing) > 0 then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'buyer_incomplete', 'missing', to_jsonb(v_missing)),
                            'an invoice names its buyer, their address and country');
    end if;
    -- an invoice is made out to a customer, not to a guest record. The two markers name this one record and are gone
    -- right after the update; the record keeps no login and no right (members_customer_frozen, members_return_guard)
    if v_who.status = 'exited' then
      perform set_config('deskilo.guest_customer', v_who.id::text, true);
      perform set_config('deskilo.member_return', v_who.id::text, true);
      update public.members set status = 'customer' where id = v_who.id returning * into v_who;
      perform set_config('deskilo.guest_customer', '', true);
      perform set_config('deskilo.member_return', '', true);
      -- numbered as every billing customer is: the books name an account by it
      update public.members set member_number = public.next_document_number(p_workspace, 'member')
       where id = v_who.id and member_number = '';
    end if;
    -- the name, the address and the tax number as confirmed, one left empty included, so an invoice never mixes two
    -- identities; the revision moves only when something changed, so a manager's open edit is not refused for nothing
    insert into public.billing_parties as b (member_id, workspace_id, courtesy, first_name, last_name, company, street,
                                             postal_code, city, subdivision, country_code, vat_id, legal_id, email, phone)
    values (v_who.id, p_workspace, coalesce(v_buyer ->> 'courtesy', ''), coalesce(v_buyer ->> 'first_name', ''),
            coalesce(v_buyer ->> 'last_name', ''), coalesce(v_buyer ->> 'company', ''), v_buyer ->> 'street',
            coalesce(v_buyer ->> 'postal_code', ''), v_buyer ->> 'city', coalesce(v_buyer ->> 'subdivision', ''),
            upper(v_buyer ->> 'country_code'), coalesce(v_buyer ->> 'vat_id', ''), coalesce(v_buyer ->> 'legal_id', ''),
            coalesce(v_buyer ->> 'email', ''), coalesce(v_buyer ->> 'phone', ''))
    on conflict (member_id) do update
       set courtesy = excluded.courtesy, first_name = excluded.first_name, last_name = excluded.last_name,
           company = excluded.company, street = excluded.street, postal_code = excluded.postal_code, city = excluded.city,
           subdivision = excluded.subdivision, country_code = excluded.country_code, vat_id = excluded.vat_id,
           legal_id = coalesce(v_buyer ->> 'legal_id', b.legal_id), email = coalesce(v_buyer ->> 'email', b.email),
           phone = coalesce(v_buyer ->> 'phone', b.phone), revision = b.revision + 1
     where (b.courtesy, b.first_name, b.last_name, b.company, b.street, b.postal_code, b.city, b.subdivision,
            b.country_code, b.vat_id, b.legal_id, b.email, b.phone)
           is distinct from
           (excluded.courtesy, excluded.first_name, excluded.last_name, excluded.company, excluded.street,
            excluded.postal_code, excluded.city, excluded.subdivision, excluded.country_code, excluded.vat_id,
            coalesce(v_buyer ->> 'legal_id', b.legal_id), coalesce(v_buyer ->> 'email', b.email),
            coalesce(v_buyer ->> 'phone', b.phone));
    -- the account reads and pays this customer's invoices through one live grant, as an invited customer does; one
    -- revoked earlier stays revoked and the new purchase gives a new one. The lock is billing_access_accept_v1's.
    perform pg_advisory_xact_lock(hashtextextended(
      'billing_access:' || p_workspace::text || ':' || v_who.id::text || ':' || actor::text, 0));
    insert into public.billing_access_grants (workspace_id, financial_subject_id, request_id, inviter_user_id,
                                              principal_user_id, accepted_at)
    select p_workspace, v_who.id, gen_random_uuid(), actor, actor, now()
     where not exists (select 1 from public.billing_access_grants g
                        where g.workspace_id = p_workspace and g.financial_subject_id = v_who.id
                          and g.principal_user_id = actor and g.revoked_at is null);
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
revoke execute on function public.class_buy_v1(uuid, uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.class_buy_v1(uuid, uuid, uuid, uuid, jsonb) to authenticated;

-- ── 6. the holds end ──────────────────────────────────────────────────────────────────────────────────────────────────
-- Every held purchase whose hold has ended is let go, once each; how many were, and how many failed and are tried again at
-- the next run.
-- restates 1236
create or replace function public.session_place_purchase_holds_tick()
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_id uuid;
  v_lapsed int := 0;
  v_failed int := 0;
begin
  for v_id in select d.id from public.session_place_purchases d where d.state = 'held' and d.hold_until <= now()
               order by d.hold_until, d.id
  loop
    -- each hold in its own block: one that cannot be let go stays held for the next minute's run and never keeps the
    -- holds of other people, or of other businesses, from ending
    begin
      if public.session_place_purchase_lapse(v_id, false) then
        v_lapsed := v_lapsed + 1;
      end if;
    -- a refusal (every DK code), a broken constraint or a value that does not fit belongs to this hold alone. A deadlock
    -- or a server short of memory is no fault of the hold: it ends the run, and the next minute tries them all again
    exception when sqlstate 'DK000' or plpgsql_error or integrity_constraint_violation or data_exception
                or insufficient_privilege then
      v_failed := v_failed + 1;
      raise warning 'class place purchase % could not be let go: %', v_id, sqlstate;
    end;
  end loop;
  return jsonb_build_object('holds_lapsed', v_lapsed, 'holds_failed', v_failed);
end;
$fn$;
revoke execute on function public.session_place_purchase_holds_tick() from public, anon, authenticated;
grant execute on function public.session_place_purchase_holds_tick() to service_role;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1265);
