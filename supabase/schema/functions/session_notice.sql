-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_notice(p_b session_bookings, p_kind text, p_occasion text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion, revision, due_at, facts)
  select p_b.workspace_id, p_kind, p_b.id, p_b.session_id, p_b.member_id, p_occasion, s.revision,
         case when p_kind = 'session_reminder'
              then s.starts_at - make_interval(mins => (public.setting_value(p_b.workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::int)
              else public.business_now(p_b.workspace_id) end,
         case when p_b.paid_kind is null then '{}'::jsonb else jsonb_build_object('paid_kind', p_b.paid_kind) end
    from public.sessions s
   where s.workspace_id = p_b.workspace_id and s.id = p_b.session_id
  on conflict (workspace_id, booking_id, kind, occasion) do nothing
$function$
