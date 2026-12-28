-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.standalone_invoice_buyer(p_workspace_id uuid, p_subject uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_subject public.members;
  v_name text; v_address text; v_country text; v_vat text; v_company text; v_street text;
  v_postal text; v_city text; v_legal text; v_email text; v_phone text; v_person text; v_courtesy text;
begin
  select * into v_ws from public.workspaces where id = p_workspace_id;
  select * into v_subject from public.members where id = p_subject and workspace_id = p_workspace_id;
  select coalesce(nullif(public.profile_full_name(pr), ''), pr.display_name, ''),
         coalesce(nullif(public.profile_postal_block(pr, v_ws.country_code, v_ws.default_locale), ''),
                  pr.address, ''),
         coalesce(pr.country_code, ''), coalesce(pr.vat_id, ''),
         coalesce(pr.company, ''), coalesce(pr.street, ''),
         coalesce(pr.postal_code, ''), coalesce(pr.city, ''),
         coalesce(pr.legal_id, ''), coalesce(pr.email, ''), coalesce(pr.phone, ''),
         coalesce(public.profile_person_name(pr), ''), coalesce(pr.courtesy, '')
    into v_name, v_address, v_country, v_vat, v_company, v_street, v_postal, v_city,
         v_legal, v_email, v_phone, v_person, v_courtesy
    from jsonb_populate_record(null::public.profiles,
           coalesce(public.billing_party_buyer(p_workspace_id, v_subject.id),
                    (select to_jsonb(p) from public.profiles p where p.id = v_subject.user_id and not public.member_profile_closed(v_subject.id)),
                    coalesce((select mi.identity from public.managed_identities mi
                               where mi.member_id = v_subject.id and not public.member_profile_closed(v_subject.id)), '{}'::jsonb))) pr;
  return jsonb_build_object(
    'name', v_name, 'company', v_company, 'person', v_person, 'courtesy', v_courtesy,
    'street', case when v_street <> '' then v_street else v_address end,
    'postal_code', v_postal, 'city', v_city, 'legal_id', v_legal,
    'member_number', coalesce(v_subject.member_number, ''),
    'email', v_email, 'phone', v_phone,
    'country', coalesce(nullif(v_country, ''), v_ws.country_code),
    'vat_id', v_vat,
    'vat_treatment', coalesce(v_subject.vat_treatment, 'auto'),
    'tax_exemption_reason', coalesce(v_subject.vat_exemption_reason, ''))
    -- the country above is the business's own when the record says none, and this says so
    || case when v_country = '' then '{"country_missing": true}'::jsonb else '{}'::jsonb end;
end $function$
