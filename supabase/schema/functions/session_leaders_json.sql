-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_leaders_json(p_session_id uuid, p_public boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('practitioner_id', p.id, 'name', p.display_name, 'role', l.role) order by l.position),
                  '[]'::jsonb)
    from public.session_leaders l join public.session_practitioners p on p.id = l.practitioner_id
   where l.session_id = p_session_id and (not p_public or p.public_consent)
$function$
