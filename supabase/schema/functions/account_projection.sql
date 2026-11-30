-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_projection(p_user uuid, p_fields text[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('user_id', p_user)
    || case when 'identity' = any(p_fields) then jsonb_build_object('identity',
         jsonb_build_object('name', coalesce(p.display_name, ''),
                            'avatar_path', p.avatar_path)) else '{}'::jsonb end
    || case when 'about' = any(p_fields) then jsonb_build_object('about',
         jsonb_build_object('profession', coalesce(a.profession, ''),
                            'bio', coalesce(a.bio, ''))) else '{}'::jsonb end
    || case when 'contact_channels' = any(p_fields) then jsonb_build_object('contact_channels',
         jsonb_build_object('whatsapp', coalesce(p.whatsapp, ''),
                            'email', coalesce(p.email, ''))) else '{}'::jsonb end
    || case when 'presence' = any(p_fields) then jsonb_build_object('presence',
         jsonb_build_object('last_seen_at', pr.last_seen_at,
                            'status_text', coalesce(p.status_text, ''))) else '{}'::jsonb end
  from (select 1) one
  left join public.profiles p on p.id = p_user
  left join public.account_about a on a.user_id = p_user
  left join public.presence pr on pr.user_id = p_user;
$function$
