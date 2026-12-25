-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (keys are added to the answers of the setup guide, none is taken away; an app of the last release reads what it read)
--
-- The setup guide knows what is usual and what comes first.
--
--   * workspace_setup_status, version 9: every step says its "value". "missing": it is not ready, or it is the fees and
--     nobody has said yet what anything costs. "usual": it is ready with what every new business starts with, and
--     nobody has said yes to that. "set": a person changed it or keeps it. Null for a step that does not apply.
--   * setup_usual_steps: which steps still hold the start, compared by value with the place that writes the start.
--     default_fee_bands is that place for the fees; the trigger that seeds them reads it too.
--   * A person keeps the usual value of a step with acknowledge_setup_step and takes that back with
--     clear_setup_step_acknowledgement. It counts for everybody who configures the business. Only a yes given while the
--     step was ready counts: a step set aside for later is not a yes to its values. An assistant cannot say it.
--   * The step for the fees applies to an association that charges its members, too: it has no places.
--   * setup_first_goal: the first thing a business of this kind wants to have done (an invoice, a class booked, a place
--     booked) and has the function for, the one or two steps before it, how many of them a person set, and whether it has
--     happened. The table of the goals is setup_goal_table, generated from the app's. workspace_setup_status carries it as
--     first_goal.
--   * get_setup_status: an assistant reads the value of each step and the first goal, and its next step leads there.
-- Refusals: as before (DKN01 without manageConfiguration, 22023 for a step with nothing to set aside or to keep).

-- the fees every new business starts with, by the share of the month
create or replace function public.default_fee_bands()
returns table (from_pct int, to_pct int, fee_cents int, overage_fee_cents int)
language sql immutable set search_path = public as $fn$
  values (0, 25, 0, 1500), (25, 50, 15000, 800), (50, 100, 25000, 0)
$fn$;
revoke execute on function public.default_fee_bands() from public, anon, authenticated;

-- restates 0015
CREATE OR REPLACE FUNCTION public.seed_default_plans()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
  select new.id, d.from_pct, d.to_pct, d.fee_cents, d.overage_fee_cents from public.default_fee_bands() d;
  return new;
end;
$function$;
revoke execute on function public.seed_default_plans() from public, anon, authenticated;

-- what the column [p_column] of the table [p_table] holds when nobody writes it, read from the table itself
create or replace function public.column_start_value(p_table regclass, p_column text)
returns jsonb language plpgsql stable set search_path = public as $fn$
declare
  v_expression text;
  v_value jsonb;
begin
  select pg_get_expr(d.adbin, d.adrelid) into v_expression
    from pg_attribute a join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
   where a.attrelid = p_table and a.attname = p_column and not a.attisdropped;
  if v_expression is null then return null; end if;
  execute 'select to_jsonb(' || v_expression || ')' into v_value;
  return v_value;
end;
$fn$;
revoke execute on function public.column_start_value(regclass, text) from public, anon, authenticated;

-- the steps of the guide whose stored values are still the ones every new business starts with; whether a step is ready,
-- and whether a person keeps those values, is for the caller to know
create or replace function public.setup_usual_steps(p_workspace_id uuid)
returns text[] language sql stable security definer set search_path = public as $fn$
  select array_remove(array[
    -- the creation wrote country, currency and time zone: right as a rule, but nobody has looked at them here
    'basics',
    case when w.booking_rules -> 'open_weekdays' = public.column_start_value('public.workspaces', 'booking_rules') -> 'open_weekdays'
          and not w.booking_rules ?| array['work_start_minutes', 'half_boundary_minutes', 'work_end_minutes', 'half_day_hours', 'full_day_hours']
         then 'hours' end,
    case when w.subscription_levels = public.column_start_value('public.workspaces', 'subscription_levels')
          and not exists (
            (select b.from_pct, b.to_pct, b.fee_cents, b.overage_fee_cents from public.fee_bands b where b.workspace_id = w.id
             except select d.from_pct, d.to_pct, d.fee_cents, d.overage_fee_cents from public.default_fee_bands() d)
            union all
            (select d.from_pct, d.to_pct, d.fee_cents, d.overage_fee_cents from public.default_fee_bands() d
             except select b.from_pct, b.to_pct, b.fee_cents, b.overage_fee_cents from public.fee_bands b where b.workspace_id = w.id))
         then 'pricing' end,
    case when not exists (select 1 from public.number_sequences s cross join lateral public.number_sequence_defaults(s.journal) d
                           where s.workspace_id = w.id
                             and (s.prefix, s.date_part, s.reset, to_jsonb(s.suffix), to_jsonb(s.digits))
                                 is distinct from (d.prefix, d.date_part, d.reset,
                                   public.column_start_value('public.number_sequences', 'suffix'),
                                   public.column_start_value('public.number_sequences', 'digits')))
         then 'numbering' end,
    -- Everything one creation writes carries one time: a rate or a regime written with the business has the stamp of the
    -- business, one that a person wrote or changed later has another.
    case when coalesce(w.vat_regime_confirmed_at, w.created_datetime) = w.created_datetime
          and not exists (select 1 from public.vat_rates r where r.workspace_id = w.id
                             and (r.created_datetime, r.modified_datetime) is distinct from (w.created_datetime, w.created_datetime))
         then 'vat' end,
    case when not exists (select 1 from public.validation_policies p where p.workspace_id = w.id) then 'approvals' end
  ], null)
    from public.workspaces w where w.id = p_workspace_id
