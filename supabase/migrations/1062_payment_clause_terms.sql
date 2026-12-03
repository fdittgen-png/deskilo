-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (invoice_legal_snapshot restated from 0794 to freeze the payment-term profile in force; six tax_reference rows; nothing
--  stored changes)
--
-- #4522 (FIN-15, PR b, item 7) -- the printed payment clauses come from the payment-term profile, in the reader's language.
--   * An invoice issued while the business's payment-term profiles are on freezes the profile in force -- the member's own, else
--     the business's default, the one the due date is frozen from (1013's invoice_maturity_freeze) -- in its legal snapshot as
--     `terms`: its days, end of month, discount, yearly late-penalty rate and recovery indemnity, with the business's currency.
--     The app writes the clauses from those numbers in the reader's language; a clause the business wrote itself still wins.
--   * An invoice issued under no profile has no `terms`, and its snapshot (and fingerprint) is the one 0794 builds.
--   * The statute a late penalty and a recovery indemnity rest on is the seller country's own wording, from the tax reference
--     (`exemption_text` rows `late_penalty` and `recovery_indemnity`: France, Germany, and the Union's Directive 2011/7/EU for
--     every other member state).

-- restates 0794: 20 of 114 lines change
-- the legal facts of an invoice as frozen at issue, now with the profile in force (its live definition at 1061)
create or replace function public.invoice_legal_snapshot(p_workspace_id uuid, p_member_id uuid, p_parties jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_legal jsonb;
  v_country text;
  v_member_terms jsonb;
  v_member_capacity text;
  v_default_capacity text;
  v_capacity text;
  v_source text;
  v_body jsonb;
  v_vies public.members;
  v_profile public.payment_term_profiles;
begin
  select coalesce(w.invoice_legal, '{}'::jsonb), w.country_code
    into v_legal, v_country
    from public.workspaces w where w.id = p_workspace_id;
  select m.payment_terms, m.customer_capacity
    into v_member_terms, v_member_capacity
    from public.members m where m.id = p_member_id;
  v_default_capacity := v_legal ->> 'customer_capacity';
  if v_member_capacity in ('business', 'consumer') then
    v_capacity := v_member_capacity; v_source := 'member';
  elsif v_default_capacity in ('business', 'consumer') then
    v_capacity := v_default_capacity; v_source := 'workspace';
  else
    v_capacity := 'unknown'; v_source := 'none';
  end if;
  v_body := jsonb_build_object(
    'schema', 1,
    'seller_kind', coalesce(v_legal ->> 'seller_kind', ''),
    'seller_country', upper(coalesce(nullif(p_parties #>> '{seller,country}', ''),
                                     v_country, '')),
    'buyer_country', upper(coalesce(p_parties #>> '{buyer,country}', '')),
    'buyer_capacity', v_capacity,
    'capacity_source', v_source,
    'terms_source', case when v_member_terms is not null then 'member'
                         else 'workspace' end,
    'clauses', public.payment_terms_clean(v_legal)
               || coalesce(public.payment_terms_clean(v_member_terms), '{}'::jsonb),
    'legal_form', btrim(coalesce(v_legal ->> 'legal_form', '')),
    'registration', btrim(coalesce(v_legal ->> 'registration', '')),
    'insurance', btrim(coalesce(v_legal ->> 'insurance', '')),
    'special_mentions', btrim(coalesce(v_legal ->> 'special_mentions', '')),
    -- #2355: the stored option, or the seller country's legal default
    -- when the workspace never chose (France: services on receipts).
    'vat_exigibility', coalesce(v_legal ->> 'vat_exigibility',
      case when upper(coalesce(nullif(p_parties #>> '{seller,country}', ''),
                               v_country, '')) = 'FR'
           then 'payment' else 'invoice' end),
    -- #4120: the business's own account as the invoice prints it, and the
    -- revision of the tax reference it was issued under, so what is sent to
    -- a network later is built from what the invoice stored.
    'payment', (select coalesce(jsonb_object_agg(k, btrim(w.payment_instructions ->> k))
                                  filter (where btrim(coalesce(w.payment_instructions ->> k, '')) <> ''),
                                '{}'::jsonb)
                  from public.workspaces w,
                       unnest(array['iban', 'bic', 'bank_name', 'account_number', 'bank_code', 'qr_iban']) k
                 where w.id = p_workspace_id),
    'tax_reference_revision', public.tax_reference_revision(
      upper(coalesce(nullif(p_parties #>> '{seller,country}', ''), v_country, ''))));
  -- #2359: the option to tax the building (VAT Notice 742), as chosen
  -- on this invoice's day.
  if v_body ->> 'seller_country' in ('GB', 'CH') then
    v_body := v_body || jsonb_build_object('land_taxation', jsonb_build_object(
      'option_to_tax', coalesce(v_legal ->> 'option_to_tax', '') = 'true',
      'option_to_tax_date', coalesce(v_legal ->> 'option_to_tax_date', ''),
      'option_to_tax_reference', btrim(coalesce(v_legal ->> 'option_to_tax_reference', '')),
      'facilities_package', coalesce(v_legal ->> 'facilities_package', '') = 'true')
      -- #2360: a Swiss seller's letting is bare or a package (art. 21 / 22 MWSTG).
      || case when v_body ->> 'seller_country' = 'CH'
              then jsonb_build_object('bare_letting', coalesce(v_legal ->> 'letting_kind', '') = 'bare')
              else '{}'::jsonb end);
  end if;
  -- #2354: the VIES check of the buyer's number, as evidence of its
  -- business status, when there is one for this very number.
  select * into v_vies from public.members m where m.id = p_member_id;
  if v_vies.vies_status is not null
     and nullif(btrim(p_parties #>> '{buyer,vat_id}'), '') is not null
     and public.vies_vat_parts(v_vies.vies_vat_id, '')
         = public.vies_vat_parts(p_parties #>> '{buyer,vat_id}', '') then
    v_body := v_body || jsonb_build_object('vies', jsonb_build_object(
      'vat_id', v_vies.vies_vat_id,
      'status', v_vies.vies_status,
      'consultation', coalesce(v_vies.vies_consultation, ''),
      'checked_at', v_vies.vies_checked_at));
  end if;
  -- #4522: the payment-term profile in force -- the member's own, else the business's default -- while the profiles are on,
  -- as invoice_maturity_freeze reads it for the due date
  if public.feature_effective(p_workspace_id, 'paymentTermProfiles') then
    select p.* into v_profile
      from public.payment_term_profiles p
     where p.workspace_id = p_workspace_id
       and (p.id = v_vies.payment_term_profile_id or v_vies.payment_term_profile_id is null and p.is_default);
    if v_profile.id is not null then
      v_body := v_body || jsonb_build_object('terms', jsonb_build_object(
        'code', v_profile.code,
        'due_days', v_profile.due_days,
        'end_of_month', v_profile.end_of_month,
        'discount_percent', v_profile.discount_percent,
        'discount_days', v_profile.discount_days,
        'late_penalty_rate', v_profile.late_penalty_rate,
        'recovery_indemnity_minor', v_profile.recovery_indemnity_minor,
        'currency', (select w.currency_code from public.workspaces w where w.id = p_workspace_id)));
    end if;
  end if;
  return v_body || jsonb_build_object('fingerprint',
    encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
end;
$fn$;

revoke execute on function public.invoice_legal_snapshot(uuid, uuid, jsonb)
  from public, anon, authenticated;

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('exemption_text', '*', 'late_penalty', '1900-01-01', '{"regime":"late_penalty","text":"Interest for late payment is due without a reminder (art. 3 of Directive 2011/7/EU)."}'::jsonb, '#4522: Directive 2011/7/EU (art. 3 and 6) and the member state''s own law (France: art. L441-10 and D441-5 code de commerce; Germany: § 288 BGB); typed in code, not re-verified', false),
('exemption_text', '*', 'recovery_indemnity', '1900-01-01', '{"regime":"recovery_indemnity","text":"Fixed compensation for recovery costs (art. 6 of Directive 2011/7/EU)."}'::jsonb, '#4522: Directive 2011/7/EU (art. 3 and 6) and the member state''s own law (France: art. L441-10 and D441-5 code de commerce; Germany: § 288 BGB); typed in code, not re-verified', false),
('exemption_text', 'DE', 'late_penalty', '1900-01-01', '{"regime":"late_penalty","text":"Verzugszinsen nach § 288 Abs. 2 BGB."}'::jsonb, '#4522: Directive 2011/7/EU (art. 3 and 6) and the member state''s own law (France: art. L441-10 and D441-5 code de commerce; Germany: § 288 BGB); typed in code, not re-verified', false),
('exemption_text', 'DE', 'recovery_indemnity', '1900-01-01', '{"regime":"recovery_indemnity","text":"Verzugspauschale nach § 288 Abs. 5 BGB."}'::jsonb, '#4522: Directive 2011/7/EU (art. 3 and 6) and the member state''s own law (France: art. L441-10 and D441-5 code de commerce; Germany: § 288 BGB); typed in code, not re-verified', false),
('exemption_text', 'FR', 'late_penalty', '1900-01-01', '{"regime":"late_penalty","text":"Pénalités exigibles de plein droit dès le jour suivant la date d''échéance (art. L441-10 du code de commerce)."}'::jsonb, '#4522: Directive 2011/7/EU (art. 3 and 6) and the member state''s own law (France: art. L441-10 and D441-5 code de commerce; Germany: § 288 BGB); typed in code, not re-verified', false),
('exemption_text', 'FR', 'recovery_indemnity', '1900-01-01', '{"regime":"recovery_indemnity","text":"Indemnité due de plein droit en cas de retard de paiement (art. L441-10 et D441-5 du code de commerce)."}'::jsonb, '#4522: Directive 2011/7/EU (art. 3 and 6) and the member state''s own law (France: art. L441-10 and D441-5 code de commerce; Germany: § 288 BGB); typed in code, not re-verified', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

select public.set_deskilo_schema_version(1062);
