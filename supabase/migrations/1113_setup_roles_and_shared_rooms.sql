-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the setup guide gains three steps; an app of the last release reads each as a step it does not know and lists it
-- under its id)
--
-- #4690 step 6: the setup guide says what a business that combines roles and uses of its spaces still has to do. Three
-- steps, none required, each while its features are on:
-- * shared_roles (sessions): a teacher or a supplier is linked to a member or to a business, and no business asked for
--   a link has left it unanswered (a teacher's or a supplier's link still asked is what is missing);
-- * shared_room (sessions and the places): a class room is an office, a table or a level of the floor plan, so its
--   classes and the bookings there exclude each other;
-- * space_rental (spaceRental): an office or a level has its rental price by the half day or the day.
-- setup_step_catalogue() is the generated catalogue (dart run tool/build_setup_steps.dart); workspace_setup_status is
-- restated whole from the live definition (1090) with the three detectors.

-- restates 1090
create or replace function public.setup_step_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json$[{"id":"basics","group":"open","milestone":"bookable","route":"/setup/step/basics","evidence":"basics","feature":null,"required":true,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"hours","group":"open","milestone":"bookable","route":"/setup/step/hours","evidence":"hours","feature":null,"required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"places","group":"open","milestone":"bookable","route":"/setup/step/places","evidence":"places","feature":"placeBooking","required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"member_rights","group":"open","milestone":"bookable","route":"/setup/step/member_rights","evidence":"member_rights","feature":null,"required":true,"depends_on":[],"actor":"owner","estimate_minutes":1,"secret":false},{"id":"invite","group":"open","milestone":"bookable","route":"/setup/step/invite","evidence":"invite","feature":null,"required":false,"depends_on":["member_rights"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"pricing","group":"run","milestone":"money","route":"/setup/step/pricing","evidence":"pricing","feature":"moneyTab","also_needs":"placeBooking","required":true,"depends_on":[],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"services","group":"run","milestone":"money","route":"/setup/step/services","evidence":"services","feature":"services","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_services","group":"run","milestone":"bookable","route":"/services","evidence":"session_services","feature":"sessions","required":true,"depends_on":["basics"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_practitioners","group":"run","milestone":"bookable","route":"/sessions/practitioners","evidence":"session_practitioners","feature":"sessions","required":true,"depends_on":["session_services"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_rooms","group":"run","milestone":"bookable","route":"/sessions/rooms","evidence":"session_rooms","feature":"sessions","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"session_timetable","group":"run","milestone":"bookable","route":"/sessions/timetable","evidence":"session_timetable","feature":"sessions","required":true,"depends_on":["session_practitioners"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"session_passes","group":"run","milestone":"money","route":"/sessions/products","evidence":"session_passes","feature":"sessionPasses","required":false,"depends_on":["session_services"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"session_rules","group":"run","milestone":"bookable","route":"/services","evidence":"manual","feature":"sessions","required":false,"depends_on":["session_services"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"shared_roles","group":"run","milestone":"bookable","route":"/sessions/practitioners","evidence":"shared_roles","feature":"sessions","required":false,"depends_on":["session_practitioners"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"shared_room","group":"run","milestone":"bookable","route":"/sessions/rooms","evidence":"shared_room","feature":"sessions","also_needs":"placeBooking","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"space_rental","group":"run","milestone":"money","route":"/money/space-rental","evidence":"space_rental","feature":"spaceRental","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"payment_methods","group":"run","milestone":"money","route":"/setup/step/payment_methods","evidence":"payment_methods","feature":"moneyTab","required":true,"depends_on":["pricing"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"online_payments","group":"run","milestone":"money","route":"/setup/step/online_payments","evidence":"online_payments","feature":"onlinePayments","required":true,"depends_on":["payment_methods"],"actor":"operator","estimate_minutes":5,"secret":true},{"id":"approvals","group":"run","milestone":"money","route":"/setup/step/approvals","evidence":"approvals","feature":null,"required":true,"depends_on":["invite"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"new_members","group":"run","milestone":"live","route":"/setup/step/new_members","evidence":"manual","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"notifications","group":"run","milestone":"live","route":"/setup/step/notifications","evidence":"manual","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"limits","group":"run","milestone":"live","route":"/setup/step/limits","evidence":"manual","feature":"bookingPolicies","required":false,"depends_on":[],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"kiosk","group":"run","milestone":"live","route":"/setup/step/kiosk","evidence":"kiosk","feature":"kioskMode","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"purchases","group":"run","milestone":"money","route":"/setup/step/purchases","evidence":"purchases","feature":"purchases","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"lease","group":"run","milestone":"money","route":"/setup/step/lease","evidence":"lease","feature":"premisesLease","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"assets","group":"run","milestone":"money","route":"/setup/step/assets","evidence":"assets","feature":"assetRegister","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"look","group":"run","milestone":"live","route":"/setup/step/look","evidence":"look","feature":"workspaceBranding","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"public_page","group":"run","milestone":"live","route":"/setup/step/public_page","evidence":"public_page","feature":"publicListings","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"legal_identity","group":"grow","milestone":"invoice","route":"/setup/step/legal_identity","evidence":"legal_identity","feature":"invoicing","required":true,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"vat","group":"grow","milestone":"invoice","route":"/setup/step/vat","evidence":"vat","feature":"vatManagement","required":true,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"numbering","group":"grow","milestone":"invoice","route":"/setup/step/numbering","evidence":"numbering","feature":"numberSequences","required":true,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":3,"secret":false},{"id":"documents","group":"grow","milestone":"invoice","route":"/setup/step/documents","evidence":"documents","feature":"invoicePdfTemplate","required":false,"depends_on":["legal_identity"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"einvoicing","group":"grow","milestone":"invoice","route":"/setup/step/einvoicing","evidence":"einvoicing","feature":"einvoiceCustomerDelivery","required":true,"depends_on":["legal_identity","numbering"],"actor":"owner","estimate_minutes":15,"secret":true},{"id":"accounting","group":"grow","milestone":"invoice","route":"/setup/step/accounting","evidence":"accounting","feature":"accountingBook","required":true,"depends_on":["vat"],"actor":"owner","estimate_minutes":10,"secret":false},{"id":"reminders","group":"grow","milestone":"invoice","route":"/setup/step/reminders","evidence":"reminders","feature":"dunning","required":false,"depends_on":[],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"first_booking","group":"launch","milestone":"live","route":"/reserve","evidence":"first_booking","feature":"placeBooking","required":true,"depends_on":["places","member_rights"],"actor":"owner","estimate_minutes":5,"secret":false},{"id":"recovery","group":"launch","milestone":"live","route":"/workspace-settings","evidence":"recovery","feature":null,"required":false,"depends_on":[],"actor":"owner","estimate_minutes":2,"secret":false},{"id":"assistant","group":"launch","milestone":"live","route":"/settings/assistant-setup","evidence":"assistant","feature":"mcpAccess","required":false,"depends_on":[],"actor":"operator","estimate_minutes":5,"secret":false}]$json$::jsonb;
$fn$;
revoke execute on function public.setup_step_catalogue() from public, anon;
grant execute on function public.setup_step_catalogue() to authenticated;

-- restates 1090: 14 of 179 lines change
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
                                where workspace_id = p_workspace_id and active),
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
                  or public.feature_effective(p_workspace_id, v_step->>'also_needs'));
    v_acknowledged := exists (
      select 1 from public.readiness_acknowledgements a
       where a.installation_id = public.installation_id()
         and a.workspace_id = p_workspace_id
         and a.user_id = auth.uid()
         and a.section = v_step->>'id');
    v_ready := case when v_step->>'evidence' = 'manual' then v_acknowledged
                    else coalesce((v_evidence->>(v_step->>'evidence'))::boolean, false) end;
    v_state := v_state || jsonb_build_object(v_step->>'id',
      jsonb_build_object('applies', v_applies, 'ready', v_ready, 'acknowledged', v_acknowledged));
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

  return jsonb_build_object('version', 8, 'steps', v_steps, 'milestones', v_milestones);
end;
$function$;
revoke execute on function public.workspace_setup_status(uuid) from public, anon;

select public.set_deskilo_schema_version(1113);