$fn$;
revoke execute on function public.setup_usual_steps(uuid) from public, anon, authenticated;

-- whether the business has said what a membership or a place costs, anywhere it can say it
create or replace function public.setup_price_stored(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.fee_bands where workspace_id = p_workspace_id and (fee_cents > 0 or overage_fee_cents > 0))
      or exists (select 1 from public.packages where workspace_id = p_workspace_id and price_cents > 0)
      or exists (select 1 from public.credit_products where workspace_id = p_workspace_id and price_cents > 0)
      or exists (select 1 from public.guest_pass_offers where workspace_id = p_workspace_id and price_cents > 0)
      or exists (select 1 from public.levels where workspace_id = p_workspace_id and price_cents > 0)
      or exists (select 1 from public.offices where workspace_id = p_workspace_id and price_cents > 0)
      or exists (select 1 from public.desks where workspace_id = p_workspace_id and price_cents > 0)
$fn$;
revoke execute on function public.setup_price_stored(uuid) from public, anon, authenticated;

-- how a yes to the values of the step [p_step] is stored: the step was ready when it was given
create or replace function public.setup_step_kept_revision(p_step text)
returns text language sql immutable set search_path = public as $fn$
  select md5(p_step || ':ready')
$fn$;
revoke execute on function public.setup_step_kept_revision(text) from public, anon, authenticated;

