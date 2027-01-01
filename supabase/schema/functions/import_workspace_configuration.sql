-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.import_workspace_configuration(p_workspace_id uuid, p_configuration jsonb, p_mode text DEFAULT 'mirror'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_fence jsonb; v_ws jsonb; v_t jsonb; v_row jsonb; v_id uuid; v_seq public.number_sequences;
begin
  if auth.uid() is null or not (public.has_permission(p_workspace_id, 'manageConfiguration') or public.has_permission(p_workspace_id, case (select environment from public.workspaces where id = p_workspace_id) when 'prod' then 'deployToProd' else 'deployToDev' end)) then
    raise exception 'only an owner imports the configuration' using errcode = 'DKN01';
  end if;
  if p_mode not in ('mirror', 'merge') then raise exception 'unknown import mode %', p_mode using errcode = 'DKN02', detail = 'import_mode'; end if;
  if p_configuration is null or jsonb_typeof(p_configuration) <> 'object' then
    raise exception 'malformed configuration' using errcode = 'DKN02', detail = 'configuration';
  end if;
  -- #4028: what another currency or country cannot take is left out, and named
  v_fence := public.configuration_source_fence(p_workspace_id, p_configuration);
  p_configuration := v_fence->'configuration';
  v_ws := coalesce(p_configuration->'workspace', '{}'::jsonb);
  v_t := coalesce(p_configuration->'tables', '{}'::jsonb);
  if jsonb_typeof(v_ws) <> 'object' or jsonb_typeof(v_t) <> 'object' then
    raise exception 'malformed configuration' using errcode = 'DKN02', detail = 'configuration';
  end if;
  -- what this business said itself stays when a configuration is merged into it
  if p_mode = 'merge' then
    for v_row in select to_jsonb(k) from unnest(array['tax_exemption_reason', 'vat_regime', 'default_locale']) k
                  where public.configuration_identity_kept(p_workspace_id, v_ws, k) loop
      if v_row #>> '{}' <> 'tax_exemption_reason' and coalesce(v_ws->>(v_row #>> '{}'), '') <> '' then
        v_fence := jsonb_set(v_fence, '{refused}', (v_fence->'refused') || jsonb_build_object('entity', 'identity', 'code', 'kept_here',
          'field', v_row #>> '{}', 'reason', 'this business said it itself, and keeps it'));
      end if;
      v_ws := v_ws - (v_row #>> '{}');
    end loop;
  end if;

  -- VAT rates first: everything else references them by label. Upsert by
  -- (label, percent); rates the file does not name are switched off,
  -- never deleted — invoices and catalogue rows may point at them.
  if v_t ? 'vat_rates' then
    if p_mode = 'mirror' then update public.vat_rates set is_default = false where workspace_id = p_workspace_id; end if;
    for v_row in select value from jsonb_array_elements(v_t->'vat_rates') loop
      select id into v_id from public.vat_rates
       where workspace_id = p_workspace_id and label = v_row->>'label'
         and percent = (v_row->>'percent')::numeric
       order by active desc, created_at limit 1;
      if v_id is null then
        insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, group_key, outside_base, exemption_reason)
        values (p_workspace_id, v_row->>'label', (v_row->>'percent')::numeric, v_row->>'category',
                case when p_mode = 'merge' and exists (select 1 from public.vat_rates d where d.workspace_id = p_workspace_id and d.is_default) then false else coalesce((v_row->>'is_default')::boolean, false) end, coalesce((v_row->>'active')::boolean, true),
                v_row->>'group_key', coalesce((v_row->>'outside_base')::boolean, false), v_row->>'exemption_reason');
        update public.vat_rates set valid_from = coalesce((nullif(v_row->>'valid_from', ''))::date, '1900-01-01'::date),
               valid_to = (nullif(v_row->>'valid_to', ''))::date
         where workspace_id = p_workspace_id and label = v_row->>'label' and percent = (v_row->>'percent')::numeric;
      else
        update public.vat_rates set category = v_row->>'category',
               is_default = case when p_mode = 'merge' then is_default or (coalesce((v_row->>'is_default')::boolean, false) and not exists (select 1 from public.vat_rates d where d.workspace_id = p_workspace_id and d.is_default and d.id <> v_id)) else coalesce((v_row->>'is_default')::boolean, false) end,
               active = coalesce((v_row->>'active')::boolean, true),
               group_key = v_row->>'group_key',
               outside_base = coalesce((v_row->>'outside_base')::boolean, false),
               exemption_reason = v_row->>'exemption_reason',
               valid_from = coalesce((nullif(v_row->>'valid_from', ''))::date, valid_from),
               valid_to = (nullif(v_row->>'valid_to', ''))::date
         where id = v_id;
      end if;
    end loop;
    update public.vat_rates r set active = false where p_mode = 'mirror' and r.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'vat_rates') e
                        where e.value->>'label' = r.label and (e.value->>'percent')::numeric = r.percent);
    -- #985 — the family, by label, once every version exists.
    for v_row in select value from jsonb_array_elements(v_t->'vat_rates') loop
      if nullif(v_row->>'supersedes', '') is not null then
        update public.vat_rates r set supersedes_id = public.vat_rate_id_by_label(p_workspace_id, v_row->>'supersedes')
         where r.workspace_id = p_workspace_id and r.label = v_row->>'label' and r.percent = (v_row->>'percent')::numeric;
      end if;
    end loop;
  end if;

  -- The workspace's own columns: only the keys the file carries change.
  if v_ws ? 'feature_flags' then
    perform public.feature_flags_write(p_workspace_id, public.configuration_features_here(p_workspace_id, v_ws->'feature_flags', p_mode), null,
      coalesce(nullif(current_setting('deskilo.choice_source', true), '')::jsonb,
               jsonb_build_object('source', case when coalesce(current_setting('deskilo.deploying', true), '') = ''
                                                 then 'file' else 'deployment' end)),
      null, public.configuration_features_exact(p_workspace_id, p_mode));
  end if;
  update public.workspaces w set
    address = case when v_ws ? 'address' then v_ws->>'address' else w.address end,
    street = case when v_ws ? 'street' then v_ws->>'street' else w.street end,
    postal_code = case when v_ws ? 'postal_code' then v_ws->>'postal_code' else w.postal_code end,
    city = case when v_ws ? 'city' then v_ws->>'city' else w.city end,
    default_locale = case when v_ws ? 'default_locale' then v_ws->>'default_locale' else w.default_locale end,
    desk_opacity = case when v_ws ? 'desk_opacity' then (v_ws->>'desk_opacity')::smallint else w.desk_opacity end,
    -- #3852 -- '' follows the country; a paper the country does not allow
    -- leaves the target's own.
    paper = case
      when not v_ws ? 'paper' then w.paper
      when nullif(btrim(v_ws->>'paper'), '') is null then null
      when (public.country_papers(w.country_code, public.workspace_today(w.id)) -> 'papers') ? btrim(v_ws->>'paper')
        then btrim(v_ws->>'paper')
      else w.paper
    end,
    invitation_template = case when v_ws ? 'invitation_template' then v_ws->>'invitation_template' else w.invitation_template end,
    invitation_templates = case when v_ws ? 'invitation_templates' then v_ws->'invitation_templates' else w.invitation_templates end,
    vat_regime = case when v_ws ? 'vat_regime' then v_ws->>'vat_regime' else w.vat_regime end,
    vat_id = case when v_ws ? 'vat_id' then v_ws->>'vat_id' else w.vat_id end,
    legal_id = case when v_ws ? 'legal_id' then v_ws->>'legal_id' else w.legal_id end,
    tax_exemption_reason = case when v_ws ? 'tax_exemption_reason' then v_ws->>'tax_exemption_reason' else w.tax_exemption_reason end,
    vat_account = case when v_ws ? 'vat_account' then v_ws->>'vat_account' else w.vat_account end,
    subscription_vat_rate_id = case when v_ws ? 'subscription_vat_rate'
      then public.import_vat_rate_id(p_workspace_id, v_ws->>'subscription_vat_rate', w.subscription_vat_rate_id) else w.subscription_vat_rate_id end,
    booking_rules = case when v_ws ? 'booking_rules' then v_ws->'booking_rules' else w.booking_rules end,
    subscription_levels = case when v_ws ? 'subscription_levels' then v_ws->'subscription_levels' else w.subscription_levels end,
    billing_rules = case when v_ws ? 'billing_rules' then v_ws->'billing_rules' else w.billing_rules end,
    dunning_rules = case when v_ws ? 'dunning_rules' then v_ws->'dunning_rules' else w.dunning_rules end,
    invoice_legal = case when v_ws ? 'invoice_legal' then v_ws->'invoice_legal' else w.invoice_legal end,
    invoice_pdf_template = case when v_ws ? 'invoice_pdf_template' then v_ws->'invoice_pdf_template' else w.invoice_pdf_template end,
    payment_instructions = case when v_ws ? 'payment_instructions' then v_ws->'payment_instructions' else w.payment_instructions end,
    lexicon = case when v_ws ? 'lexicon' then public.imported_lexicon(w.lexicon, v_ws->'lexicon', p_mode) else w.lexicon end,
    branding = case when v_ws ? 'branding' then public.imported_branding(w.branding, v_ws->'branding', p_mode) else w.branding end
  where w.id = p_workspace_id;

  if v_t ? 'fee_bands' then
    if p_mode = 'mirror' or jsonb_array_length(v_t->'fee_bands') > 0 then delete from public.fee_bands where workspace_id = p_workspace_id; end if;
    insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
    select p_workspace_id, (e.value->>'from_pct')::int, (e.value->>'to_pct')::int,
           (e.value->>'fee_cents')::int, coalesce((e.value->>'overage_fee_cents')::int, 0)
      from jsonb_array_elements(v_t->'fee_bands') e;
  end if;

  if v_t ? 'packages' then
    for v_row in select value from jsonb_array_elements(v_t->'packages') loop
      select id into v_id from public.packages where workspace_id = p_workspace_id and name = v_row->>'name' order by created_at limit 1;
      if v_id is null then
        insert into public.packages (workspace_id, name, days, price_cents, active, vat_rate_id)
        values (p_workspace_id, v_row->>'name', (v_row->>'days')::int, (v_row->>'price_cents')::int,
                coalesce((v_row->>'active')::boolean, true), public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate'));
      else
        update public.packages set days = (v_row->>'days')::int, price_cents = (v_row->>'price_cents')::int,
               active = coalesce((v_row->>'active')::boolean, true),
               vat_rate_id = case when v_row ? 'vat_rate' then public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id) else vat_rate_id end
         where id = v_id;
      end if;
    end loop;
    update public.packages p set active = false where p_mode = 'mirror' and p.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'packages') e where e.value->>'name' = p.name);
  end if;

  -- the rows that carry a key, the kinds and the settings are written by functions of their own
  v_fence := jsonb_set(v_fence, '{refused}', (v_fence->'refused') || public.configuration_rows_import(p_workspace_id, v_ws, v_t, p_mode));
  if v_t ? 'services' and not public.configuration_rows_keyed(v_t->'services') then
    for v_row in select value from jsonb_array_elements(v_t->'services') loop
      select id into v_id from public.services where workspace_id = p_workspace_id and name = v_row->>'name' order by created_at limit 1;
      if v_id is null then
        insert into public.services (workspace_id, name, price_cents, active, stock, stockable, vat_rate_id)
        values (p_workspace_id, v_row->>'name', (v_row->>'price_cents')::int, coalesce((v_row->>'active')::boolean, true),
                case when public.stock_initialized(p_workspace_id) then null else (v_row->>'stock')::int end,
                (v_row->>'stock') is not null,
                public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate'));
      else
        update public.services set price_cents = (v_row->>'price_cents')::int,
               active = coalesce((v_row->>'active')::boolean, true), stock = case when public.stock_initialized(p_workspace_id) then stock else (v_row->>'stock')::int end,
               stockable = stockable or (v_row->>'stock') is not null,
               vat_rate_id = case when v_row ? 'vat_rate' then public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id) else vat_rate_id end
         where id = v_id;
      end if;
    end loop;
    -- #2354 — the class travels; a file written before it keeps the target's.
    update public.services s
       set supply_class = e.value->>'supply_class'
      from jsonb_array_elements(v_t->'services') e
     where s.workspace_id = p_workspace_id and s.name = e.value->>'name'
       and e.value->>'supply_class' in ('property', 'general');
    update public.services s set active = false where p_mode = 'mirror' and s.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'services') e where e.value->>'name' = s.name);
  end if;

  if v_t ? 'plans' then
    for v_row in select value from jsonb_array_elements(v_t->'plans') loop
      select id into v_id from public.plans where workspace_id = p_workspace_id and name = v_row->>'name' order by created_at limit 1;
      if v_id is null then
        insert into public.plans (workspace_id, name, base_fee_cents, included_half_days, overage_fee_cents, active)
        values (p_workspace_id, v_row->>'name', (v_row->>'base_fee_cents')::int, (v_row->>'included_half_days')::int,
                (v_row->>'overage_fee_cents')::int, coalesce((v_row->>'active')::boolean, true));
      else
        update public.plans set base_fee_cents = (v_row->>'base_fee_cents')::int,
               included_half_days = (v_row->>'included_half_days')::int,
               overage_fee_cents = (v_row->>'overage_fee_cents')::int,
               active = coalesce((v_row->>'active')::boolean, true)
         where id = v_id;
      end if;
    end loop;
    update public.plans p set active = false where p_mode = 'mirror' and p.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'plans') e where e.value->>'name' = p.name);
  end if;

  if v_t ? 'credit_products' then
    for v_row in select value from jsonb_array_elements(v_t->'credit_products') loop
      select id into v_id from public.credit_products
       where workspace_id = p_workspace_id and name = v_row->>'name'
       order by created_at limit 1;
      if v_id is null then
        insert into public.credit_products (workspace_id, name, half_days, price_cents,
                                            validity_months, active, sort_order, vat_rate_id)
        values (p_workspace_id, v_row->>'name', (v_row->>'half_days')::int,
                coalesce((v_row->>'price_cents')::int, 0),
                (v_row->>'validity_months')::int,
                coalesce((v_row->>'active')::boolean, true),
                coalesce((v_row->>'sort_order')::int, 0),
                public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate'));
      else
        update public.credit_products set half_days = (v_row->>'half_days')::int,
               price_cents = coalesce((v_row->>'price_cents')::int, 0),
               validity_months = (v_row->>'validity_months')::int,
               active = coalesce((v_row->>'active')::boolean, true),
               sort_order = coalesce((v_row->>'sort_order')::int, 0),
               vat_rate_id = case when v_row ? 'vat_rate' then public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id) else vat_rate_id end
         where id = v_id;
      end if;
    end loop;
    -- Deactivate, never delete: a sale points at the product it was.
    update public.credit_products c set active = false
     where p_mode = 'mirror' and c.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'credit_products') e
                        where e.value->>'name' = c.name);
  end if;

  if v_ws ? 'role_permissions' then
    v_fence := jsonb_set(v_fence, '{refused}', (v_fence->'refused') || public.role_matrix_import(p_workspace_id, v_ws->'role_permissions'));
  end if;
  if v_t ? 'workspace_roles' then
    v_fence := jsonb_set(v_fence, '{refused}', (v_fence->'refused') || public.workspace_roles_import(p_workspace_id, v_t->'workspace_roles', p_mode));
  end if;

  if v_t ? 'workspace_field_definitions' then
    perform public.field_definitions_import(
      p_workspace_id, v_t->'workspace_field_definitions', p_mode);
  end if;

  if v_t ? 'closure_days' then
    if p_mode = 'mirror' then delete from public.closure_days where workspace_id = p_workspace_id; end if;
    insert into public.closure_days (workspace_id, day, reason)
    select p_workspace_id, (e.value->>'day')::date, coalesce(e.value->>'reason', '')
      from jsonb_array_elements(v_t->'closure_days') e
    on conflict (workspace_id, day) do nothing;
  end if;

  if v_t ? 'validation_policies' then
    if p_mode = 'mirror' then delete from public.validation_policies where workspace_id = p_workspace_id
      and event_type not in (select e.value->>'event_type' from jsonb_array_elements(v_t->'validation_policies') e
                              where coalesce((e.value->>'named_validators')::boolean, false)); end if;
    insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, owner_required,
        auto_validate_admin, auto_validate_owner, validator_scope, owner_may_self_validate, sequential, min_amount_cents)
    select p_workspace_id, e.value->>'event_type', (e.value->>'required_count')::int,
           coalesce((e.value->>'admins_may_validate')::boolean, true), coalesce((e.value->>'owner_required')::boolean, false),
           coalesce((e.value->>'auto_validate_admin')::boolean, false), coalesce((e.value->>'auto_validate_owner')::boolean, false),
           e.value->>'validator_scope', coalesce((e.value->>'owner_may_self_validate')::boolean, false),
           coalesce((e.value->>'sequential')::boolean, false), coalesce((e.value->>'min_amount_cents')::int, 0)
      from jsonb_array_elements(v_t->'validation_policies') e
     where not coalesce((e.value->>'named_validators')::boolean, false)
    on conflict on constraint validation_policies_workspace_id_event_type_key do update set required_count = excluded.required_count, admins_may_validate = excluded.admins_may_validate, owner_required = excluded.owner_required, auto_validate_admin = excluded.auto_validate_admin, auto_validate_owner = excluded.auto_validate_owner, validator_scope = excluded.validator_scope, owner_may_self_validate = excluded.owner_may_self_validate, sequential = excluded.sequential;
    update public.validation_policies v set min_amount_cents = (e.value->>'min_amount_cents')::int
      from jsonb_array_elements(v_t->'validation_policies') e
     where v.workspace_id = p_workspace_id and v.event_type = e.value->>'event_type'
       and e.value ? 'min_amount_cents' and not coalesce((e.value->>'named_validators')::boolean, false);
  end if;

  if v_t ? 'sites' then
    -- The default site stands for the business itself, so the file's default site is this business's, whatever the two are
    -- called: a second one would take over its documents. Its country stays the business's. A merge leaves it alone when
    -- the names differ: the file then speaks of another business's address.
    for v_row in select value from jsonb_array_elements(v_t->'sites') loop
      select id into v_id from public.sites
       where workspace_id = p_workspace_id
         and (name = v_row->>'name' or (is_default and coalesce((v_row->>'is_default')::boolean, false)))
       order by (is_default and coalesce((v_row->>'is_default')::boolean, false)) desc, created_at limit 1;
      continue when p_mode = 'merge'
        and exists (select 1 from public.sites s where s.id = v_id and s.is_default and s.name <> v_row->>'name');
      if v_id is null then
        insert into public.sites (workspace_id, name, street, postal_code, city, country_code, legal_id, is_default, sort_order, vat_id, tax_exemption_reason, subdivision)
        values (p_workspace_id, v_row->>'name', coalesce(v_row->>'street', ''), coalesce(v_row->>'postal_code', ''), coalesce(v_row->>'city', ''),
                coalesce(v_row->>'country_code', ''), coalesce(v_row->>'legal_id', ''), coalesce((v_row->>'is_default')::boolean, false),
                coalesce((v_row->>'sort_order')::int, 0), coalesce(v_row->>'vat_id', ''), coalesce(v_row->>'tax_exemption_reason', ''),
                public.subdivision_code(v_row->>'subdivision'));
      else
        update public.sites set name = v_row->>'name',
               street = coalesce(v_row->>'street', ''), postal_code = coalesce(v_row->>'postal_code', ''),
               city = coalesce(v_row->>'city', ''),
               country_code = case when is_default and country_code <> '' then country_code
                                   else coalesce(v_row->>'country_code', '') end,
               subdivision = public.subdivision_code(v_row->>'subdivision'),
               legal_id = coalesce(v_row->>'legal_id', ''),
               sort_order = coalesce((v_row->>'sort_order')::int, 0), vat_id = coalesce(v_row->>'vat_id', ''),
               tax_exemption_reason = coalesce(v_row->>'tax_exemption_reason', '')
         where id = v_id;
      end if;
    end loop;
  end if;

  if v_t ? 'accessories' then
    for v_row in select value from jsonb_array_elements(v_t->'accessories') loop
      select id into v_id from public.accessories where workspace_id = p_workspace_id and name = v_row->>'name' order by created_at limit 1;
      if v_id is null then
        insert into public.accessories (workspace_id, name, supplement_cents, active, sort_order, vat_rate_id)
        values (p_workspace_id, v_row->>'name', coalesce((v_row->>'supplement_cents')::int, 0), coalesce((v_row->>'active')::boolean, true),
                coalesce((v_row->>'sort_order')::int, 0), public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate'));
      else
        update public.accessories set supplement_cents = coalesce((v_row->>'supplement_cents')::int, 0),
               active = coalesce((v_row->>'active')::boolean, true), sort_order = coalesce((v_row->>'sort_order')::int, 0),
               vat_rate_id = case when v_row ? 'vat_rate' then public.import_vat_rate_id(p_workspace_id, v_row->>'vat_rate', vat_rate_id) else vat_rate_id end
         where id = v_id;
      end if;
    end loop;
    update public.accessories a set active = false where p_mode = 'mirror' and a.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(v_t->'accessories') e where e.value->>'name' = a.name);
  end if;

  if v_t ? 'workspace_documents' then
    if p_mode = 'mirror' then delete from public.workspace_documents where workspace_id = p_workspace_id; end if;
    insert into public.workspace_documents (workspace_id, title, category, provider, url, min_role)
    select p_workspace_id, e.value->>'title', e.value->>'category', e.value->>'provider', e.value->>'url', e.value->>'min_role'
      from jsonb_array_elements(v_t->'workspace_documents') e
     where p_mode = 'mirror' or not exists (select 1 from public.workspace_documents d where d.workspace_id = p_workspace_id and d.title = e.value->>'title' and d.url = e.value->>'url');
  end if;

  if v_t ? 'number_sequences' then
    for v_row in select value from jsonb_array_elements(v_t->'number_sequences') loop
      -- A pair that restarts more often than it prints its date would
      -- re-issue numbers in the target (#1320). Refused, never applied.
      if not public.number_sequence_pair_valid(v_row->>'date_part', v_row->>'reset') then
        raise exception 'number series %: a series cannot restart more often than it prints its date', v_row->>'journal'
          using errcode = 'DKN02', detail = 'number_series';
      end if;
      select * into v_seq from public.number_sequences
       where workspace_id = p_workspace_id and journal = v_row->>'journal';
      if v_seq.journal is null then
        -- Never issued here: the format lands whole, the counter starts.
        insert into public.number_sequences (workspace_id, journal, prefix, suffix, date_part, digits, reset, gapless)
        values (p_workspace_id, v_row->>'journal', coalesce(v_row->>'prefix', ''), coalesce(v_row->>'suffix', ''),
                coalesce(v_row->>'date_part', 'year'), coalesce((v_row->>'digits')::int, 4),
                coalesce(v_row->>'reset', 'yearly'), coalesce((v_row->>'gapless')::boolean, true));
      else
        -- Already issued: taking the date away could repeat a number.
        if v_seq.next_value > 1
           and public.number_sequence_date_rank(coalesce(v_row->>'date_part', v_seq.date_part)) < public.number_sequence_date_rank(v_seq.date_part)
           and coalesce(v_row->>'prefix', v_seq.prefix) = v_seq.prefix
           and coalesce(v_row->>'suffix', v_seq.suffix) = v_seq.suffix then
          raise exception 'number series %: removing the date from a series that already issued numbers could repeat one', v_row->>'journal'
            using errcode = 'DKN02', detail = 'number_series';
        end if;
        -- Format only. period_key and next_value are the target's own.
        update public.number_sequences set
          prefix = coalesce(v_row->>'prefix', prefix), suffix = coalesce(v_row->>'suffix', suffix),
          date_part = coalesce(v_row->>'date_part', date_part), digits = coalesce((v_row->>'digits')::int, digits),
          reset = coalesce(v_row->>'reset', reset), gapless = coalesce((v_row->>'gapless')::boolean, gapless)
         where workspace_id = p_workspace_id and journal = v_row->>'journal';
      end if;
    end loop;
  end if;

  -- what names a place waits for the plan when the plan comes after this
  if p_configuration->>'plan_follows' is distinct from 'true' then
    v_fence := jsonb_set(v_fence, '{refused}', (v_fence->'refused') || public.configuration_lists_import(p_workspace_id, v_t, p_mode, true));
  end if;
  return case when jsonb_array_length(v_fence->'refused') > 0 then jsonb_build_object('refused', v_fence->'refused') else '{}'::jsonb end;
end $function$
