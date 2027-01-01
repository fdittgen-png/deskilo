-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
                                      and state = 'scheduled' and starts_at > public.business_now(p_workspace_id)),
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
    -- a rate in force, or the confirmed answer that the business charges no VAT
    'vat', exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id and r.active
                      and r.valid_from <= public.workspace_today(p_workspace_id)
                      and (r.valid_to is null or r.valid_to > public.workspace_today(p_workspace_id)))
           or (w.vat_regime <> 'vat_registered' and w.vat_regime_confirmed_at is not null),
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
$function$
