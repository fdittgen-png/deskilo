-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_einvoice_address(p_member_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select jsonb_build_object(
             'endpoint_id', m.einvoice_endpoint_id,
             'endpoint_scheme', m.einvoice_endpoint_scheme,
             'subdivision', coalesce(nullif(case when public.member_profile_closed(m.id) then null
                 when exists (select 1 from public.profiles p where p.id = m.user_id)
                   then (select p.subdivision from public.profiles p where p.id = m.user_id)
                 else (select mi.identity->>'subdivision' from public.managed_identities mi
                        where mi.member_id = m.id)
               end, ''), m.billing_subdivision))
      from public.members m where m.id = p_member_id), '{}'::jsonb);
$function$
