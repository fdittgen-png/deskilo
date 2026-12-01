-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_party_json(p billing_parties)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
AS $function$
  select jsonb_build_object(
    'subject_id', p.member_id, 'revision', p.revision, 'provenance', p.provenance,
    'courtesy', p.courtesy, 'first_name', p.first_name, 'last_name', p.last_name,
    'company', p.company, 'street', p.street, 'postal_code', p.postal_code, 'city', p.city,
    'subdivision', p.subdivision, 'country_code', p.country_code, 'vat_id', p.vat_id,
    'legal_id', p.legal_id, 'email', p.email, 'phone', p.phone);
$function$
