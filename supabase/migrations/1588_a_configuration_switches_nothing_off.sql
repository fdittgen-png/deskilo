-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Taking a configuration into a running business never switches off a function it uses, and whoever may change the
-- configuration may use a saved one.
--
--   * Of the functions of a saved configuration only those that are on and work there come on here. One that is off there, or
--     that it does not name, stays as it is here (ADR 0026: a merge never deactivates). The preview, the import and the note
--     "Customized here" read the same function. Before, the part "Roles & access" replaced every function of the business.
--   * A business that is being made still takes the functions as an exact copy, and so does a deployment.
--   * The comparison reads the configuration without asking for the right to export: previewing and using a saved
--     configuration needs the right to change the configuration, as decided with ADR 0026. Exporting, and comparing the two
--     sides of a deployment, still need the right to export.
--   * The import answers what it left out (`refused`), no longer with the whole configuration.

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- a function written again with each pair of p_changes (old, new) replaced once
create or replace function pg_temp.change_in(p_function regprocedure, p_changes text[]) returns void language plpgsql as $fn$
declare v_def text := pg_get_functiondef(p_function); i int;
begin
  for i in 1 .. array_length(p_changes, 1) loop
    v_def := pg_temp.anchor_replace(v_def, p_changes[i][1], p_changes[i][2]);
    if v_def is null then raise exception '% is not the function this was written for (change %)', p_function, i using errcode = 'P0001'; end if;
  end loop;
  execute v_def;
end;
$fn$;

