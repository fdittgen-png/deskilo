-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.export_my_personal_data_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me uuid := auth.uid();
begin
  perform public.mcp_require_native();
  return jsonb_build_object(
    'format', 'deskilo.personal-export',
    'version', 1,
    'exported_at', now(),
    'home', public.personal_home_descriptor(),
    -- jsonb_build_object takes at most 100 arguments: a new key is appended
    -- with || inside an existing entry, never as another pair (#3123).
    'profile', (select (to_jsonb(p) - 'pin_hash') || jsonb_build_object('presence', (select to_jsonb(pr) from public.presence pr where pr.user_id = v_me))
      || jsonb_build_object('birthday', (select b.birthday from public.profile_birthdays b where b.user_id = v_me))
      || jsonb_build_object('sign_in_email', (select u.email from auth.users u where u.id = v_me)) from public.profiles p where p.id = v_me),
    'personal_preferences', (select d.preferences from public.directory_people d
                               join public.profiles p on p.person_id = d.id where p.id = v_me),
    'account_about', (select to_jsonb(a) from public.account_about a where a.user_id = v_me),
    'account_contact_settings', (select to_jsonb(s) from public.account_contact_settings s where s.user_id = v_me),
    'account_field_audience', (select coalesce(jsonb_agg(to_jsonb(a)), '[]'::jsonb)
                                 from public.account_field_audience a where a.user_id = v_me),
    'account_field_audience_spaces', (select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb)
                                        from public.account_field_audience_spaces s where s.user_id = v_me),
    'account_public_profiles', (select coalesce(jsonb_agg(to_jsonb(k)), '[]'::jsonb)
                                  from public.account_public_profiles k where k.user_id = v_me),
    'public_person_cards', (select coalesce(jsonb_agg(to_jsonb(k)), '[]'::jsonb)
                              from public.public_person_cards k where k.user_id = v_me),
    'account_blocks', (select coalesce(jsonb_agg(to_jsonb(k)), '[]'::jsonb)
                         from public.account_blocks k where k.blocker = v_me),
    'account_conversations', (select coalesce(jsonb_agg(to_jsonb(c)), '[]'::jsonb)
                                from public.account_conversations c where v_me in (c.user_a, c.user_b)),
    'account_messages', (select coalesce(jsonb_agg(to_jsonb(m)), '[]'::jsonb)
                           from public.account_messages m
                           join public.account_conversations c on c.id = m.conversation_id
                          where v_me in (c.user_a, c.user_b)),
    'account_group_members', (select coalesce(jsonb_agg(to_jsonb(m)), '[]'::jsonb)
                                from public.account_group_members m where m.user_id = v_me),
    'account_group_messages', (select coalesce(jsonb_agg(to_jsonb(g)), '[]'::jsonb)
                                 from public.account_group_messages g where g.author_id = v_me),
    'message_reactions', (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
                            from public.message_reactions r where r.user_id = v_me),
    'message_stars', (select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb)
                        from public.message_stars s where s.user_id = v_me),
    'workspace_favorites', (select coalesce(jsonb_agg(jsonb_build_object(
                                 'workspace_network_id', f.workspace_network_id,
                                 'workspace_id', f.workspace_id,
                                 'created', f.created_datetime)), '[]'::jsonb)
                              from public.workspace_favorites f where f.user_id = v_me),
    'workspace_ratings', (select coalesce(jsonb_agg(jsonb_build_object(
                               'workspace_id', r.workspace_id, 'stars', r.stars,
                               'created', r.created_datetime)), '[]'::jsonb)
                            from public.workspace_ratings r where r.user_id = v_me),
    'public_directory_sources', (select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb)
                                   from public.public_directory_sources s where s.registered_by = v_me),
    'privacy_notice_acknowledgments', (select coalesce(jsonb_agg(jsonb_build_object(
                                            'version', pn.version, 'acknowledged_at', pa.acknowledged_at,
                                            'legacy', pa.legacy) order by pa.acknowledged_at), '[]'::jsonb)
                                         from public.privacy_notice_acknowledgments pa
                                         join public.privacy_notices pn on pn.id = pa.notice_id
                                        where pa.user_id = v_me and pn.space_id is null),
    'workspace_refs', public.my_personal_workspace_refs_v1() -> 'refs',
    'coverage', jsonb_build_object(
      'covers', 'your personal account on this installation, without any workspace',
      'not_covered', jsonb_build_array(
        jsonb_build_object('store', 'workspaces', 'note', 'each workspace exports its own records on the installation that hosts it'),
        jsonb_build_object('store', 'other_installations', 'note', 'a separate installation is a separate controller'),
        jsonb_build_object('store', 'device_caches', 'note', 'held on your own devices'),
        jsonb_build_object('store', 'operator_backups', 'note', 'restored only by the operator; ask the controller'))))
    || jsonb_build_object('invoice_groups', (select coalesce(jsonb_agg(jsonb_build_object(
         'name', g.name,
         'created', g.created_datetime,
         'invoices', (select coalesce(jsonb_agg(jsonb_build_object(
                         'workspace_network_id', i.network_id,
                         'invoice_id', i.invoice_id,
                         'number', i.label,
                         'added', i.created_datetime) order by i.created_datetime), '[]'::jsonb)
                        from public.personal_invoice_group_items i
                       where i.group_id = g.id and i.user_id = v_me))
         order by g.name), '[]'::jsonb)
       from public.personal_invoice_groups g where g.user_id = v_me))
    -- #4735 M3: the meetings the person arranged, and the invitations they received with their answers
    || jsonb_build_object('account_whatsapp_shares', (select coalesce(jsonb_agg(jsonb_build_object(
                                                          'shared_with', s.shared_with, 'since', s.since) order by s.since, s.shared_with), '[]'::jsonb)
                                                        from public.account_whatsapp_shares s where s.owner_id = v_me))
    || jsonb_build_object('meetings', (select coalesce(jsonb_agg(to_jsonb(m) order by m.starts_at), '[]'::jsonb)
                                         from public.me_meetings m where m.organiser = v_me),
                          'meeting_invitations', (select coalesce(jsonb_agg(jsonb_build_object(
                              'meeting_id', g.meeting_id, 'title', m.title, 'starts_at', m.starts_at,
                              'ends_at', m.ends_at, 'answer', g.answer, 'answered_at', g.answered_at)
                              order by m.starts_at), '[]'::jsonb)
                            from public.me_meeting_guests g join public.me_meetings m on m.id = g.meeting_id
                           where g.user_id = v_me));
end;
$function$
