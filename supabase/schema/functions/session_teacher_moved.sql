-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_teacher_moved(p_from_booking_id uuid, p_to_session_id uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.session_teacher_placements t set taken_over = true
    from public.session_bookings b
   where b.id = p_from_booking_id and t.session_id = p_to_session_id
     and not exists (select 1 from public.session_teacher_placements o
                      where o.session_id = b.session_id and o.practitioner_id = t.practitioner_id
                        and (not o.taken_over and o.placed_at <= coalesce(b.happened_at, b.created_datetime) or o.placed_by <> t.placed_by)
                        and (not exists (select 1 from public.session_practitioner_accounts a
                                           join public.members m on m.workspace_id = a.workspace_id and m.id = a.member_id
                                          where a.practitioner_id = o.practitioner_id and m.user_id = t.placed_by)
                             or public.session_practitioner_account_counts(o.practitioner_id, coalesce(b.happened_at, b.created_datetime))
                             or (o.placed_by <> t.placed_by
                                 and public.session_practitioner_account_counts(o.practitioner_id, o.placed_at))));
$function$
