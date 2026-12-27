-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.export_workspace_configuration(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare w public.workspaces;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only an owner exports the configuration';
  end if;
  select * into w from public.workspaces where id = p_workspace_id;
  if w.id is null then raise exception 'unknown workspace'; end if;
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
end $function$
