-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- An export of the books, the file of a client and a note in it carry the day of their business. The check of a month compares the export
-- with the invoices of that business; the note stands beside the client's visits; and how long a file is kept is counted up to the day of
-- the business (client_record_disposal_run_v1), so a file begun on a date far ahead would have been due for disposal at once.
-- For a business without a chosen date nothing changes: business_now is now(). The real moment stays in created_datetime.

create trigger a0_business_time before insert on public.book_exports for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('exported_at');
create trigger a0_business_time before insert on public.client_records for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('created_at');
create trigger a0_business_time before insert on public.client_record_note_revisions for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('written_at');

-- Two businesses that order from each other may stand on two dates. What each said keeps its own date; which came first is told by the
-- real moments, or a seller on a date years ahead would always come last and the wrong side would be asked for an answer.
create function public.interworkspace_change_moment(p_change public.interworkspace_changes, p_order public.interworkspace_orders) returns timestamptz
language sql stable security definer set search_path to 'public' as $function$
  select case when public.workspace_was_dated(p_order.workspace_id) or public.workspace_was_dated(p_order.buyer_workspace_id)
              then p_change.created_datetime -- real time: only the evidence puts what two businesses said in one order
              else p_change.made_at end
$function$;
revoke execute on function public.interworkspace_change_moment(public.interworkspace_changes, public.interworkspace_orders) from public, anon, authenticated;
comment on function public.interworkspace_change_moment(public.interworkspace_changes, public.interworkspace_orders) is 'The moment that puts the changes of an order between two businesses in their order, also when one of them stands on a chosen date.';

-- Replaces one place of a function; a function that somebody changed there meanwhile stops here instead of being changed in half.
create or replace function pg_temp.patch(p_function text, p_old text, p_new text) returns void language plpgsql as $fn$
declare
  v text;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  if (length(v) - length(replace(v, p_old, ''))) <> length(p_old) then
    raise exception '%: the anchor is not there exactly once', p_function using errcode = 'DKG11';
  end if;
  execute replace(v, p_old, p_new);
end
$fn$;
revoke execute on function pg_temp.patch(text, text, text) from public, anon;
-- A payment that waited for an approval got the real day of it.
select pg_temp.patch('invoice_part_dated_on_approval', 'p.payment_ledger_id), now())', 'p.payment_ledger_id), public.business_now(p.workspace_id))');
select pg_temp.patch('interworkspace_side', 'order by c.made_at, c.side)', 'order by public.interworkspace_change_moment(c, p_order), c.side)');
select pg_temp.patch('interworkspace_sync', 'order by c.made_at, c.side limit 1', 'order by public.interworkspace_change_moment(c, p_order), c.side limit 1');

