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
-- Refusals: as before (DKN01 without manageConfiguration, 22023 for a step with nothing to set aside or to keep).

-- the fees every new business starts with, by the share of the month
create or replace function public.default_fee_bands()
returns table (from_pct int, to_pct int, fee_cents int, overage_fee_cents int)
language sql immutable set search_path = public as $fn$
  values (0, 25, 0, 1500), (25, 50, 15000, 800), (50, 100, 25000, 0)
$fn$;
revoke execute on function public.default_fee_bands() from public, anon, authenticated;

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

-- restates 1113: 17 of 194 lines change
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
                  or public.feature_effective(p_workspace_id, v_step->>'also_needs'));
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

  return jsonb_build_object('version', 9, 'steps', v_steps, 'milestones', v_milestones);
end;
$function$;
revoke execute on function public.workspace_setup_status(uuid) from public, anon;
grant execute on function public.workspace_setup_status(uuid) to authenticated;

CREATE OR REPLACE FUNCTION public.setup_step_markable(p_workspace_id uuid, p_step text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_step jsonb;
begin
  select e into v_step from jsonb_array_elements(public.workspace_setup_status(p_workspace_id)->'steps') e
   where e->>'step' = p_step limit 1;
  if v_step is null then
    raise exception 'the setup guide has no step %', coalesce(p_step, '(none)')
      using errcode = '22023';
  end if;
  -- The usual value of a step is kept by a person, never by an assistant in their name.
  if v_step->>'value' = 'usual' and not public.mcp_is_delegated() then
    return v_step;
  end if;
  if coalesce((v_step->>'required')::boolean, false)
     and not coalesce((v_step->>'manual')::boolean, false) then
    raise exception 'a required step cannot be set aside for later: it has to be set up'
      using errcode = '22023';
  end if;
  if v_step->>'state' in ('ready', 'not_applicable', 'deferred') then
    raise exception 'this step has nothing left to set aside' using errcode = '22023';
  end if;
  return v_step;
end;
$function$;
revoke execute on function public.setup_step_markable(uuid, text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.clear_setup_step_acknowledgement(p_workspace_id uuid, p_step text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace takes a step back'
      using errcode = '42501';
  end if;
  delete from public.readiness_acknowledgements
   where installation_id = public.installation_id() and workspace_id = p_workspace_id
     and section = p_step
     -- a kept value counts for everybody, so everybody who may keep it may take it back
     and (user_id = auth.uid() or material_revision = public.setup_step_kept_revision(p_step));
  return found;
end;
$function$;
revoke execute on function public.clear_setup_step_acknowledgement(uuid, text) from public, anon;
grant execute on function public.clear_setup_step_acknowledgement(uuid, text) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1370);
