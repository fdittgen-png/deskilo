-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_join_details(p_member uuid, p_shown boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(k, case
           when b.j is not null and p_shown and not public.billing_customers_readable(m.workspace_id) then null
           when b.j is not null and (m.user_id is not null or k not in ('vat_id', 'legal_id') or btrim(b.j ->> k) <> '') then coalesce(btrim(b.j ->> k), '')
           -- Not read: the same answer for a kept profile that holds the field, one that does not, and none at all.
           -- A customer has only the billing details, unless a profile is kept beside them.
           when p_shown and m.user_id is null and (m.status <> 'customer' or i.identity is not null)
                and not public.can_manage_managed_profile(m.id) then null
           when m.user_id is null then coalesce(btrim(coalesce(i.identity, m.managed_identity) ->> k), '')
           when p.j ->> k is not null
             then case when not p_shown or 'operational' = any (public.member_profile_purposes(m.workspace_id, m.user_id)) then btrim(p.j ->> k) end
           else '' end), '{}'::jsonb)
         || jsonb_build_object('payment_method', case when not p_shown or public.billing_customers_readable(m.workspace_id)
                                                      then coalesce(m.default_payment_method, '') end)
    from public.members m
    left join lateral (select to_jsonb(x) as j from public.billing_parties x where x.member_id = m.id) b on true
    left join public.managed_identities i on i.member_id = m.id
    left join lateral (select to_jsonb(x) as j from public.profiles x where x.id = m.user_id) p on true
    cross join unnest(array['first_name', 'last_name', 'company', 'street', 'postal_code', 'city', 'country_code', 'vat_id', 'legal_id', 'email', 'phone']) k
   where m.id = p_member group by m.id
$function$
