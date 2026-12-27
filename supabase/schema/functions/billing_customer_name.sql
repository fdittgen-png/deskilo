-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_customer_name(p_member_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(nullif(public.profile_full_name(pr), ''), nullif(pr.display_name, ''), m.member_number, '')
    from public.members m,
         lateral jsonb_populate_record(null::public.profiles,
           coalesce(public.billing_party_buyer(m.workspace_id, m.id),
                    (select to_jsonb(p) from public.profiles p where p.id = m.user_id and not public.member_profile_closed(m.id)),
                    (select mi.identity from public.managed_identities mi where mi.member_id = m.id and not public.member_profile_closed(m.id)), '{}'::jsonb)) pr
   where m.id = p_member_id
$function$