-- ── What a person sees, may do or owes on a day, and was still read from the clock of the server ──
-- A decision, a setting that ends and an answer between two businesses carry the day of the business that acts.
select pg_temp.patch('stuck_decisions_settle_v1', 'decided_at = now() where', 'decided_at = public.business_now(p_workspace_id) where');
select pg_temp.patch('einvoice_entry_follow_approval', 'decided_at = now()', 'decided_at = public.business_now(new.workspace_id)');
select pg_temp.patch('einvoice_entry_follow_link', 'decided_at = now()', 'decided_at = public.business_now(new.workspace_id)');
select pg_temp.patch('configuration_settings_import', 'set valid_to = now()', 'set valid_to = public.business_now(p_workspace_id)');
select pg_temp.patch('set_counterpart_auto_v1', 'v_since := now();', 'v_since := public.business_now(p_workspace_id);');
select pg_temp.patch('change_counterpart_v1', 'answered_at = now()', 'answered_at = public.business_now(p_workspace_id)');
select pg_temp.patch('propose_counterpart_v1', 'proposed_at = now()', 'proposed_at = public.business_now(v_row.workspace_id)');
select pg_temp.patch('refuse_counterpart_v1', 'answered_at = now()', 'answered_at = public.business_now(p_workspace_id)');
select pg_temp.patch('refuse_counterpart_change_v1', 'answered_at = now()', 'answered_at = public.business_now(p_workspace_id)');
-- the end of an attempt to send stays real; the order it sent was sent on a day of the business
select pg_temp.patch('resolve_purchase_order_send_v1', 'sent_at = coalesce(v_send.finished_at, now())', 'sent_at = case when public.workspace_was_dated(p_workspace_id) then public.business_now(p_workspace_id)
                                               else coalesce(v_send.finished_at, now()) end');
-- The story of an invoice says when it went out by e-mail.
select pg_temp.patch('finish_invoice_email', 'finished_at = now()', 'finished_at = public.business_now(v_send.workspace_id)');
select pg_temp.patch('finish_reminder_email', 'finished_at = now()', 'finished_at = public.business_now(v_send.workspace_id)');
select pg_temp.patch('resolve_invoice_email_v1', 'coalesce(finished_at, now())', 'coalesce(finished_at, public.business_now(v_send.workspace_id))');
select pg_temp.patch('resolve_reminder_email_v1', 'coalesce(finished_at, now())', 'coalesce(finished_at, public.business_now(v_send.workspace_id))');
-- A request about somebody's data that was received today was refused as one from the future, or was overdue the moment it came.
select pg_temp.patch('record_rights_request', 'p_received_at > now()', 'p_received_at > public.business_now(p_workspace_id)');
select pg_temp.patch('record_rights_request', 'p_received_at < now() - interval', 'p_received_at < public.business_now(p_workspace_id) - interval');
select pg_temp.patch('submit_rights_request', 'p_client_request_id, now(), v_tz, public.rights_due_on(now(), v_tz, 1)', 'p_client_request_id, public.business_now(p_workspace_id), v_tz, public.rights_due_on(public.business_now(p_workspace_id), v_tz, 1)');
select pg_temp.patch('extend_rights_request', 'if (now() at time zone', 'if (public.business_now(v_row.workspace_id) at time zone');
select pg_temp.patch('extend_rights_request', 'extension_noticed_at = now()', 'extension_noticed_at = public.business_now(v_row.workspace_id)');
select pg_temp.patch('complete_rights_request', 'completed_at = now()', 'completed_at = public.business_now(v_row.workspace_id)');
-- How long a document is kept, and the paper of the country, are asked for the day of the business.
select pg_temp.patch('retention_assess', 'v_today := (now() at time zone coalesce(v_tz, ''UTC''))::date', 'v_today := (public.business_now(p_workspace_id) at time zone coalesce(v_tz, ''UTC''))::date');
select pg_temp.patch('workspaces_paper_in_country', '(now() at time zone', '(public.business_now(new.id) at time zone');
create trigger a0_business_time before insert on public.retention_holds for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('placed_at');
create trigger a0_business_time before insert on public.client_record_holds for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('placed_at');
create trigger a0_business_time before insert on public.client_record_consents for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('effective_at');
create trigger a0_business_time before insert on public.client_record_assignments for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('assigned_at');
select pg_temp.patch('release_retention_hold', 'released_at = now()', 'released_at = public.business_now(v_hold.workspace_id)');
select pg_temp.patch('client_record_hold_release_v1', 'released_at = now()', 'released_at = public.business_now(p_workspace_id)');
select pg_temp.patch('client_record_assign_v1', 'ended_at = now()', 'ended_at = public.business_now(p_workspace_id)');
-- A VAT number is good for a number of days after its check, and an export of the business counts as recent for a number of days.
select pg_temp.patch('record_vies_check', 'p_consultation, '''')), 80), vies_checked_at = now()', 'p_consultation, '''')), 80), vies_checked_at = public.business_now(n.workspace_id)');
select pg_temp.patch('record_vies_check', '80),
         vies_checked_at = now()', '80),
         vies_checked_at = public.business_now(workspace_id)');
select pg_temp.patch('member_vies_verified', '::timestamptz > now()', '::timestamptz > public.business_now(m.workspace_id)');
create trigger a0_business_time before insert on public.workspace_recovery_evidence for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('recorded_at');
select pg_temp.patch('workspace_readiness', 'v_export >= now()', 'v_export >= public.business_now(p_workspace_id)');
-- Several figures in one answer say the moment each of them says.
select pg_temp.patch('bi_query_batch_v1', '''computed_at'', now()', '''computed_at'', public.business_now(p_workspace_id)');
-- Who belongs to the WhatsApp group of a class, and who left its last class two weeks ago. What was given up has its own day there;
-- a class that was called off has only the evidence, so it counts as called off lately.
select pg_temp.patch('whatsapp_group_is_for', 'p_member, now()', 'p_member, public.business_now(p_group.workspace_id)');
select pg_temp.patch('whatsapp_group_is_for_since', 'p_since < now() as looks_back', 'p_since < public.business_now(p_group.workspace_id) as looks_back, public.workspace_was_dated(p_group.workspace_id) as dated');
select pg_temp.patch('whatsapp_group_is_for_since', 'l.looks_back and s.modified_datetime > p_since', 'l.looks_back and (l.dated or s.modified_datetime > p_since)');
select pg_temp.patch('whatsapp_group_is_for_since', 'l.looks_back and b.modified_datetime > p_since', 'l.looks_back and case when l.dated then coalesce(b.cancelled_at, ''infinity'') else b.modified_datetime end > p_since');
select pg_temp.patch('whatsapp_group_is_for_since', 'l.looks_back and e.modified_datetime > p_since', 'l.looks_back and case when l.dated then coalesce(e.cancelled_at, ''infinity'') else e.modified_datetime end > p_since');
select pg_temp.patch('whatsapp_group_to_take_out', 'now() - make_interval(days => 14) as lately', 'public.business_now(p_workspace_id) - make_interval(days => 14) as lately');
select pg_temp.patch('whatsapp_group_to_take_out', 'then l.lately else now() end', 'then l.lately else public.business_now(p_workspace_id) end');
select pg_temp.patch('whatsapp_group_save_v1', '''at'', now()', '''at'', public.business_now(p_workspace_id)');

-- ── Two businesses that are linked ──
-- Whether a supplier was told of refusals before an invoice came is asked of two businesses that may stand on two dates.
select pg_temp.patch('invoice_link_deliveries_v1', 'public.einvoice_entry_told_since(e) <= d.delivered_at)', 'public.einvoice_entry_told_since(e) <= case when public.workspace_was_dated(d.workspace_id) or public.workspace_was_dated(d.target_workspace_id)
                                then d.created_datetime -- real time: only the evidence puts what two businesses did in one order
                                else d.delivered_at end)');
-- A real business receives nothing that carries a chosen date. Orders, invoices and other servers are refused between a test business and
-- a real one already; the hours of a teacher and the overview of an organisation asked for no such thing.
create function public.dated_beside_real(p_workspace_id uuid, p_other uuid) returns boolean
language sql stable security definer set search_path to 'public' as $function$
  select public.workspace_was_dated(p_workspace_id)
     and exists (select 1 from public.workspaces w where w.id = p_other and w.environment is distinct from 'dev')
$function$;
revoke execute on function public.dated_beside_real(uuid, uuid) from public, anon, authenticated;
comment on function public.dated_beside_real(uuid, uuid) is 'Whether the first business ever had a chosen date and the other is a real one: then nothing of the first may reach the other.';
select pg_temp.patch('party_link_engagements', 'e.practitioner_id = l.practitioner_id', 'e.practitioner_id = l.practitioner_id
     and not public.dated_beside_real(l.workspace_id, l.target_workspace_id)');
select pg_temp.patch('party_link_hours_missing', 'then null
', 'then null
              when public.dated_beside_real(l.workspace_id, l.target_workspace_id) then ''chosen_date''
');
select pg_temp.patch('party_link_hours_v1', '''missing'', case when h.missing is not null', '''missing'', case when h.missing = ''chosen_date'' then h.missing when h.missing is not null');
select pg_temp.patch('organisation_overview_v1', 'and not (w.pair_id is not null and w.environment <> ''prod'')', 'and not (w.pair_id is not null and w.environment <> ''prod'')
       and not public.dated_beside_real(w.id, v_head)');

select public.set_deskilo_schema_version(1546);
