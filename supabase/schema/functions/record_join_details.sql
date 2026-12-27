-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_join_details(p_member uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(k, btrim(coalesce(b.j ->> k, nullif(m.managed_identity, '{}'::jsonb) ->> k, p.j ->> k, ''))), '{}'::jsonb)
         || jsonb_build_object('payment_method', coalesce(m.default_payment_method, ''))
    from public.members m
    left join lateral (select to_jsonb(x) as j from public.billing_parties x where x.member_id = m.id) b on true
    left join lateral (select to_jsonb(x) as j from public.profiles x where x.id = m.user_id) p on true
    cross join unnest(array['first_name', 'last_name', 'company', 'street', 'postal_code', 'city', 'country_code', 'vat_id', 'legal_id', 'email', 'phone']) k
   where m.id = p_member group by m.id
$function$
