-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_legal_snapshot(p_workspace_id uuid, p_member_id uuid, p_parties jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  return v_body || jsonb_build_object('fingerprint',
    encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
end;
$function$
