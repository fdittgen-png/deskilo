-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_workspace_document(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
 select (d || coalesce(page.document, '{}'::jsonb)
  || case when nullif(page.document->>'latitude','') is not null
   and nullif(page.document->>'longitude','') is not null then
    jsonb_build_object('latitude',page.document->>'latitude','longitude',page.document->>'longitude')
   else '{}'::jsonb end
  || jsonb_build_object('name', w.name, 'currency', w.currency_code,
   'address', coalesce(d ->> 'address', ''),
   'booking_unit', coalesce(w.booking_rules ->> 'granularity', 'flexible'),
   'contacts', coalesce((select jsonb_agg(jsonb_build_object('user_id', m.user_id,
     'name', coalesce(p.display_name, m.managed_name, ''), 'owner', m.is_owner,
     'available', coalesce(s.available, false)) order by m.is_owner desc, m.id)
    from public.members m left join public.profiles p on p.id = m.user_id
    left join public.account_contact_settings s on s.user_id = m.user_id
    left join public.member_public_contact c on c.member_id = m.id
    where m.workspace_id = w.id and m.status = 'active' and
     (m.is_owner or (m.is_admin and c.visible))), '[]'::jsonb))
  || public.public_workspace_offer(w.id)
  || jsonb_build_object('opening_hours',public.public_opening_hours(w.booking_rules,w.timezone,
     page.document->>'opening_hours',public.feature_effective(w.id,'placeBooking'))))
 from public.workspaces w
 left join public.workspace_public_pages page on page.workspace_id = w.id
 cross join lateral (select public.workspace_public_defaults(w.id) as d) defaults
 where w.id = p_workspace;
$function$