-- the main kind the business itself said it is; the setting's default is no answer
create or replace function public.setup_main_kind(p_workspace_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select v.value #>> '{}' from public.setting_values v
   where v.scope = 'workspace' and v.workspace_id = p_workspace_id and v.key = 'business.kind' and v.valid_to is null
$fn$;
revoke execute on function public.setup_main_kind(uuid) from public, anon, authenticated;

-- the steps, as before but for one: the fees belong to a business with places and, new here, to an association that
-- charges its members, which has none (also_for)
-- restates 1356
create or replace function public.setup_step_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json$[{"id":"basics","group":"open","milestone":"bookable","route":"/setup/step/basics","evidence":"basics","feature":null,"required":true,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"hours","group":"open","milestone":"bookable","route":"/setup/step/hours","evidence":"hours","feature":null,"required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"places","group":"open","milestone":"bookable","route":"/setup/step/places","evidence":"places","feature":"placeBooking","required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"member_rights","group":"open","milestone":"bookable","route":"/setup/step/member_rights","evidence":"member_rights","feature":null,"required":true,"depends_on":[],"actor":"owner","estimate_minutes":1,"secret":false},{"id":"invite","group":"open","milestone":"bookable","route":"/setup/step/invite","evidence":"invite","feature":null,"required":false,"depends_on":["member_rights"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"pricing","group":"run","milestone":"money","route":"/setup/step/pricing","evidence":"pricing","feature":"moneyTab","also_needs":"placeBooking","also_for":{"kind":"association","needs":"subscriptionInvoices"},"required":true,"depends_on":[],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"services","group":"run","milestone":"money","route":"/setup/step/services","evidence":"services","feature":"services","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_services","group":"run","milestone":"bookable","route":"/services","evidence":"session_services","feature":"sessions","required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_practitioners","group":"run","milestone":"bookable","route":"/sessions/practitioners","evidence":"session_practitioners","feature":"sessions","required":true,"depends_on":["session_services"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_rooms","group":"run","milestone":"bookable","route":"/sessions/rooms","evidence":"session_rooms","feature":"sessions","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"session_timetable","group":"run","milestone":"bookable","route":"/sessions/timetable","evidence":"session_timetable","feature":"sessions","required":true,"depends_on":["session_practitioners"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"session_passes","group":"run","milestone":"money","route":"/sessions/products","evidence":"session_passes","feature":"sessionPasses","required":false,"depends_on":["session_services"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_rules","group":"run","milestone":"bookable","route":"/services","evidence":"manual","feature":"sessions","required":false,"depends_on":["session_services"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"shared_roles","group":"run","milestone":"bookable","route":"/sessions/practitioners","evidence":"shared_roles","feature":"sessions","required":false,"depends_on":["session_practitioners"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"shared_room","group":"run","milestone":"bookable","route":"/sessions/rooms","evidence":"shared_room","feature":"sessions","also_needs":"placeBooking","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"space_rental","group":"run","milestone":"money","route":"/money/space-rental","evidence":"space_rental","feature":"spaceRental","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"payment_methods","group":"run","milestone":"money","route":"/setup/step/payment_methods","evidence":"payment_methods","feature":"moneyTab","required":true,"depends_on":["pricing"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"online_payments","group":"run","milestone":"money","route":"/setup/step/online_payments","evidence":"online_payments","feature":"onlinePayments","required":true,"depends_on":["payment_methods"],"actor":"operator","estimate_minutes":5,"secret":true},{"id":"approvals","group":"run","milestone":"money","route":"/setup/step/approvals","evidence":"approvals","feature":null,"required":true,"depends_on":["invite"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"new_members","group":"run","milestone":"live","route":"/setup/step/new_members","evidence":"manual","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"notifications","group":"run","milestone":"live","route":"/setup/step/notifications","evidence":"manual","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"limits","group":"run","milestone":"live","route":"/setup/step/limits","evidence":"manual","feature":"bookingPolicies","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"kiosk","group":"run","milestone":"live","route":"/setup/step/kiosk","evidence":"kiosk","feature":"kioskMode","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"purchases","group":"run","milestone":"money","route":"/setup/step/purchases","evidence":"purchases","feature":"purchases","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"lease","group":"run","milestone":"money","route":"/setup/step/lease","evidence":"lease","feature":"premisesLease","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"assets","group":"run","milestone":"money","route":"/setup/step/assets","evidence":"assets","feature":"assetRegister","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"look","group":"run","milestone":"live","route":"/setup/step/look","evidence":"look","feature":"workspaceBranding","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"public_page","group":"run","milestone":"live","route":"/setup/step/public_page","evidence":"public_page","feature":"publicListings","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"client_records","group":"run","milestone":"live","route":"/setup/step/client_records","evidence":"manual","feature":"clientRecords","required":false,"depends_on":[],"actor":"owner","estimate_minutes":2,"secret":false},{"id":"employees","group":"run","milestone":"live","route":"/setup/step/employees","evidence":"manual","feature":"employees","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"legal_identity","group":"grow","milestone":"invoice","route":"/setup/step/legal_identity","evidence":"legal_identity","feature":"invoicing","required":true,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"vat","group":"grow","milestone":"invoice","route":"/setup/step/vat","evidence":"vat","feature":"vatManagement","required":true,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"numbering","group":"grow","milestone":"invoice","route":"/setup/step/numbering","evidence":"numbering","feature":"numberSequences","required":true,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"documents","group":"grow","milestone":"invoice","route":"/setup/step/documents","evidence":"documents","feature":"invoicePdfTemplate","required":false,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"einvoicing","group":"grow","milestone":"invoice","route":"/setup/step/einvoicing","evidence":"einvoicing","feature":"einvoiceCustomerDelivery","required":true,"depends_on":["legal_identity","numbering"],"actor":"owner","estimate_minutes":15,"secret":true},{"id":"accounting","group":"grow","milestone":"invoice","route":"/setup/step/accounting","evidence":"accounting","feature":"accountingBook","required":true,"depends_on":["vat"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"reminders","group":"grow","milestone":"invoice","route":"/setup/step/reminders","evidence":"reminders","feature":"dunning","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"first_booking","group":"launch","milestone":"live","route":"/reserve","evidence":"first_booking","feature":"placeBooking","required":true,"depends_on":["places","member_rights"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"recovery","group":"launch","milestone":"live","route":"/workspace-settings","evidence":"recovery","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":2,"secret":false},{"id":"assistant","group":"launch","milestone":"live","route":"/settings/assistant-setup","evidence":"assistant","feature":"mcpAccess","required":false,"depends_on":[],"actor":"operator","estimate_minutes":5,"secret":false}]$json$::jsonb;
$fn$;
revoke execute on function public.setup_step_catalogue() from public, anon;
grant execute on function public.setup_step_catalogue() to authenticated;

-- the first goals: the steps before each, the function each is about, and the order of the goals for each kind of business
create or replace function public.setup_goal_table()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"steps":{"invoice":["legal_identity","payment_methods"],"class_booking":["session_services","session_timetable"],"appointment":["session_services","session_practitioners"],"place_booking":["places","pricing"],"membership_fee":["pricing","invite"]},"needs":{"invoice":"invoicing","class_booking":"sessions","appointment":"sessionAppointments","place_booking":"placeBooking","membership_fee":"subscriptionInvoices"},"order":{"coworking":["place_booking","membership_fee","invoice"],"studio":["class_booking","appointment","invoice"],"practice":["appointment","class_booking","invoice"],"salon":["appointment","class_booking","invoice"],"freelancer":["invoice"],"shop":["invoice"],"service":["invoice"],"association":["membership_fee","invoice","place_booking"]},"usual_order":["place_booking","class_booking","appointment","invoice","membership_fee"]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_goal_table() from public, anon, authenticated;

-- whether somebody was booked in a session: an appointment with [p_appointment], else a class. A place on a waiting list
-- or one held for a payment is not booked yet.
create or replace function public.setup_session_booked(p_workspace_id uuid, p_appointment boolean)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1 from public.session_bookings b join public.sessions s on s.id = b.session_id
     where b.workspace_id = p_workspace_id and b.state in ('booked', 'attended', 'no_show')
       and (s.origin = 'appointment') = p_appointment
       and not public.is_sample_record('members', b.member_id))
$fn$;
revoke execute on function public.setup_session_booked(uuid, boolean) from public, anon, authenticated;

-- whether the goal [p_goal] has happened in the business; [p_steps] are its steps as the guide shows them. Sample data
-- are people and what they do, so what was written for a sample person does not count.
create or replace function public.setup_goal_reached(p_workspace_id uuid, p_goal text, p_steps jsonb)
returns boolean language sql stable security definer set search_path = public as $fn$
  select case p_goal
    -- a draft is kept elsewhere, so every row is an issued document; a credit note is no first invoice
    when 'invoice' then exists (
      select 1 from public.invoices i
       where i.workspace_id = p_workspace_id and i.credit_of_invoice_id is null
         and not coalesce(public.is_sample_record('members', i.member_id), false))
    when 'membership_fee' then exists (
      select 1 from public.invoices i cross join lateral jsonb_array_elements(i.lines) l
       where i.workspace_id = p_workspace_id and i.credit_of_invoice_id is null and i.member_id is not null
         and l ->> 'kind' = 'subscription' and (l ->> 'amount_cents')::bigint > 0
         and not coalesce(public.is_sample_record('members', i.member_id), false))
    when 'place_booking' then exists (
      select 1 from jsonb_array_elements(p_steps) s where s ->> 'step' = 'first_booking' and s ->> 'state' = 'ready')
    when 'class_booking' then public.setup_session_booked(p_workspace_id, false)
    when 'appointment' then public.setup_session_booked(p_workspace_id, true)
    else false end
$fn$;
revoke execute on function public.setup_goal_reached(uuid, text, jsonb) from public, anon, authenticated;

-- the first goal of a business with the steps [p_steps]: the first of its kind's order whose function is on and that has
-- a step that applies; null when none is
create or replace function public.setup_first_goal(p_workspace_id uuid, p_steps jsonb)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with goals as (
    select g.goal, g.rank, t.v -> 'needs' ->> g.goal as needs,
           (select jsonb_agg(s -> 'step' order by x.i) from jsonb_array_elements_text(t.v -> 'steps' -> g.goal) with ordinality x(id, i)
              join jsonb_array_elements(p_steps) s on s ->> 'step' = x.id and s ->> 'state' <> 'not_applicable') as steps
      from (select public.setup_goal_table() as v) t
     cross join lateral jsonb_array_elements_text(coalesce(t.v -> 'order' -> public.setup_main_kind(p_workspace_id), t.v -> 'usual_order'))
       with ordinality g(goal, rank)
  )
  select jsonb_build_object('goal', g.goal, 'steps', g.steps,
           'done', (select count(*) from jsonb_array_elements(p_steps) s where g.steps ? (s ->> 'step') and s ->> 'value' = 'set'),
           'reached', public.setup_goal_reached(p_workspace_id, g.goal, p_steps))
    from goals g where g.steps is not null and public.feature_effective(p_workspace_id, g.needs) order by g.rank limit 1
$fn$;
revoke execute on function public.setup_first_goal(uuid, jsonb) from public, anon, authenticated;

-- the step that leads to the first goal of the answer [p_status] of the guide: the first of its steps nobody has set
-- yet, or, where that one waits for another, the one it waits for. Null once the goal is reached or its steps are set;
-- a step set aside for later is left alone. The app's SetupStatus.nextStep follows the same rule.
create or replace function public.setup_goal_next_step(p_status jsonb)
returns text language sql stable set search_path = public as $fn$
  with recursive steps as (
    select s, s ->> 'step' as id from jsonb_array_elements(p_status -> 'steps') s
  ), way(goal_rank, id, depth) as (
    select x.i, x.id, 0 from jsonb_array_elements_text(p_status -> 'first_goal' -> 'steps') with ordinality x(id, i)
      join steps on steps.id = x.id
     where not (p_status -> 'first_goal' ->> 'reached')::boolean
       and s ->> 'value' is distinct from 'set' and s ->> 'state' <> 'deferred'
    union all
    select way.goal_rank, s -> 'blocked_by' ->> 0, way.depth + 1 from way join steps on steps.id = way.id
     where s ->> 'state' = 'blocked' and way.depth < 40
  )
  select way.id from way join steps on steps.id = way.id
   where s ->> 'state' in ('needs_configuration', 'ready') order by way.goal_rank, way.depth limit 1
$fn$;
revoke execute on function public.setup_goal_next_step(jsonb) from public, anon, authenticated;

-- restates 1113: 22 of 198 lines change
CREATE OR REPLACE FUNCTION public.workspace_setup_status(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w public.workspaces;
  v_sections jsonb;
  v_local jsonb;
  v_evidence jsonb;
  v_steps jsonb := '[]'::jsonb;
  v_state jsonb := '{}'::jsonb;
  v_step jsonb;
  v_applies boolean;
  v_ready boolean;
  v_acknowledged boolean;
  v_status text;
  v_reason text;
  v_blocked jsonb;
  v_required boolean;
  v_milestones jsonb := '[]'::jsonb;
  v_m text;
  v_kept boolean;
  v_usual text[] := public.setup_usual_steps(p_workspace_id);
  v_priced boolean := public.setup_price_stored(p_workspace_id);
  v_kind text := public.setup_main_kind(p_workspace_id);
  v_order text[] := array['bookable', 'money', 'invoice', 'live'];
  v_rank int;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace sees how ready it is' using errcode = 'DKN01';
  end if;
  select * into w from public.workspaces where id = p_workspace_id;
  v_sections := public.workspace_readiness(p_workspace_id);
  v_local := public.workspace_local_readiness(p_workspace_id);

  -- Each detector: the section's own state where readiness already knows,
  -- the workspace's rows where it does not.
  v_evidence := jsonb_build_object(
    'basics', coalesce(w.timezone, '') <> '' and coalesce(w.currency_code, '') <> '',
    'hours', exists (select 1 from jsonb_array_elements(v_sections) s
                      where s->>'section' = 'region_rules' and s->>'state' = 'ready'),
    'places', exists (select 1 from jsonb_array_elements(v_sections) s
                       where s->>'section' = 'resources' and s->>'state' = 'ready'),
    'member_rights', exists (select 1 from jsonb_array_elements(v_sections) s
                              where s->>'section' = 'member_permissions' and s->>'state' = 'ready'),
    'invite', exists (select 1 from jsonb_array_elements(v_sections) s
                       where s->>'section' = 'invitations' and s->>'state' = 'ready'),
    'pricing', exists (select 1 from jsonb_array_elements(v_sections) s
                        where s->>'section' = 'pricing' and s->>'state' = 'ready'),
    'services', exists (select 1 from public.services where workspace_id = p_workspace_id and active),
    -- #3641 the sessions a business gives: a service offered as one, who gives it with weekly hours, a room, the
    -- weekly timetable and the passes it sells
    'session_services', exists (select 1 from public.services where workspace_id = p_workspace_id and active
                                  and offered_as is not null),
    'session_practitioners', exists (select 1 from public.session_practitioners p
                                       where p.workspace_id = p_workspace_id and p.retired_at is null
                                         and exists (select 1 from public.session_practitioner_hours h
                                                      where h.practitioner_id = p.id and h.available)),
    'session_rooms', exists (select 1 from public.session_rooms where workspace_id = p_workspace_id and retired_at is null),
    'session_timetable', exists (select 1 from public.session_timetable_entries
                                   where workspace_id = p_workspace_id and retired_at is null)
                         or exists (select 1 from public.sessions where workspace_id = p_workspace_id
                                      and state = 'scheduled' and starts_at > now()),
    'session_passes', exists (select 1 from public.session_entitlement_products
                                where workspace_id = p_workspace_id and active and unit = 'session'),
    -- #4690 one person in several roles: a teacher or a supplier linked to a member or to a business, and no business
    -- asked for a link still to answer
    'shared_roles', (exists (select 1 from public.session_practitioners
                               where workspace_id = p_workspace_id and retired_at is null and member_id is not null)
                     or exists (select 1 from public.suppliers where workspace_id = p_workspace_id and person_id is not null)
                     or exists (select 1 from public.party_links where workspace_id = p_workspace_id and state = 'confirmed'))
                    and not exists (select 1 from public.party_links
                                     where workspace_id = p_workspace_id and state = 'requested'),
    -- #4690 one space in several uses: a class room that is a place of the floor plan
    'shared_room', exists (select 1 from public.session_rooms
                            where workspace_id = p_workspace_id and retired_at is null and place_id is not null),
    -- #4690 a space rented out: its price by the half day or the day
    'space_rental', exists (select 1 from public.space_rental_fees
                             where workspace_id = p_workspace_id and unit in ('half_day', 'day')),
    'payment_methods', exists (select 1 from jsonb_array_elements(v_sections) s
                                where s->>'section' = 'payments' and s->>'state' = 'ready'),
    'online_payments', exists (select 1 from jsonb_array_elements(v_local) l
                                where l->>'slot' = 'payment_provider' and coalesce((l->>'filled')::boolean, false)),
    'approvals', not exists (select 1 from jsonb_array_elements(v_sections) s
                              where s->>'section' = 'roles_validation' and s->>'state' = 'needs_configuration'),
    'kiosk', exists (select 1 from public.members where workspace_id = p_workspace_id
                      and is_kiosk and status = 'active'),
    'purchases', exists (select 1 from public.suppliers where workspace_id = p_workspace_id),
    'lease', exists (select 1 from public.premises_leases where workspace_id = p_workspace_id),
    'assets', exists (select 1 from public.workspace_assets where workspace_id = p_workspace_id),
    'look', jsonb_typeof(w.branding) = 'object' and w.branding <> '{}'::jsonb,
    'public_page', exists (select 1 from public.workspace_public_pages where workspace_id = p_workspace_id),
    'legal_identity', not exists (select 1 from jsonb_array_elements(v_sections) s
                                   where s->>'section' = 'legal_identity' and s->>'state' <> 'ready'),
    'vat', exists (select 1 from public.vat_rates where workspace_id = p_workspace_id),
    'numbering', exists (select 1 from public.number_sequences where workspace_id = p_workspace_id),
    'documents', w.invoice_pdf_template is not null and w.invoice_pdf_template::text not in ('{}', 'null', '""'),
    'einvoicing', exists (select 1 from jsonb_array_elements(v_local) l
                           where l->>'slot' = 'einvoice_platform' and coalesce((l->>'filled')::boolean, false)),
    'accounting', exists (select 1 from public.book_profiles where workspace_id = p_workspace_id),
    'reminders', jsonb_typeof(w.dunning_rules) = 'object' and w.dunning_rules <> '{}'::jsonb,
    'first_booking', exists (select 1 from jsonb_array_elements(v_sections) s
                              where s->>'section' = 'first_booking' and s->>'state' = 'ready'),
    'recovery', exists (select 1 from jsonb_array_elements(v_sections) s
                         where s->>'section' = 'recovery' and s->>'state' = 'ready'),
    'assistant', exists (select 1 from jsonb_array_elements(v_sections) s
                          where s->>'section' = 'assistant' and s->>'state' = 'ready'));

  -- First pass: applies, ready, acknowledged.
  for v_step in select e from jsonb_array_elements(public.setup_step_catalogue()) e loop
    v_applies := (v_step->>'feature' is null
                  or public.feature_effective(p_workspace_id, v_step->>'feature'))
                 and (v_step->>'also_needs' is null
                  or public.feature_effective(p_workspace_id, v_step->>'also_needs')
                  or case when v_step->'also_for'->>'kind' = v_kind
                          then public.feature_effective(p_workspace_id, v_step->'also_for'->>'needs') else false end);
    v_acknowledged := exists (
      select 1 from public.readiness_acknowledgements a
       where a.installation_id = public.installation_id()
         and a.workspace_id = p_workspace_id
         and a.user_id = auth.uid()
         and a.section = v_step->>'id');
    -- the yes of any person who configures the business stands for all of them
    v_kept := exists (
      select 1 from public.readiness_acknowledgements a
       where a.installation_id = public.installation_id()
         and a.workspace_id = p_workspace_id
         and a.section = v_step->>'id'
         and a.material_revision = public.setup_step_kept_revision(a.section));
    v_ready := case when v_step->>'evidence' = 'manual' then v_acknowledged
                    else coalesce((v_evidence->>(v_step->>'evidence'))::boolean, false) end;
    v_state := v_state || jsonb_build_object(v_step->>'id',
      jsonb_build_object('applies', v_applies, 'ready', v_ready, 'acknowledged', v_acknowledged,
        'value', case when not v_applies then null
                      when not v_ready or (v_step->>'id' = 'pricing' and not v_priced) then 'missing'
                      when v_step->>'id' = any (v_usual) and not v_kept then 'usual'
                      else 'set' end));
  end loop;

  -- Second pass: the state each step shows, with what blocks it.
  for v_step in select e from jsonb_array_elements(public.setup_step_catalogue()) e loop
    v_applies := (v_state->(v_step->>'id')->>'applies')::boolean;
    v_ready := (v_state->(v_step->>'id')->>'ready')::boolean;
    v_acknowledged := (v_state->(v_step->>'id')->>'acknowledged')::boolean;
    v_required := (v_step->>'required')::boolean
      -- an approval rule nobody can satisfy holds requests forever (0399)
      or (v_step->>'id' = 'approvals' and not v_ready);
    select coalesce(jsonb_agg(d), '[]'::jsonb) into v_blocked
      from jsonb_array_elements_text(v_step->'depends_on') d
     where coalesce((v_state->d->>'applies')::boolean, false)
       and not coalesce((v_state->d->>'ready')::boolean, false);
    v_reason := null;
    v_status := case
      when not v_applies then 'not_applicable'
      when v_ready then 'ready'
      when jsonb_array_length(v_blocked) > 0 then 'blocked'
      when not v_required and v_acknowledged then 'deferred'
      when v_step->>'actor' = 'operator' then 'needs_operator'
      else 'needs_configuration' end;
    if v_status = 'needs_operator' then v_reason := 'operator_prerequisite'; end if;
    v_steps := v_steps || jsonb_build_array(jsonb_build_object(
      'step', v_step->>'id',
      'group', v_step->>'group',
      'milestone', v_step->>'milestone',
      'required', v_required,
      'state', v_status,
      'value', v_state->(v_step->>'id')->'value',
      'reason', v_reason,
      'blocked_by', v_blocked,
      'route', v_step->>'route',
      'actor', v_step->>'actor',
      'manual', v_step->>'evidence' = 'manual',
      'estimate_minutes', (v_step->>'estimate_minutes')::int));
  end loop;

  -- A milestone is reached when every required, applicable step of it and
  -- of the milestones before it is ready; one with no step that applies
  -- does not concern this workspace.
  foreach v_m in array v_order loop
    v_rank := array_position(v_order, v_m);
    v_milestones := v_milestones || jsonb_build_array((
      select jsonb_build_object(
        'milestone', v_m,
        'applies', bool_or(s->>'milestone' = v_m and s->>'state' <> 'not_applicable'),
        'required', count(*) filter (where (s->>'required')::boolean and s->>'state' <> 'not_applicable'),
        'ready', count(*) filter (where (s->>'required')::boolean and s->>'state' = 'ready'),
        'reached', coalesce(bool_and(s->>'state' in ('ready', 'not_applicable'))
                              filter (where (s->>'required')::boolean), true))
        from jsonb_array_elements(v_steps) s
       where array_position(v_order, s->>'milestone') <= v_rank));
  end loop;

  return jsonb_build_object('version', 9, 'steps', v_steps, 'milestones', v_milestones,
    'first_goal', public.setup_first_goal(p_workspace_id, v_steps));
end;
$function$;
revoke execute on function public.workspace_setup_status(uuid) from public, anon;
grant execute on function public.workspace_setup_status(uuid) to authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if position(p_old in p_def) = 0 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $migration$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.setup_step_markable(uuid, text)'::regprocedure),
    $o$  if coalesce((v_step->>'required')::boolean, false)$o$,
    $n$  -- the usual value of a step is kept by a person, never by an assistant in their name
  if v_step->>'value' = 'usual' and not public.mcp_is_delegated() then
    return v_step;
  end if;
  if coalesce((v_step->>'required')::boolean, false)$n$);
  if v_def is null then raise exception '1371: setup_step_markable anchor missing' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.clear_setup_step_acknowledgement(uuid, text)'::regprocedure),
    $o$     and user_id = auth.uid() and section = p_step;$o$,
    $n$     and section = p_step
     -- a kept value counts for everybody, so everybody who may keep it may take it back
     and (user_id = auth.uid() or material_revision = public.setup_step_kept_revision(p_step));$n$);
  if v_def is null then raise exception '1371: clear_setup_step_acknowledgement anchor missing' using errcode = 'P0001'; end if;
  execute v_def;
end;
$migration$;

-- restates 0761
CREATE OR REPLACE FUNCTION public.mcp_op_get_setup_status(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id']);
  v_status jsonb;
  v_steps jsonb;
  v_next_milestone text;
  v_next_rank bigint;
  v_next_step text;
begin
  if v_refusal is not null then return v_refusal; end if;
  v_status := public.workspace_setup_status(c.workspace_id);
  -- The first milestone this space has chosen and not reached (the app's
  -- SetupStatus.nextMilestone).
  select m->>'milestone', o into v_next_milestone, v_next_rank
    from jsonb_array_elements(v_status->'milestones') with ordinality x(m, o)
   where (m->>'applies')::boolean and not (m->>'reached')::boolean
   order by o limit 1;
  -- What an assistant may do with each step: a step with a credential only
  -- in the app; a step only the person can tell is done marked done; an
  -- optional one set aside; anything else done by the person on its screen.
  select coalesce(jsonb_agg(s || jsonb_build_object('assistant', case
           when public.setup_step_holds_secret(s->>'step') then 'in_app_only'
           when s->>'state' in ('ready', 'not_applicable', 'deferred') then 'none'
           when (s->>'manual')::boolean then 'mark_done'
           when not (s->>'required')::boolean then 'set_aside'
           else 'in_app' end) order by i), '[]'::jsonb)
    into v_steps
    from jsonb_array_elements(v_status->'steps') with ordinality x(s, i);
  -- The one next action (the app's SetupStatus.nextStep): what the first
  -- goal needs, else what the next milestone needs, else what a later one
  -- needs, else an optional step.
  select s->>'step' into v_next_step
    from jsonb_array_elements(v_status->'steps') with ordinality x(s, i)
   where s->>'state' = 'needs_configuration'
   order by case
              when (s->>'required')::boolean and v_next_rank is not null
                   and (select o from jsonb_array_elements(v_status->'milestones') with ordinality y(m, o)
                         where m->>'milestone' = s->>'milestone') <= v_next_rank then 0
              when (s->>'required')::boolean then 1
              else 2 end, i
   limit 1;
  return public.mcp_outcome('completed', jsonb_build_object(
    'steps', v_steps,
    'milestones', v_status->'milestones',
    'first_goal', v_status->'first_goal',
    'next_milestone', v_next_milestone,
    'next_step', coalesce(public.setup_goal_next_step(v_status), v_next_step),
    'levels', public.setup_current_levels(
      (select coalesce(feature_flags, '{}'::jsonb) from public.workspaces where id = c.workspace_id),
      (select country_code from public.workspaces where id = c.workspace_id))));
end;
$function$;
revoke execute on function public.mcp_op_get_setup_status(public.mcp_call_context, jsonb) from public, anon, authenticated;

-- restates 1369
create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as $catalogue$
  select $json${"version":1,"operations":{"list_workspaces":{"rpc":null,"dispatch":false,"authority":"self","permission":null,"features":[],"scope":"discovery","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","operations","reason","unchanged","workspace_id"],"optional":["name"]},"get_capabilities":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["afternoon","booking_periods","confirmation_id","currency","eligible_until","expires_at","from","full_day","granularity","half_boundary","morning","open_weekdays","opening_hours","operation","operations","reason","refused","target_ceiling","time_zone","to","unchanged","work_end","work_start"],"optional":[]},"get_availability":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","free","items","kind","label","level_id","next_cursor","not_checked","observed_at","office_id","reason","seat_id","starts_at","unchanged","window"],"optional":["name"]},"list_my_reservations":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","items","label","level_id","next_cursor","office_id","reason","reservation_id","seat_id","starts_at","status","unchanged","unreadable"],"optional":[]},"get_place":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["amenities","average","bookable_as_whole","confirmation_id","count","desk_id","expires_at","favorite","image_available","image_requested","kind","label","level_id","mine","office_id","rating","reason","render","reservation_id","seat_id","seats","unchanged"],"optional":["name"]},"list_my_favorites":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"read","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","items","kind","label","mine","rating","reason","resource_id","unchanged"],"optional":[]},"get_my_statement":{"rpc":"member_statement","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","moneyTab"],"scope":"own","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"get_member_statement":{"rpc":"member_statement","dispatch":true,"authority":"permission","permission":"viewFinances","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","member_id","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"list_my_invoices":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","invoicing"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","currency","expires_at","invoice_id","issued_at","items","kind","next_cursor","number","period","reason","total_cents","unchanged","voided"],"optional":[]},"create_reservation":{"rpc":"create_reservation_once","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"update_reservation":{"rpc":"update_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_in":{"rpc":"check_in_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_out":{"rpc":"check_out_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"cancel_reservation":{"rpc":"cancel_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"set_favorite":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"rate_place":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"request_reservation_deletion":{"rpc":"request_reservation_deletion","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"request","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","event_id","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"request_invoice_issue":{"rpc":"request_invoice_issue","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_invoice_void":{"rpc":"request_invoice_void","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_refund":{"rpc":"request_refund","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_member_status_change":{"rpc":"request_member_status_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"request_subscription_change":{"rpc":"request_subscription_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_member_term_changes":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["applied_on","change_id","confirmation_id","effective_on","expires_at","group_id","items","kind","member_id","reason","state","to_pct","to_status","unchanged"],"optional":[]},"schedule_member_share_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["change_id","confirmation_id","effective_on","event_id","expires_at","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"schedule_member_pause":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["bookings_in_free_months","change_id","confirmation_id","due","event_id","expires_at","first_free","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"cancel_member_term_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"write","confirmation":"native","output":["cancelled","change_id","confirmation_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_pending_validations":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","event_id","expires_at","items","mine","next_cursor","reason","requested_at","type","unchanged"],"optional":[]},"get_validation":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["can_respond","confirmation_id","decisions","event_id","expires_at","reason","requested_at","status","type","unchanged"],"optional":[]},"respond_to_validation":{"rpc":"respond_to_event","dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"decision","confirmation":"native","output":["confirmation_id","decision_recorded","effect_applied","event_id","event_status","expires_at","reason","unchanged"],"optional":[]},"get_setup_status":{"rpc":"workspace_setup_status","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","applies","assistant","blocked_by","confirmation_id","done","estimate_minutes","expires_at","first_goal","goal","group","level","levels","manual","milestone","milestones","next_milestone","next_step","process","reached","ready","reason","required","route","state","step","steps","unchanged","value"],"optional":[]},"list_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["addition","additions","confirmation_id","current","current_additions","expires_at","features","for_places","level","levels","needs","or_feature","preset","presets","process","processes","reason","state","unchanged"],"optional":[]},"explain_setup_step":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","assistant","blocked_by","confirmation_id","depends_on","estimate_minutes","expires_at","feature","group","manual","milestone","reason","required","route","state","step","steps","takes_credentials","unchanged","unlocks"],"optional":[]},"preview_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["addition","changes","confirmation_id","expires_at","feature","from","gaps","level","needs","process","ready_to_apply","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"apply_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","from","level","levels","process","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"mark_setup_step":{"rpc":"acknowledge_setup_step","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","marked","reason","state","step","unchanged"],"optional":[]},"set_workspace_basics":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"set_member_permissions_preset":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageRoles","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"create_invitations":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","invitation_id","reason","status","unchanged"],"optional":[]},"set_opening_hours":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"add_closure_days":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","day","days","expires_at","reason","unchanged"],"optional":[]},"set_number_sequence":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","journal","preview","reason","to","unchanged"],"optional":[]},"create_membership_plan":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","percent","reason","unchanged"],"optional":[]},"set_payment_instructions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageIntegrations","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changed","confirmation_id","expires_at","reason","unchanged"],"optional":[]},"list_sessions":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["capacity","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","taken","unchanged","waiting"],"optional":[]},"book_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","expires_at","reason","replayed","state","unchanged","waiting_position"],"optional":[]},"cancel_session_booking":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","late","reason","replayed","state","unchanged"],"optional":[]},"list_my_session_bookings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","state","unchanged","waiting_position"],"optional":[]},"list_my_session_holdings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionPasses"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","holding_id","items","kind","product","reason","sessions_left","state","unchanged","valid_from","valid_until"],"optional":[]},"book_appointment":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","duration_minutes","ends_at","expires_at","held_until","next","practitioner_id","reason","replayed","service","service_id","services","starts_at","state","unchanged"],"optional":[]},"list_roster_sessions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["attended","booked","capacity","confirmation_id","ends_at","expires_at","items","reason","room","service","session_id","starts_at","state","unchanged"],"optional":[]},"get_session_roster":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["booking_id","capacity","checked_in_at","checked_in_via","closes_at","confirmation_id","ends_at","expires_at","member_id","places","reason","room","service","session_id","starts_at","state","unchanged"],"optional":["name"]},"check_in_participant":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"mark_not_come":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"add_walk_in":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","member_id","reason","replayed","state","unchanged"],"optional":["name"]},"find_clients":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","items","last_with_me","member_id","reason","unchanged"],"optional":["name"]},"book_appointment_for_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","held_until","member_id","next","reason","replayed","starts_at","state","unchanged"],"optional":["name"]},"create_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","member_id","reason","unchanged"],"optional":["name"]},"request_to_join_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionRequests"],"scope":"own","mutation":"write","confirmation":"none","output":["confirmation_id","expires_at","hours","join_request_id","lapses_at","reason","replayed","state","unchanged"],"optional":[]},"withdraw_join_request":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionRequests"],"scope":"own","mutation":"write","confirmation":"none","output":["confirmation_id","expires_at","join_request_id","reason","replayed","state","unchanged"],"optional":[]},"reserve_room":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessionRoomReservations"],"scope":"own","mutation":"write","confirmation":"native","output":["by","confirmation_id","days","ends_at","expires_at","from","max","minutes","pending","purpose","reason","replayed","reservation_id","room","starts_at","state","unchanged","until"],"optional":[]}}}$json$::jsonb
$catalogue$;
revoke execute on function public.mcp_operation_catalogue() from public, anon;
grant execute on function public.mcp_operation_catalogue() to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1371);
