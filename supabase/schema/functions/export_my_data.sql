-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.export_my_data(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
begin
  v_me := public.my_active_member(p_workspace_id);
  -- #3278: a workspace may turn direct access off; its controllers never are.
  if not coalesce((public.setting_value(p_workspace_id, 'privacy.member_self_service') #>> '{}')::boolean, true)
     and not public.rights_controller(p_workspace_id) then
    -- DKZ01, the privacy family's first code: the sentence stays for an app that reads it (#3632)
    perform public.refuse('DKZ01', '{"reason": "privacy_self_service_off"}'::jsonb,
      'privacy_self_service_off: file a rights request instead');
  end if;
  -- #3858: their dated plan changes and the terms of their invoiced periods
  return jsonb_build_object('term_changes',
    (select coalesce(jsonb_agg(to_jsonb(t)), '[]') from public.member_term_changes t
      where t.member_id = v_me.id),
    'period_terms',
    (select coalesce(jsonb_agg(to_jsonb(p)), '[]') from public.member_period_terms p
      where p.member_id = v_me.id)) || jsonb_build_object(
    'exported_at', now(),
    'public_person_cards', (select coalesce(jsonb_agg(to_jsonb(k)), '[]'::jsonb) from public.public_person_cards k where k.user_id = auth.uid()),
    'account_public_profiles', (select coalesce(jsonb_agg(to_jsonb(k)), '[]'::jsonb) from public.account_public_profiles k where k.user_id = auth.uid()),
    'account_blocks', (select coalesce(jsonb_agg(to_jsonb(k)), '[]'::jsonb) from public.account_blocks k where k.blocker = auth.uid()),
    'account_group_members', (select coalesce(jsonb_agg(to_jsonb(m)), '[]'::jsonb) from public.account_group_members m where m.user_id = auth.uid()),
    'account_group_messages', (select coalesce(jsonb_agg(to_jsonb(g)), '[]'::jsonb) from public.account_group_messages g where g.author_id = auth.uid()),
    'message_reactions', (select coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb) from public.message_reactions r where r.user_id = auth.uid()),
    'message_stars', (select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb) from public.message_stars s where s.user_id = auth.uid()),
    'workspace_favorites', (select coalesce(jsonb_agg(jsonb_build_object('workspace_id', f.workspace_id, 'created', f.created_datetime)), '[]'::jsonb)
                              from public.workspace_favorites f where f.user_id = auth.uid()),
    'workspace_ratings', (select coalesce(jsonb_agg(jsonb_build_object('workspace_id', r.workspace_id, 'stars', r.stars, 'created', r.created_datetime)), '[]'::jsonb)
                            from public.workspace_ratings r where r.user_id = auth.uid()),
    'resource_favorites', (select coalesce(jsonb_agg(jsonb_build_object('workspace_id', f.workspace_id, 'kind', f.kind, 'resource_id', f.resource_id, 'created', f.created_datetime)), '[]'::jsonb)
                             from public.resource_favorites f join public.members m on m.id = f.member_id where m.user_id = auth.uid()),
    'resource_ratings', (select coalesce(jsonb_agg(jsonb_build_object('workspace_id', r.workspace_id, 'kind', r.kind, 'resource_id', r.resource_id, 'stars', r.stars, 'created', r.created_datetime)), '[]'::jsonb)
                           from public.resource_ratings r join public.members m on m.id = r.member_id where m.user_id = auth.uid()),
    'bi_views', (select coalesce(jsonb_agg(jsonb_build_object('workspace_id', bv.workspace_id, 'scope', bv.scope, 'name', bv.name, 'definition', bv.definition, 'is_default', bv.is_default, 'created_at', bv.created_datetime) order by bv.created_datetime), '[]'::jsonb) from public.bi_views bv where bv.user_id = auth.uid()),
    'privacy_notice_acknowledgments', (select coalesce(jsonb_agg(jsonb_build_object('version', pn.version, 'space_id', pn.space_id, 'acknowledged_at', pa.acknowledged_at, 'legacy', pa.legacy) order by pa.acknowledged_at), '[]'::jsonb) from public.privacy_notice_acknowledgments pa join public.privacy_notices pn on pn.id = pa.notice_id where pa.user_id = auth.uid()),
    'rights_requests', (select coalesce(jsonb_agg(to_jsonb(rr) - 'decided_by'), '[]'::jsonb) from public.rights_requests rr where rr.requester_user_id = auth.uid() and rr.workspace_id = p_workspace_id),
    'coverage', jsonb_build_object(
      'covers', 'this workspace on this installation',
      'portability', 'the data you provided and the records of your use are in machine-readable JSON; derived assessments are not',
      'not_covered', jsonb_build_array(
        jsonb_build_object('store', 'other_installations', 'note', 'a separate installation is a separate controller'),
        jsonb_build_object('store', 'device_caches', 'note', 'held on your own devices'),
        jsonb_build_object('store', 'operator_backups', 'note', 'restored only by the operator; ask the controller'))),
    'space_inquiries', (select coalesce(jsonb_agg(to_jsonb(i)), '[]'::jsonb) from public.space_inquiries i where i.requester_user_id = auth.uid()),
    'space_inquiry_messages', (select coalesce(jsonb_agg(to_jsonb(q)), '[]'::jsonb) from public.space_inquiry_messages q where q.author_user_id = auth.uid()),
    'message_events', (select coalesce(jsonb_agg(to_jsonb(e)), '[]'::jsonb) from public.message_events e where e.actor_user_id = auth.uid()),
    'account_field_audience', (select coalesce(jsonb_agg(to_jsonb(a)), '[]'::jsonb) from public.account_field_audience a where a.user_id = auth.uid()),
    'account_field_audience_spaces', (select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb) from public.account_field_audience_spaces s where s.user_id = auth.uid()),
    'account_about', (select to_jsonb(a) from public.account_about a where a.user_id = auth.uid()),
    'public_directory_sources',(select coalesce(jsonb_agg(to_jsonb(s)),'[]'::jsonb) from public.public_directory_sources s where registered_by=auth.uid()),
    'account_contact_settings',(select to_jsonb(s) from public.account_contact_settings s where user_id=auth.uid()),
    'member_public_contact',(select coalesce(jsonb_agg(to_jsonb(s)),'[]'::jsonb) from public.member_public_contact s join public.members m on m.id=s.member_id where m.user_id=auth.uid()),
    'member_employment',(select coalesce(jsonb_agg(to_jsonb(s)),'[]'::jsonb) from public.member_employment s join public.members m on m.id=s.member_id where m.user_id=auth.uid()),
    'session_practitioner_engagement_members',(select coalesce(jsonb_agg(to_jsonb(l) || jsonb_build_object('kind',e.kind,'valid_from',e.valid_from,'valid_until',e.valid_until)),'[]'::jsonb) from public.session_practitioner_engagement_members l join public.session_practitioner_engagements e on e.id=l.engagement_id join public.members m on m.id=l.member_id where m.user_id=auth.uid()),
    'account_conversations',(select coalesce(jsonb_agg(to_jsonb(c)),'[]'::jsonb) from public.account_conversations c where auth.uid() in(user_a,user_b)),
    'account_messages',(select coalesce(jsonb_agg(to_jsonb(m)),'[]'::jsonb) from public.account_messages m join public.account_conversations c on c.id=m.conversation_id where auth.uid() in(c.user_a,c.user_b)),
    'application_messages', (select coalesce(jsonb_agg(to_jsonb(message)),'[]'::jsonb)
      from public.workspace_application_messages message where message.workspace_id=p_workspace_id
        and (message.author_user_id=auth.uid() or exists (select 1 from public.workspace_applications application
          where application.event_id=message.event_id and application.applicant_user_id=auth.uid()))),
    'workspace_applications', (select coalesce(jsonb_agg(to_jsonb(application)),'[]'::jsonb)
      from public.workspace_applications application where application.workspace_id=p_workspace_id
        and application.applicant_user_id=auth.uid()),
    'personal_preferences', (select preferences from public.directory_people where id=v_me.person_id),
    'workspace_preferences', (select preferences from public.member_preference_overrides where member_id=v_me.id),
    'custom_fields', (select coalesce(jsonb_agg(jsonb_build_object(
                          'key', d.key, 'type', d.type,
                          'labels', (select coalesce(jsonb_object_agg(l.locale, l.label), '{}'::jsonb)
                                       from public.workspace_field_labels l
                                      where l.definition_id = d.id),
                          'answer', coalesce(to_jsonb(v.text_value), to_jsonb(v.integer_value),
                                             to_jsonb(v.decimal_value), to_jsonb(v.date_value),
                                             to_jsonb(v.boolean_value), 'null'::jsonb),
                          'choices', (select coalesce(jsonb_agg(o.key), '[]'::jsonb)
                                        from public.workspace_field_value_options vo
                                        join public.workspace_field_options o on o.id = vo.option_id
                                       where vo.value_id = v.id))), '[]')
                        from public.workspace_field_values v
                        join public.workspace_field_definitions d on d.id = v.definition_id
                       where v.member_id = v_me.id),
    'custom_roles', (select coalesce(jsonb_agg(jsonb_build_object(
                         'key', r.key, 'names', r.names,
                         'permissions', r.permissions,
                         'granted_at', rm.created_at)), '[]')
                       from public.workspace_role_members rm
                       join public.workspace_roles r on r.id = rm.role_id
                      where rm.member_id = v_me.id),
    'member', to_jsonb(v_me) - 'user_id',
    -- jsonb_build_object takes at most 100 arguments: a new key is appended
    -- with || inside an existing entry, never as another pair (#3123).
    'profile', (select (to_jsonb(p) - 'pin_hash') || jsonb_build_object('presence', (select to_jsonb(pr) from public.presence pr where pr.user_id = v_me.user_id))
      || jsonb_build_object('birthday', (select b.birthday from public.profile_birthdays b where b.user_id = v_me.user_id)) from public.profiles p where p.id = v_me.user_id),
    'reservations', (select coalesce(jsonb_agg(to_jsonb(r)), '[]') from public.reservations r
                      where r.member_id = v_me.id),
    'ledger', (select coalesce(jsonb_agg(to_jsonb(l)), '[]') from public.ledger_entries l
                where l.member_id = v_me.id),
    'invoices', (select coalesce(jsonb_agg(to_jsonb(i)), '[]') from public.invoices i
                  where i.member_id = v_me.id),
    'messages_sent', (select coalesce(jsonb_agg(to_jsonb(n)), '[]') from public.member_notes n
                       where n.from_member_id = v_me.id),
    'events', (select coalesce(jsonb_agg(to_jsonb(e)), '[]') from public.events e
                where (e.actor_member_id = v_me.id or e.subject_member_id = v_me.id)
                  and e.type not in ('payment_attempt_unreadable', 'stock_low', 'stock_count_overdue', 'einvoice_outcome_unknown')
                  and public.event_type_restriction_holds(e.workspace_id, e.type)
                  and public.booking_event_visible(e.workspace_id, e.reservation_id)),
    'access_log', (select coalesce(jsonb_agg(to_jsonb(a)), '[]') from public.data_access_log a
                    where a.subject_member_id = v_me.id),
    'price_negotiations', (select coalesce(jsonb_agg(to_jsonb(n)), '[]')
                            from public.price_negotiations n
                            where n.member_id = v_me.id),
    'quota_extensions', (select coalesce(jsonb_agg(to_jsonb(q)), '[]')
                          from public.quota_extensions q
                          where q.member_id = v_me.id),
    'usage_records', (select coalesce(jsonb_agg(to_jsonb(u)), '[]')
                       from public.usage_records u
                       where u.member_id = v_me.id),
    'payments', (select coalesce(jsonb_agg(to_jsonb(p)), '[]')
                  from public.payment_intents p
                  where p.member_id = v_me.id),
    'decisions_i_made', (select coalesce(jsonb_agg(to_jsonb(d)), '[]')
                          from public.event_decisions d
                          where d.member_id = v_me.id),
    'badges', (select coalesce(jsonb_agg(jsonb_build_object(
                        'id', b.id,
                        'kind', b.kind,
                        'label', b.label,
                        'created_at', b.created_at,
                        'revoked_at', b.revoked_at)), '[]')
                from public.member_badges b
                where b.member_id = v_me.id),
    'member_credits', (select coalesce(jsonb_agg(to_jsonb(c)), '[]')
                        from public.member_credits c
                        where c.member_id = v_me.id),
    'member_credit_uses', (select coalesce(jsonb_agg(to_jsonb(u)), '[]')
                            from public.member_credit_uses u
                            join public.member_credits c on c.id = u.credit_id
                            where c.member_id = v_me.id)
  ) || jsonb_build_object(
    -- #3632 -- the sessions they booked, the courses they are enrolled in, and what they were told about them.
    'session_bookings', (select coalesce(jsonb_agg(to_jsonb(b)), '[]'::jsonb)
                           from public.session_bookings b
                          where b.workspace_id = p_workspace_id and b.member_id = v_me.id),
    'session_enrolments', (select coalesce(jsonb_agg(to_jsonb(e)), '[]'::jsonb)
                             from public.session_enrolments e
                            where e.workspace_id = p_workspace_id and e.member_id = v_me.id),
    'session_notices', (select coalesce(jsonb_agg(to_jsonb(n)), '[]'::jsonb)
                          from public.session_notices n
                         where n.workspace_id = p_workspace_id and n.member_id = v_me.id),
    -- #3639 -- which notices they chose, and how each notice reached them
    'session_notice_choices', (select coalesce(jsonb_agg(to_jsonb(c)), '[]'::jsonb)
                                 from public.session_notice_choices c
                                where c.workspace_id = p_workspace_id and c.member_id = v_me.id),
    'session_notice_deliveries', (select coalesce(jsonb_agg(to_jsonb(d)), '[]'::jsonb)
                                    from public.session_notice_deliveries d
                                   where d.workspace_id = p_workspace_id and d.member_id = v_me.id),
    -- #3633 -- what they hold: their passes and memberships, what each paid for, the dates frozen, and their monthly
    -- subscriptions with the months billed and the changes dated on them.
    'session_entitlements', (select coalesce(jsonb_agg(to_jsonb(e)), '[]'::jsonb)
                               from public.session_entitlements e
                              where e.workspace_id = p_workspace_id and e.member_id = v_me.id),
    'session_entitlement_uses', (select coalesce(jsonb_agg(to_jsonb(u)), '[]'::jsonb)
                                   from public.session_entitlement_uses u
                                   join public.session_entitlements e on e.workspace_id = u.workspace_id and e.id = u.entitlement_id
                                  where u.workspace_id = p_workspace_id and e.member_id = v_me.id),
    'session_entitlement_freezes', (select coalesce(jsonb_agg(to_jsonb(f)), '[]'::jsonb)
                                      from public.session_entitlement_freezes f
                                      join public.session_entitlements e on e.workspace_id = f.workspace_id and e.id = f.entitlement_id
                                     where f.workspace_id = p_workspace_id and e.member_id = v_me.id),
    'session_subscriptions', (select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb)
                                from public.session_subscriptions s
                               where s.workspace_id = p_workspace_id and s.member_id = v_me.id),
    'session_subscription_periods', (select coalesce(jsonb_agg(to_jsonb(p)), '[]'::jsonb)
                                       from public.session_subscription_periods p
                                       join public.session_subscriptions s on s.workspace_id = p.workspace_id and s.id = p.subscription_id
                                      where p.workspace_id = p_workspace_id and s.member_id = v_me.id),
    'session_subscription_changes', (select coalesce(jsonb_agg(to_jsonb(c)), '[]'::jsonb)
                                       from public.session_subscription_changes c
                                       join public.session_subscriptions s on s.workspace_id = c.workspace_id and s.id = c.subscription_id
                                      where c.workspace_id = p_workspace_id and s.member_id = v_me.id)
  ) || jsonb_build_object(
    'tax_exemption_certificates', (select coalesce(jsonb_agg(to_jsonb(c)), '[]'::jsonb)
                                     from public.tax_exemption_certificates c
                                    where c.workspace_id = p_workspace_id
                                      and c.member_id = v_me.id)
  ) || jsonb_build_object(
    -- #4997 -- their consent to be listed as a teacher in the class directory, without the account id
    'class_teacher_opt_ins', (select coalesce(jsonb_agg(jsonb_build_object(
                                 'workspace_id', t.workspace_id, 'practitioner_id', t.practitioner_id,
                                 'member_id', t.member_id)), '[]'::jsonb)
                                from public.class_teacher_opt_ins t
                               where t.workspace_id = p_workspace_id and t.account_id = auth.uid()),
    -- #4997 -- that a guest key links them to this business's guest record: the key itself never leaves
    'class_guest_keys', (select coalesce(jsonb_agg(jsonb_build_object(
                            'workspace_id', g.workspace_id, 'member_id', g.member_id, 'has_key', true)), '[]'::jsonb)
                           from public.class_guest_keys g
                          where g.workspace_id = p_workspace_id and g.account_id = auth.uid())
  );
end;
$function$