-- ── the configuration as it stands, read by functions that decide themselves who may ask ──
create or replace function public.configuration_state(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare w public.workspaces;
begin
  select * into w from public.workspaces where id = p_workspace_id;
  if w.id is null then raise exception 'unknown workspace' using errcode = 'DKN02', detail = 'workspace'; end if;
  return jsonb_build_object(
    'workspace', jsonb_build_object(
      -- #4028: the source's currency and country, facts an import compares
      'currency_code', w.currency_code,
      'country_code', w.country_code,
      'address', coalesce(w.address, ''),
      'street', coalesce(w.street, ''),
      'postal_code', coalesce(w.postal_code, ''),
      'city', coalesce(w.city, ''),
      'default_locale', coalesce(w.default_locale, ''),
      'desk_opacity', coalesce(w.desk_opacity, 100),
      'paper', w.paper,
      'invitation_template', coalesce(w.invitation_template, ''),
      'invitation_templates', coalesce(w.invitation_templates, '{}'::jsonb),
      'vat_regime', coalesce(w.vat_regime, 'not_subject'),
      'vat_id', coalesce(w.vat_id, ''),
      'legal_id', coalesce(w.legal_id, ''),
      'tax_exemption_reason', coalesce(w.tax_exemption_reason, ''),
      'vat_account', coalesce(w.vat_account, ''),
      'subscription_vat_rate', (select r.label from public.vat_rates r where r.id = w.subscription_vat_rate_id),
      'booking_rules', coalesce(w.booking_rules, '{}'::jsonb),
      'subscription_levels', coalesce(w.subscription_levels, '{}'::jsonb),
      'billing_rules', coalesce(w.billing_rules, '{}'::jsonb),
      'dunning_rules', coalesce(w.dunning_rules, '{}'::jsonb),
      'invoice_legal', coalesce(w.invoice_legal, '{}'::jsonb),
      'role_permissions', coalesce(w.role_permissions, '{}'::jsonb),
      'invoice_pdf_template', coalesce(w.invoice_pdf_template, '{}'::jsonb),
      'feature_flags', public.resolved_feature_flags(w.feature_flags),
      'payment_instructions', coalesce(w.payment_instructions, '{}'::jsonb),
      'business_kind', coalesce(public.setting_value(p_workspace_id, 'business.kind') #>> '{}', ''),
      'business_more_kinds', coalesce(public.setting_value(p_workspace_id, 'business.more_kinds') #>> '{}', ''),
      'lexicon', coalesce(w.lexicon, '{}'::jsonb),
      'branding', coalesce(w.branding, '{}'::jsonb)),
    'tables', case when public.has_permission(p_workspace_id, 'manageConfiguration')
        then jsonb_build_object('workspace_setup_journeys', public.configuration_setup_export(p_workspace_id)) else '{}'::jsonb end || (select jsonb_object_agg(e.value->>'table', public.configuration_rows_export(p_workspace_id, e.value->>'table'))
        from jsonb_array_elements(public.configuration_row_spec()) e where e.value ? 'list') || jsonb_build_object(
      'vat_rates', coalesce((select jsonb_agg(jsonb_build_object(
          'label', r.label, 'percent', r.percent, 'category', r.category,
          'is_default', r.is_default, 'active', r.active, 'group_key', r.group_key,
          'outside_base', r.outside_base, 'exemption_reason', r.exemption_reason,
          'valid_from', r.valid_from, 'valid_to', r.valid_to,
          'supersedes', (select s.label from public.vat_rates s where s.id = r.supersedes_id))
          order by r.label, r.percent) from public.vat_rates r where r.workspace_id = p_workspace_id), '[]'::jsonb),
      'fee_bands', coalesce((select jsonb_agg(jsonb_build_object(
          'from_pct', b.from_pct, 'to_pct', b.to_pct, 'fee_cents', b.fee_cents,
          'overage_fee_cents', b.overage_fee_cents)
          order by b.from_pct) from public.fee_bands b where b.workspace_id = p_workspace_id), '[]'::jsonb),
      'packages', coalesce((select jsonb_agg(jsonb_build_object(
          'name', p.name, 'days', p.days, 'price_cents', p.price_cents, 'active', p.active,
          'vat_rate', (select r.label from public.vat_rates r where r.id = p.vat_rate_id))
          order by p.name) from public.packages p where p.workspace_id = p_workspace_id), '[]'::jsonb),
      'services', public.configuration_rows_export(p_workspace_id, 'services'),
      'workspace_units', public.configuration_rows_export(p_workspace_id, 'workspace_units'),
      'session_rooms', public.configuration_rows_export(p_workspace_id, 'session_rooms'),
      'service_categories', public.configuration_rows_export(p_workspace_id, 'service_categories'),
      'session_entitlement_products', public.configuration_rows_export(p_workspace_id, 'session_entitlement_products'),
      'business_settings', public.configuration_settings_export(p_workspace_id),
      'session_settings', coalesce((select jsonb_agg(jsonb_build_object('generate_weeks_ahead', s.generate_weeks_ahead)) from public.session_settings s where s.workspace_id = p_workspace_id), '[]'::jsonb),
      'workspace_field_definitions',
        public.field_definitions_export(p_workspace_id),
      'workspace_roles', public.workspace_roles_export(p_workspace_id),
      'credit_products', coalesce((select jsonb_agg(jsonb_build_object(
          'name', c.name, 'half_days', c.half_days, 'price_cents', c.price_cents,
          'validity_months', c.validity_months, 'active', c.active,
          'sort_order', c.sort_order,
          'vat_rate', (select r.label from public.vat_rates r where r.id = c.vat_rate_id))
          order by c.sort_order, c.name)
        from public.credit_products c where c.workspace_id = p_workspace_id), '[]'::jsonb),
      'closure_days', coalesce((select jsonb_agg(jsonb_build_object(
          'day', c.day::text, 'reason', coalesce(c.reason, ''))
          order by c.day) from public.closure_days c where c.workspace_id = p_workspace_id), '[]'::jsonb),
      'validation_policies', coalesce((select jsonb_agg(jsonb_build_object(
          'event_type', v.event_type, 'required_count', v.required_count,
          'admins_may_validate', v.admins_may_validate, 'owner_required', v.owner_required,
          'auto_validate_admin', v.auto_validate_admin, 'auto_validate_owner', v.auto_validate_owner,
          'validator_scope', v.validator_scope, 'owner_may_self_validate', v.owner_may_self_validate,
          'sequential', v.sequential, 'min_amount_cents', v.min_amount_cents,
          'named_validators', cardinality(coalesce(v.eligible_admin_ids, '{}')) > 0)
          order by v.event_type) from public.validation_policies v where v.workspace_id = p_workspace_id), '[]'::jsonb),
      'sites', coalesce((select jsonb_agg(jsonb_build_object(
          'name', st.name, 'street', st.street, 'postal_code', st.postal_code, 'city', st.city,
          'country_code', st.country_code, 'subdivision', st.subdivision, 'legal_id', st.legal_id, 'is_default', st.is_default,
          'sort_order', st.sort_order, 'vat_id', st.vat_id, 'tax_exemption_reason', st.tax_exemption_reason)
          order by st.is_default desc, st.sort_order, st.name) from public.sites st where st.workspace_id = p_workspace_id), '[]'::jsonb),
      'accessories', coalesce((select jsonb_agg(jsonb_build_object(
          'name', a.name, 'supplement_cents', a.supplement_cents, 'active', a.active, 'sort_order', a.sort_order,
          'vat_rate', (select r.label from public.vat_rates r where r.id = a.vat_rate_id))
          order by a.sort_order, a.name) from public.accessories a where a.workspace_id = p_workspace_id), '[]'::jsonb),
      'number_sequences', coalesce((select jsonb_agg(jsonb_build_object(
          'journal', q.journal, 'prefix', q.prefix, 'suffix', q.suffix,
          'date_part', q.date_part, 'digits', q.digits, 'reset', q.reset,
          'gapless', q.gapless)
          order by q.journal) from public.number_sequences q where q.workspace_id = p_workspace_id), '[]'::jsonb),
      'workspace_documents', coalesce((select jsonb_agg(jsonb_build_object(
          'title', d.title, 'category', d.category, 'provider', d.provider, 'url', d.url, 'min_role', d.min_role)
          order by d.title, d.url) from public.workspace_documents d where d.workspace_id = p_workspace_id), '[]'::jsonb)));
end $$;
revoke execute on function public.configuration_state(uuid) from public, anon, authenticated;
comment on function public.configuration_state(uuid) is
  'The configuration of a business, without asking who reads it: its callers decide that. A person reads it through export_workspace_configuration.';

create or replace function public.configuration_state_of(p_workspace_id uuid, p_entities text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare
  v_full jsonb;
  v_ws jsonb := '{}'::jsonb;
  v_t jsonb := '{}'::jsonb;
  v_e jsonb;
  v_k text;
begin
  v_full := public.configuration_state(p_workspace_id);
  for v_e in select value from jsonb_array_elements(public.deployable_entities()) loop
    if (v_e->>'key') = any (p_entities) then
      for v_k in select jsonb_array_elements_text(v_e->'workspace_keys') loop
        if v_full->'workspace' ? v_k then v_ws := v_ws || jsonb_build_object(v_k, v_full->'workspace'->v_k); end if;
      end loop;
      for v_k in select jsonb_array_elements_text(v_e->'tables') loop
        if v_full->'tables' ? v_k then v_t := v_t || jsonb_build_object(v_k, v_full->'tables'->v_k); end if;
      end loop;
    end if;
  end loop;
  -- #1004 — the plan is a tree of its own, not a table of the transfer.
  if 'floor_plan' = any (p_entities) then
    v_t := v_t || jsonb_build_object('floor_plan', public.export_floor_plan(p_workspace_id));
  end if;
  return jsonb_build_object('entities', to_jsonb(p_entities), 'workspace', v_ws, 'tables', v_t);
end;
$$;
revoke execute on function public.configuration_state_of(uuid, text[]) from public, anon, authenticated;
comment on function public.configuration_state_of(uuid, text[]) is
  'The named parts of the configuration of a business, without asking who reads them: its callers decide that. A person reads them through export_entities.';

-- restates 0177
create or replace function public.export_workspace_configuration(p_workspace_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only an owner exports the configuration' using errcode = 'DKN01';
  end if;
  return public.configuration_state(p_workspace_id);
end;
$$;
revoke execute on function public.export_workspace_configuration(uuid) from public, anon;

-- restates 0186
create or replace function public.export_entities(p_workspace_id uuid, p_entities text[])
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only an owner exports the configuration' using errcode = 'DKN01';
  end if;
  return public.configuration_state_of(p_workspace_id, p_entities);
end;
$$;
revoke execute on function public.export_entities(uuid, text[]) from public, anon;

-- ── the functions a configuration switches ──
-- Whether the business [p_workspace_id] takes the functions of a configuration as an exact copy: the other side of a pair
-- does, and so does a business while it is being made.
create or replace function public.configuration_features_exact(p_workspace_id uuid, p_mode text)
returns boolean
language sql
stable
set search_path to 'public'
as $$
  select p_mode = 'mirror' or p_workspace_id::text = any (string_to_array(coalesce(current_setting('deskilo.being_made', true), ''), ' '))
$$;
revoke execute on function public.configuration_features_exact(uuid, text) from public, anon, authenticated;
comment on function public.configuration_features_exact(uuid, text) is
  'Whether a business takes the functions of a configuration as an exact copy: in a deployment, and while it is being made.';

-- The functions the business [p_workspace_id] has after it took [p_flags]: in a running business what is on here stays on, and
-- what is on and works in the configuration comes on.
create or replace function public.configuration_features_here(p_workspace_id uuid, p_flags jsonb, p_mode text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_theirs jsonb := public.imported_feature_flags(p_flags);
begin
  if public.configuration_features_exact(p_workspace_id, p_mode) then return v_theirs; end if;
  return (select public.resolved_feature_flags(w.feature_flags) from public.workspaces w where w.id = p_workspace_id)
    || coalesce((select jsonb_object_agg(f.key, true) from jsonb_each(p_flags) f
                  where f.value = 'true'::jsonb and public.feature_effective_in(v_theirs, f.key)), '{}'::jsonb);
end;
$$;
revoke execute on function public.configuration_features_here(uuid, jsonb, text) from public, anon, authenticated;
comment on function public.configuration_features_here(uuid, jsonb, text) is
  'The functions a business has after taking those of a configuration: a running one keeps what is on and gets what is on and works there.';

select pg_temp.change_in('public.deployable_entities()', array[
  [$o$'key', 'features', 'kind', 'configuration', 'requires', '[]'::jsonb,
      'merge_policy', 'replace_setting'$o$, $n$'key', 'features', 'kind', 'configuration', 'requires', '[]'::jsonb,
      'merge_policy', 'keyed_update'$n$]]);

select pg_temp.change_in('public.create_workspace_once(uuid, text, text, text, text, text, boolean, jsonb, uuid)', array[
  [$o$  if p_template_id is not null then
    perform$o$, $n$  if p_template_id is not null then
    -- until it stands, it takes the functions of the template as they are, and so does its test business
    perform set_config('deskilo.being_made', (select string_agg(w.id::text, ' ') from public.workspaces s join public.workspaces w
      on w.id = s.id or w.pair_id = s.pair_id where s.id = v_id), true);
    perform$n$],
  [$o$      where s.id = v_id and s.pair_id is not null;
  end if;
  -- 0284: created as a pair$o$, $n$      where s.id = v_id and s.pair_id is not null;
    perform set_config('deskilo.being_made', '', true);
  end if;
  -- 0284: created as a pair$n$]]);

-- ── the comparison, the import and the previews ──
select pg_temp.change_in('public.configuration_change_set(uuid, jsonb, text[], text)', array[
  [$o$  v_dst := public.export_entities(p_to, p_entities);$o$, $n$  v_dst := public.configuration_state_of(p_to, p_entities);$n$],
  [$o$        v_after := public.imported_feature_flags(v_after);$o$, $n$        v_after := public.configuration_features_here(p_to, v_after, p_mode);$n$]]);

select pg_temp.change_in('public.configuration_places_changed_here(uuid, jsonb, jsonb)', array[
  [$o$public.export_entities(p_workspace_id$o$, $n$public.configuration_state_of(p_workspace_id$n$]]);

select pg_temp.change_in('public.import_workspace_configuration(uuid, jsonb, text)', array[
  [$o$    perform public.feature_flags_write(p_workspace_id, public.imported_feature_flags(v_ws->'feature_flags'), null,$o$,
   $n$    perform public.feature_flags_write(p_workspace_id, public.configuration_features_here(p_workspace_id, v_ws->'feature_flags', p_mode), null,$n$],
  [$o$      null, true);$o$, $n$      null, public.configuration_features_exact(p_workspace_id, p_mode));$n$],
  [$o$  return public.export_workspace_configuration(p_workspace_id)
    || case when jsonb_array_length(v_fence->'refused') > 0
         then jsonb_build_object('refused', v_fence->'refused') else '{}'::jsonb end;$o$,
   $n$  return case when jsonb_array_length(v_fence->'refused') > 0 then jsonb_build_object('refused', v_fence->'refused') else '{}'::jsonb end;$n$]]);

select pg_temp.change_in('public.apply_workspace_template(uuid, uuid, text[])', array[
  [$o$  -- What the target held, and what this application changes. Reading them
  -- asks exportData; a delegate who may configure but not export still
  -- applies, and the record says the snapshot was not theirs to take.
  begin
    v_before := public.export_entities(p_workspace_id, v_selected);
    v_change_set := public.configuration_group_states(
      public.configuration_change_set(p_workspace_id, v_snapshot, v_selected, 'merge'));
  exception when others then
    v_before := jsonb_build_object('unavailable', sqlerrm);
    v_change_set := null;
  end;
$o$, $n$  -- What this application changes, as its preview said it, and what the target held. Keeping the latter asks exportData;
  -- a delegate who may configure but not export still applies, and the record says the snapshot was not theirs to take.
  v_change_set := public.configuration_group_states(
    public.configuration_change_set(p_workspace_id, v_snapshot, v_selected, 'merge'));
  v_before := case when public.has_permission(p_workspace_id, 'exportData') then public.configuration_state_of(p_workspace_id, v_selected)
    else jsonb_build_object('unavailable', 'only an owner exports the configuration') end;
$n$]]);

select pg_temp.change_in('public.preview_deployment(uuid, uuid, text[])', array[
  [$o$  perform set_config('deskilo.deploying'$o$, $n$  -- it shows what stands on the side that is written
  if auth.uid() is null or not public.has_permission(p_to, 'exportData') then raise exception 'only an owner exports the configuration' using errcode = 'DKN01'; end if;
  perform set_config('deskilo.deploying'$n$]]);

select pg_temp.change_in('public.preview_workspace_configuration(uuid, jsonb, text)', array[
  [$o$  return jsonb_build_object('entities', v_set->'entities', 'refused'$o$, $n$  -- who may not export reads what will be, not what was
  if not public.has_permission(p_workspace_id, 'exportData') then
    v_set := jsonb_set(v_set, '{entities}', (select coalesce(jsonb_agg(e.value || jsonb_build_object('items', (
        select coalesce(jsonb_agg(i.value - 'before' - case when i.value->'after' = i.value->'before' then 'after' else '' end order by i.ordinality), '[]'::jsonb)
          from jsonb_array_elements(e.value->'items') with ordinality i)) order by e.ordinality), '[]'::jsonb)
      from jsonb_array_elements(v_set->'entities') with ordinality e));
  end if;
  return jsonb_build_object('entities', v_set->'entities', 'refused'$n$]]);

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.sites[].subdivision', '{"entity":"sites","type":"text","portability":"never","absent":"inherit","key":"name","reason":"sites carry addresses, legal identifiers and VAT numbers","process":"spaceManagement"}'),
('tables.validation_policies[].named_validators', '{"entity":"validation_rules","type":"boolean","portability":"literal","absent":"inherit","key":"event_type","process":"coordination"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

select public.set_deskilo_schema_version(1588);
