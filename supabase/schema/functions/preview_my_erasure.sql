-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_my_erasure(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_country text;
  v_needs jsonb;
begin
  v_me := public.my_erasable_member(p_workspace_id);
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_needs := public.profile_needs(v_me.user_id, v_me.id);
  return jsonb_build_object(
    'removed', jsonb_build_array(
      jsonb_build_object('store', 'messages_sent', 'count',
        (select count(*) from public.member_notes where from_member_id = any (public.member_records(v_me.id)))),
      jsonb_build_object('store', 'custom_answers', 'count',
        (select count(*) from public.workspace_field_values v
          where v.member_id = any (public.member_records(v_me.id)) and v.held_until is null
            and not exists (select 1 from public.workspace_field_retention_holds h
                             where h.definition_id = v.definition_id))),
      jsonb_build_object('store', 'absences', 'count',
        (select count(*) from public.member_absences where member_id = any (public.member_records(v_me.id)))),
      jsonb_build_object('store', 'profile', 'count', case when v_needs = '[]'::jsonb then 1 else 0 end,
        'note', case when v_needs = '[]'::jsonb then 'name, contact and identity details, address, birthday, photo, WhatsApp, status and VAT id are cleared'
                     else 'kept while something else of yours needs it' end)),
    'restricted', jsonb_build_array(
      jsonb_build_object('store', 'open_reservations', 'count',
        (select count(*) from public.reservations
          where member_id = any (public.member_records(v_me.id)) and status in ('reserved', 'checked_in')),
        'note', 'cancelled')),
    'retained', jsonb_build_array(
      jsonb_build_object('store', 'invoices', 'count',
        (select count(*) from public.invoices where member_id = any (public.member_records(v_me.id))),
        'basis', 'accounting evidence the space must keep; issued documents are not rewritten',
        'period', coalesce((public.retention_rule_for(p_workspace_id, 'invoice') ->> 'years') || ' years'
                           || case when public.retention_rule_for(p_workspace_id, 'invoice') ->> 'from' = 'fiscal_year_end'
                                   then ' from the end of the fiscal year' else ' from the document date' end
                           || ' (' || (case when public.retention_rule_for(p_workspace_id, 'invoice') ->> 'country' = '*' then 'default rule'
                                            else public.retention_rule_for(p_workspace_id, 'invoice') ->> 'country' end) || ')',
                           'the statutory accounting period of ' || coalesce(v_country, 'the workspace''s country')),
        'until', public.retention_member_records(p_workspace_id, v_me.id, 'invoices') ->> 'retain_until',
        'retention', public.retention_member_records(p_workspace_id, v_me.id, 'invoices')),
      jsonb_build_object('store', 'ledger_entries', 'count',
        (select count(*) from public.ledger_entries where member_id = any (public.member_records(v_me.id))),
        'basis', 'the space''s accounts',
        'period', coalesce((public.retention_rule_for(p_workspace_id, 'books') ->> 'years') || ' years'
                           || case when public.retention_rule_for(p_workspace_id, 'books') ->> 'from' = 'fiscal_year_end'
                                   then ' from the end of the fiscal year' else ' from the document date' end
                           || ' (' || (case when public.retention_rule_for(p_workspace_id, 'books') ->> 'country' = '*' then 'default rule'
                                            else public.retention_rule_for(p_workspace_id, 'books') ->> 'country' end) || ')',
                           'the statutory accounting period of ' || coalesce(v_country, 'the workspace''s country')),
        'until', public.retention_member_records(p_workspace_id, v_me.id, 'ledger_entries') ->> 'retain_until',
        'retention', public.retention_member_records(p_workspace_id, v_me.id, 'ledger_entries')),
      jsonb_build_object('store', 'past_reservations', 'count',
        (select count(*) from public.reservations
          where member_id = any (public.member_records(v_me.id)) and status not in ('reserved', 'checked_in')),
        'basis', 'the space''s occupancy record',
        'period', 'the workspace''s booking-history limit'),
      jsonb_build_object('store', 'membership_row', 'count', 1,
        'basis', 'links the retained records above; pseudonymous (a UUID), not anonymous',
        'period', 'the life of the space'),
      jsonb_build_object('store', 'client_records',
        'basis', 'the business keeps what it must keep by its own duty',
        'period', 'until that duty ends'),
      jsonb_build_object('store', 'custom_answers_under_hold', 'count',
        (select count(*) from public.workspace_field_values v
          join public.workspace_field_retention_holds h on h.definition_id = v.definition_id
          where v.member_id = any (public.member_records(v_me.id))),
        'basis', 'a retention hold the owner documented for that question',
        'period', 'the hold''s own period, then deleted'))
      -- why the profile stays; one that goes is named among what is removed
      || case when v_needs = '[]'::jsonb then '[]'::jsonb
              else jsonb_build_array(jsonb_build_object('store', 'profile', 'count', 1, 'kept_for', v_needs)) end,
    'pending_external', jsonb_build_array(
      jsonb_build_object('store', 'other_installations',
        'note', 'another DesKilo installation is a separate controller; ask it directly'),
      jsonb_build_object('store', 'device_caches',
        'note', 'cleared when you sign out of each device'),
      jsonb_build_object('store', 'operator_backups',
        'note', 'expire on the operator''s backup rotation'))
  );
end $function$
