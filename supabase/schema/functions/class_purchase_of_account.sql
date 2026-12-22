-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_purchase_of_account(p_pp session_place_purchases, p_account uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_account is not null and exists (
    select 1 from public.session_bookings b join public.members m on m.id = b.member_id
     where b.id = p_pp.booking_id
       and (m.user_id = p_account
            or exists (select 1 from public.class_guest_keys g
                        where g.workspace_id = p_pp.workspace_id and g.member_id = m.id and g.account_id = p_account)))
$function$
