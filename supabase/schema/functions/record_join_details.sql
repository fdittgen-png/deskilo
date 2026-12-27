-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_join_details(p_member uuid, p_shown boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(k, case
           when b.j ->> k is not null then case when not p_shown or public.billing_customers_readable(m.workspace_id) then btrim(b.j ->> k) end
           when nullif(m.managed_identity, '{}'::jsonb) ->> k is not null
             then case when not p_shown or public.can_manage_managed_profile(m.id) then btrim(m.managed_identity ->> k) end
           when p.j ->> k is not null
             then case when not p_shown or 'operational' = any (public.member_profile_purposes(m.workspace_id, m.user_id)) then btrim(p.j ->> k) end
           else '' end), '{}'::jsonb)
         || jsonb_build_object('payment_method', case when not p_shown or public.billing_customers_readable(m.workspace_id)
                                                      then coalesce(m.default_payment_method, '') end)
    from public.members m
    left join lateral (select to_jsonb(x) as j from public.billing_parties x where x.member_id = m.id) b on true
    left join lateral (select to_jsonb(x) as j from public.profiles x where x.id = m.user_id) p on true
    cross join unnest(array['first_name', 'last_name', 'company', 'street', 'postal_code', 'city', 'country_code', 'vat_id', 'legal_id', 'email', 'phone']) k
   where m.id = p_member group by m.id
$function$
