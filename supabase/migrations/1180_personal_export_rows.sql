-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (the tables export_my_data reads a person's rows from whole change from pairs in the function to rows the same
-- function reads; the answer is unchanged, key for key; nothing is dropped)
--
-- #4352 (before slice 1) -- the tables a person's data export reads whole are ROWS. `export_my_data(ws)` was restated
-- or patched by every migration that added a personal table to it, for a net change of one key. It now reads
-- `personal_export_tables`, filled here with every table it read whole, and a lane that adds a personal table carries
-- its one row between the markers below (gdpr_export_coverage_test reads every block, in migration order, as the
-- exported set, and fails on a later restatement or patch of the function). A key that joins, renames, leaves a
-- column out or answers one object instead of a list stays code in the function.
--
--   * `personal_export_tables(export_key, table_name, person_column, scope, ord)`: one row per key of the export that
--     is a table read whole (every column, as `to_jsonb` of the row). `person_column` names the person and `scope`
--     says against what: `account` (the signed-in account), `account_in_workspace` (that account, in this business
--     only), `account_members` (any member row of that account, in any business), `member` (their member row here)
--     and `member_in_workspace` (that member row, in this business only). Global configuration, read only by the
--     export (a definer); no client reads or writes it.
--   * `export_my_data(ws)` answers the same jsonb as before, key for key: the row-backed keys read the same rows with
--     the same filter, and every other key is the code it was.

create table public.personal_export_tables (
  export_key text primary key check (export_key ~ '^[a-z_][a-z0-9_]*$'),
  table_name text not null check (table_name ~ '^[a-z_][a-z0-9_]*$'),
  person_column text not null check (person_column ~ '^[a-z_][a-z0-9_]*$'),
  scope text not null check (scope in ('account', 'account_in_workspace', 'account_members', 'member', 'member_in_workspace')),
  ord bigint generated always as identity unique
);
select public.ensure_system_columns('personal_export_tables');
select public.ensure_table_guards('public.personal_export_tables');

-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('term_changes', 'member_term_changes', 'member_id', 'member'),
('period_terms', 'member_period_terms', 'member_id', 'member'),
('public_person_cards', 'public_person_cards', 'user_id', 'account'),
('account_public_profiles', 'account_public_profiles', 'user_id', 'account'),
('account_blocks', 'account_blocks', 'blocker', 'account'),
('account_group_members', 'account_group_members', 'user_id', 'account'),
('account_group_messages', 'account_group_messages', 'author_id', 'account'),
('message_reactions', 'message_reactions', 'user_id', 'account'),
('message_stars', 'message_stars', 'user_id', 'account'),
('space_inquiries', 'space_inquiries', 'requester_user_id', 'account'),
('space_inquiry_messages', 'space_inquiry_messages', 'author_user_id', 'account'),
('message_events', 'message_events', 'actor_user_id', 'account'),
('account_field_audience', 'account_field_audience', 'user_id', 'account'),
('account_field_audience_spaces', 'account_field_audience_spaces', 'user_id', 'account'),
('public_directory_sources', 'public_directory_sources', 'registered_by', 'account'),
('member_public_contact', 'member_public_contact', 'member_id', 'account_members'),
('member_employment', 'member_employment', 'member_id', 'account_members'),
('workspace_applications', 'workspace_applications', 'applicant_user_id', 'account_in_workspace'),
('reservations', 'reservations', 'member_id', 'member'),
('ledger', 'ledger_entries', 'member_id', 'member'),
('invoices', 'invoices', 'member_id', 'member'),
('messages_sent', 'member_notes', 'from_member_id', 'member'),
('access_log', 'data_access_log', 'subject_member_id', 'member'),
('price_negotiations', 'price_negotiations', 'member_id', 'member'),
('quota_extensions', 'quota_extensions', 'member_id', 'member'),
('usage_records', 'usage_records', 'member_id', 'member'),
('payments', 'payment_intents', 'member_id', 'member'),
('decisions_i_made', 'event_decisions', 'member_id', 'member'),
('member_credits', 'member_credits', 'member_id', 'member'),
('session_bookings', 'session_bookings', 'member_id', 'member_in_workspace'),
('session_enrolments', 'session_enrolments', 'member_id', 'member_in_workspace'),
('session_notices', 'session_notices', 'member_id', 'member_in_workspace'),
('session_notice_choices', 'session_notice_choices', 'member_id', 'member_in_workspace'),
('session_notice_deliveries', 'session_notice_deliveries', 'member_id', 'member_in_workspace'),
('session_entitlements', 'session_entitlements', 'member_id', 'member_in_workspace'),
('session_subscriptions', 'session_subscriptions', 'member_id', 'member_in_workspace'),
('tax_exemption_certificates', 'tax_exemption_certificates', 'member_id', 'member_in_workspace');
-- END PERSONAL EXPORT ROWS

