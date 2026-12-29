-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_people_columns()
 RETURNS TABLE(table_name text, column_name text, how text, key_name text, columns text[], behind text, behind_column text, belongs text)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  with asks(message, inquiry) as (values (
    $q$case t.message_kind when 'member_note' then exists (select 1 from public.member_notes n where n.id = t.message_id and n.workspace_id = $1)
       when 'inquiry_message' then exists (select 1 from public.space_inquiry_messages m join public.space_inquiries i on i.id = m.inquiry_id
                                            where m.id = t.message_id and i.workspace_id = $1) else false end$q$,
    $q$exists (select 1 from public.space_inquiries i where i.id = t.inquiry_id and i.workspace_id = $1)$q$))
  select w.t, w.c, 'waits', null::text, w.cols, w.behind, w.behind_column, coalesce(w.belongs, 't.workspace_id = $1')
    from asks, lateral (values
      ('account_field_audience_spaces', 'user_id', array['user_id', 'field', 'workspace_id'], null, null, null),
      ('bi_views', 'user_id', array['id', 'workspace_id', 'user_id', 'scope', 'name', 'definition', 'is_default', 'revision', 'last_request_id', 'last_request_digest'], null, null, null),
      ('class_guest_keys', 'account_id', array['workspace_id', 'account_id', 'member_id'], null, null,
       't.workspace_id = $1 and exists (select 1 from public.members m where m.id = t.member_id and m.workspace_id = $1)'),
      ('class_teacher_opt_ins', 'account_id', array['workspace_id', 'practitioner_id', 'member_id', 'account_id'], null, null,
       't.workspace_id = $1 and exists (select 1 from public.members m where m.id = t.member_id and m.workspace_id = $1)
        and exists (select 1 from public.session_practitioners s where s.id = t.practitioner_id and s.workspace_id = $1)'),
      ('guest_participations', 'guest_user_id', array['id', 'workspace_id', 'guest_user_id', 'client_request_id', 'status', 'starts_at', 'ends_at', 'message',
       'host_note', 'requested_at', 'decided_at', 'decided_by', 'cancelled_at', 'revision'], null, null, null),
      ('guest_participation_audit', null, array['participation_id', 'action', 'actor_user_id', 'detail', 'at'], 'guest_participations', 'participation_id',
       'exists (select 1 from public.guest_participations g where g.id = t.participation_id and g.workspace_id = $1)'),
      ('message_reactions', 'user_id', array['id', 'message_kind', 'message_id', 'user_id', 'emoji', 'created_at'], null, null, message),
      ('message_stars', 'user_id', array['id', 'message_kind', 'message_id', 'user_id', 'created_at'], null, null, message),
      ('take_on_row_remarks', 'reader_id', array['row_id', 'workspace_id', 'reader_id', 'remarks'], null, null,
       't.workspace_id = $1 and exists (select 1 from public.take_on_rows r where r.id = t.row_id and r.workspace_id = $1)'),
      ('workspace_favorites', 'user_id', array['user_id', 'workspace_id'], null, null, null),
      ('workspace_ratings', 'user_id', array['user_id', 'workspace_id', 'stars'], null, null, null)
    ) w(t, c, cols, behind, behind_column, belongs)
  union all
  select f.t, f.c, 'fills', coalesce(f.key_name, 'id'), null, null, null, coalesce(f.belongs, 't.workspace_id = $1')
    from asks, lateral (values
      ('guest_participations', 'decided_by', null, null),
      ('invoice_dunning_holds', 'placed_by', null, null),
      ('invoice_dunning_holds', 'released_by', null, null),
      ('members', 'managed_by', null, null),
      ('message_events', 'actor_user_id', null, message),
      ('national_channel_authorisations', 'recorded_by', null, null),
      ('privacy_notices', 'published_by', null, 't.space_id = $1'),
      ('provider_settlement_reviews', 'handled_by', null, null),
      ('retention_holds', 'placed_by', null, null),
      ('retention_holds', 'released_by', null, null),
      -- a closed request takes no change
      ('rights_requests', 'requester_user_id', null, $q$t.workspace_id = $1 and t.status not in ('completed', 'refused')$q$),
      ('sample_data_batches', 'created_by', null, null),
      ('setup_step_drafts', 'updated_by', null, null),
      ('space_inquiries', 'requester_user_id', null, null),
      ('space_inquiry_messages', 'author_user_id', null, inquiry),
      ('workspace_application_messages', 'author_user_id', null, null),
      ('workspace_applications', 'applicant_user_id', 'event_id', null),
      ('workspace_recovery_evidence', 'recorded_by', null, null),
      ('workspace_setup_journeys', 'updated_by', null, null),
      ('workspace_template_applications', 'applied_by', null, null)
    ) f(t, c, key_name, belongs)
$function$