-- export_my_data whole, once more (its live body: 1081 as patched by 1159 and 1166): the keys read whole come from the
-- rows above; the rest is its code unchanged.
-- restates 1081: 24 of 140 lines change
create or replace function public.export_my_data(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_out jsonb;
  v_entry record;
  v_rows jsonb;
begin
  v_me := public.my_active_member(p_workspace_id);
  -- #3278: a workspace may turn direct access off; its controllers never are.
  if not coalesce((public.setting_value(p_workspace_id, 'privacy.member_self_service') #>> '{}')::boolean, true)
     and not public.rights_controller(p_workspace_id) then
    -- DKZ01, the privacy family's first code: the sentence stays for an app that reads it (#3632)
    perform public.refuse('DKZ01', '{"reason": "privacy_self_service_off"}'::jsonb,
      'privacy_self_service_off: file a rights request instead');
  end if;
  -- the keys that join, rename, leave a column out or answer one object; a table read whole is a row of
  -- personal_export_tables, never another pair here (#4352)
  v_out := jsonb_build_object(
    'exported_at', now(),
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
    'account_about', (select to_jsonb(a) from public.account_about a where a.user_id = auth.uid()),
    'account_contact_settings',(select to_jsonb(s) from public.account_contact_settings s where user_id=auth.uid()),
    'account_conversations',(select coalesce(jsonb_agg(to_jsonb(c)),'[]'::jsonb) from public.account_conversations c where auth.uid() in(user_a,user_b)),
    'account_messages',(select coalesce(jsonb_agg(to_jsonb(m)),'[]'::jsonb) from public.account_messages m join public.account_conversations c on c.id=m.conversation_id where auth.uid() in(c.user_a,c.user_b)),
    'application_messages', (select coalesce(jsonb_agg(to_jsonb(message)),'[]'::jsonb)
      from public.workspace_application_messages message where message.workspace_id=p_workspace_id
        and (message.author_user_id=auth.uid() or exists (select 1 from public.workspace_applications application
          where application.event_id=message.event_id and application.applicant_user_id=auth.uid()))),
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
    'profile', (select (to_jsonb(p) - 'pin_hash') || jsonb_build_object('presence', (select to_jsonb(pr) from public.presence pr where pr.user_id = v_me.user_id))
      || jsonb_build_object('birthday', (select b.birthday from public.profile_birthdays b where b.user_id = v_me.user_id)) from public.profiles p where p.id = v_me.user_id),
    'events', (select coalesce(jsonb_agg(to_jsonb(e)), '[]') from public.events e
                where (e.actor_member_id = v_me.id or e.subject_member_id = v_me.id)
                  and e.type not in ('payment_attempt_unreadable', 'stock_low', 'stock_count_overdue', 'einvoice_outcome_unknown')
                  and public.event_type_restriction_holds(e.workspace_id, e.type)
                  and public.booking_event_visible(e.workspace_id, e.reservation_id)),
    'badges', (select coalesce(jsonb_agg(jsonb_build_object(
                        'id', b.id,
                        'kind', b.kind,
                        'label', b.label,
                        'created_at', b.created_at,
                        'revoked_at', b.revoked_at)), '[]')
                from public.member_badges b
                where b.member_id = v_me.id),
    'member_credit_uses', (select coalesce(jsonb_agg(to_jsonb(u)), '[]')
                            from public.member_credit_uses u
                            join public.member_credits c on c.id = u.credit_id
                            where c.member_id = v_me.id),
    -- #3633 -- the uses and freezes of what they hold, and the months and changes of their subscriptions
    'session_entitlement_uses', (select coalesce(jsonb_agg(to_jsonb(u)), '[]'::jsonb)
                                   from public.session_entitlement_uses u
                                   join public.session_entitlements e on e.workspace_id = u.workspace_id and e.id = u.entitlement_id
                                  where u.workspace_id = p_workspace_id and e.member_id = v_me.id),
    'session_entitlement_freezes', (select coalesce(jsonb_agg(to_jsonb(f)), '[]'::jsonb)
                                      from public.session_entitlement_freezes f
                                      join public.session_entitlements e on e.workspace_id = f.workspace_id and e.id = f.entitlement_id
                                     where f.workspace_id = p_workspace_id and e.member_id = v_me.id),
    'session_subscription_periods', (select coalesce(jsonb_agg(to_jsonb(p)), '[]'::jsonb)
                                       from public.session_subscription_periods p
                                       join public.session_subscriptions s on s.workspace_id = p.workspace_id and s.id = p.subscription_id
                                      where p.workspace_id = p_workspace_id and s.member_id = v_me.id),
    'session_subscription_changes', (select coalesce(jsonb_agg(to_jsonb(c)), '[]'::jsonb)
                                       from public.session_subscription_changes c
                                       join public.session_subscriptions s on s.workspace_id = c.workspace_id and s.id = c.subscription_id
                                      where c.workspace_id = p_workspace_id and s.member_id = v_me.id),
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
  -- #4352 -- every table read whole: its rows that name this person, by the row's person column and scope
  for v_entry in select t.export_key, t.table_name, t.person_column, t.scope
                   from public.personal_export_tables t order by t.ord loop
    execute format('select coalesce(jsonb_agg(to_jsonb(t)), ''[]''::jsonb) from public.%I t where %s', v_entry.table_name,
      case v_entry.scope
        when 'account' then format('t.%I = $2', v_entry.person_column)
        when 'account_in_workspace' then format('t.workspace_id = $3 and t.%I = $2', v_entry.person_column)
        when 'account_members' then format('t.%I in (select m.id from public.members m where m.user_id = auth.uid())', v_entry.person_column)
        when 'member' then format('t.%I = $1', v_entry.person_column)
        else format('t.workspace_id = $3 and t.%I = $1', v_entry.person_column)
      end)
      into v_rows using v_me.id, auth.uid(), p_workspace_id;
    v_out := v_out || jsonb_build_object(v_entry.export_key, v_rows);
  end loop;
  return v_out;
end;
$function$;
revoke execute on function public.export_my_data(uuid) from public, anon;
grant execute on function public.export_my_data(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1180);
