-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- What stopped halfway outside DesKilo is told to whoever may act on it.
--
--   * stopped_outside_v1 reads the sources it is asked for in one request: card payments without an answer, signatures of sales without one, e-mails nobody
--     knows the outcome of, notices of classes that did not arrive, and transfers to the accounting that failed while the connection
--     stands. It changes nothing, and what is still tried by itself is not in it.
--   * It asks for the right to act on the source, and refuses without it (DKN01).
--   * instance_refused_statuses_v1 tells the operator of the server which joined server refused a status message for good, how many
--     and since when. It names no person.
--   * instance_refused_statuses_again_v1 puts the refused messages for one server back in the queue as they are. A message is only
--     accepted until its own time ends, so one past it stays as it is and is counted as late.
--   * instance_refused_statuses_settle_v1 records that the operator settled refused messages with the operator of the other server: a
--     note, who and when, on the message itself. It sends nothing, the message stays refused, and a second time changes nothing.
--     instance_settled_statuses_v1 lists them. It names no person either.

-- ── what stopped halfway in a business ──────────────────────────────────────────────────────────────────────
-- The things of one source that wait for a person, the oldest first: what it is, since when, the document and the amount where there is
-- one, how many it stands for, and the record its page opens.
create or replace function public.stopped_outside_of(p_workspace_id uuid, p_source text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- so long a card payment or a signature may still be under way
  c_answer_after constant interval := make_interval(mins => 15);
  -- so many things are named one by one; the next ones follow when these are solved
  c_named constant int := 20;
  v_needs text[] := case p_source
    when 'cardPayments' then '{issueInvoices}'::text[]
    when 'tillSignatures' then '{issueInvoices}'
    when 'invoiceMails' then '{issueInvoices}'
    when 'orderMails' then '{managePurchases}'
    when 'classNotices' then '{viewRoster}'
    when 'accountingTransfers' then '{manageBilling,viewFinances}' end;
  v_said jsonb;
begin
  if public.mcp_is_delegated() or v_needs is null
     or exists (select 1 from unnest(v_needs) p where public.has_permission(p_workspace_id, p) is not true) then
    raise exception 'what stopped outside is told to whoever may act on it' using errcode = 'DKN01';
  end if;
  case p_source
    when 'cardPayments' then
      -- an unknown one is settled by somebody who sees the finances, so nobody else is told of it
      select jsonb_agg(to_jsonb(x) order by x.since, x.id) into v_said from (
        select t.id, t.state as what, t.created_datetime as since, t.amount_minor as minor, r.currency, 1 as count, t.receipt_id as target -- real time: when it left DesKilo
          from public.counter_tenders t
          join public.counter_receipts r on r.id = t.receipt_id and r.workspace_id = t.workspace_id
         where t.workspace_id = p_workspace_id and t.kind = 'card' and t.state in ('requested', 'unknown')
           and t.created_datetime <= now() - c_answer_after -- real time: the answer of a terminal
           and (t.state = 'requested' or public.has_permission(p_workspace_id, 'viewFinances'))
         order by t.created_datetime, t.id limit c_named) x; -- real time: when it left DesKilo
    when 'tillSignatures' then
      -- a sweep that has just tried again is under way too
      select jsonb_agg(to_jsonb(x) order by x.since, x.id) into v_said from (
        select s.id, case when s.close_reason is null then s.state else 'left' end as what, s.created_datetime as since, -- real time: when it left DesKilo
               r.total_minor as minor, r.currency, 1 as count, s.receipt_id as target
          from public.counter_tse_transactions s
          left join public.counter_receipts r on r.id = s.receipt_id and r.workspace_id = s.workspace_id
         where s.workspace_id = p_workspace_id and s.state in ('requested', 'unknown')
           and greatest(s.created_datetime, s.close_tried_at) <= now() - c_answer_after -- real time: the answer of a signing service
         order by s.created_datetime, s.id limit c_named) x; -- real time: when it left DesKilo
    when 'invoiceMails' then
      select jsonb_agg(to_jsonb(x) order by x.since, x.id) into v_said from (
        select m.id, m.what, m.since, i.number as label, i.total_cents as minor, i.currency, 1 as count, m.invoice_id as target
          from (select e.id, 'invoice' as what, e.created_datetime as since, e.invoice_id -- real time: when it left DesKilo
                  from public.invoice_email_sends e where e.workspace_id = p_workspace_id and e.state = 'unconfirmed'
                union all
                select e.id, 'reminder', e.created_datetime, e.invoice_id -- real time: when it left DesKilo
                  from public.reminder_email_sends e where e.workspace_id = p_workspace_id and e.state = 'unconfirmed') m
          join public.invoices i on i.id = m.invoice_id and i.workspace_id = p_workspace_id
         order by m.since, m.id limit c_named) x;
    when 'orderMails' then
      select jsonb_agg(to_jsonb(x) order by x.since, x.id) into v_said from (
        select e.id, 'order' as what, e.created_datetime as since, o.document_number as label, 1 as count, e.order_id as target -- real time: when it left DesKilo
          from public.purchase_order_sends e
          join public.purchase_orders o on o.id = e.order_id and o.workspace_id = e.workspace_id
         where e.workspace_id = p_workspace_id and e.state = 'unconfirmed'
         order by e.created_datetime, e.id limit c_named) x; -- real time: when it left DesKilo
    when 'classNotices' then
      -- one line for a class, until it begins: then the notice has no use any more. Where no push is set up nothing left DesKilo.
      select jsonb_agg(to_jsonb(x) order by x.since, x.id) into v_said from (
        select s.id, 'notice' as what, min(d.modified_datetime) as since, count(distinct d.member_id) as count, s.id as target -- real time: when it left DesKilo
          from public.session_notice_deliveries d
          join public.session_notices n on n.id = d.notice_id and n.workspace_id = d.workspace_id
          join public.sessions s on s.id = n.session_id and s.workspace_id = n.workspace_id
         where d.workspace_id = p_workspace_id and d.state in ('failed', 'unknown')
           and s.starts_at > public.business_now(p_workspace_id)
           and exists (select 1 from public.push_config)
         group by s.id order by min(d.modified_datetime), s.id limit c_named) x; -- real time: when it left DesKilo
    when 'accountingTransfers' then
      -- a connection that does not stand has its own line, and its transfers wait for it. One fault usually stops many: one line.
      select jsonb_agg(to_jsonb(x)) into v_said from (
        select 'transfer' as what, min(d.modified_datetime) as since, count(*) as count, -- real time: when it left DesKilo
               case when count(*) = 1 then min(d.document_number) end as label
          from public.accounting_deliveries d
          join public.accounting_connections c on c.id = d.connection_id and c.workspace_id = d.workspace_id
         where d.workspace_id = p_workspace_id and d.status = 'failed' and c.status = 'connected' and c.revoked_at is null
        having count(*) > 0) x;
  end case;
  return coalesce(v_said, '[]'::jsonb);
end;
$function$;
revoke execute on function public.stopped_outside_of(uuid, text) from public, anon, authenticated;
comment on function public.stopped_outside_of(uuid, text) is 'What stopped halfway outside DesKilo in one source of a business, for whoever may act on it.';

-- Several sources in one request, by their names: the page asks for all that are open to the person at once. One without the right
-- refuses the whole request, because the app asks only for what the person may act on.
create or replace function public.stopped_outside_v1(p_workspace_id uuid, p_sources text[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(s, public.stopped_outside_of(p_workspace_id, s)), '{}'::jsonb) from unnest(p_sources) s;
$function$;
revoke execute on function public.stopped_outside_v1(uuid, text[]) from public, anon;
grant execute on function public.stopped_outside_v1(uuid, text[]) to authenticated;
comment on function public.stopped_outside_v1(uuid, text[]) is 'What stopped halfway outside DesKilo in the named sources of a business, for whoever may act on them.';

-- ── what a joined server refused ────────────────────────────────────────────────────────────────────────────
-- An operator may settle a refused message with the operator of the other server: when, who and how. The message stays refused.
-- audience: all row readers (no app role reads identity_status_outbox itself, instance_settled_statuses_v1 answers for it)
alter table public.identity_status_outbox
  add column if not exists handled_at timestamptz,
  add column if not exists handled_by uuid references auth.users(id) on delete set null,
  add column if not exists handled_note text;
alter table public.identity_status_outbox drop constraint if exists identity_status_outbox_handled_check;
alter table public.identity_status_outbox add constraint identity_status_outbox_handled_check
  check ((handled_at is null) = (handled_note is null) and char_length(handled_note) between 1 and 500);
comment on column public.identity_status_outbox.handled_at is 'When an operator settled the refused message in another way; null while it waits or was never refused.';
comment on column public.identity_status_outbox.handled_by is 'The operator who settled it; null once that account is gone.';
comment on column public.identity_status_outbox.handled_note is 'With whom and how it was settled, in the words of the operator.';

-- The refused messages that still say the newest about a person to a server that is joined, and that no operator has settled.
create or replace function public.identity_status_refused_now()
 RETURNS SETOF public.identity_status_outbox
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select o.*
    from public.identity_status_outbox o
    join public.enrolled_installations e on e.installation_id = o.target_installation_id and e.enabled
   where o.state = 'refused' and o.handled_at is null
     and not exists (select 1 from public.identity_status_outbox n
                      where n.target_installation_id = o.target_installation_id and n.issuer = o.issuer
                        and n.subject = o.subject and n.revision > o.revision and n.state <> 'expired');
$function$;
revoke execute on function public.identity_status_refused_now() from public, anon, authenticated;
comment on function public.identity_status_refused_now() is 'The refused status messages that no newer one replaced and no operator settled, for servers that are joined.';

-- Whether a message can still be accepted: its own time must last until the queue has sent it and the answer is here.
create or replace function public.identity_status_in_time(p_valid_until timestamptz)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select p_valid_until > now() + public.federation_answer_wait(); -- real time: the validity of a signed message
$function$;
revoke execute on function public.identity_status_in_time(timestamptz) from public, anon, authenticated;
comment on function public.identity_status_in_time(timestamptz) is 'Whether a status message sent now arrives within its own time.';

-- For the operator: each joined server that refused, since when, how many, whether they can be sent again, and the ids of the messages,
-- so that settling them means the ones that were shown.
create or replace function public.instance_refused_statuses_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.installation_id, 'server', x.origin, 'since', x.since,
                                                       'count', x.count, 'again', x.again, 'messages', x.messages) order by x.since, x.origin collate "C")
    from (select e.installation_id, e.origin, min(coalesce(o.last_attempt_at, o.issued_at)) as since, count(*) as count,
                 bool_or(public.identity_status_in_time(o.valid_until)) as again, jsonb_agg(o.event_id order by o.revision) as messages
            from public.identity_status_refused_now() o
            join public.enrolled_installations e on e.installation_id = o.target_installation_id
           group by e.installation_id, e.origin) x), '[]'::jsonb);
end;
$function$;
revoke execute on function public.instance_refused_statuses_v1() from public, anon;
grant execute on function public.instance_refused_statuses_v1() to authenticated;
comment on function public.instance_refused_statuses_v1() is 'Which joined servers refused a status message for good, for the operator; it names no person.';

-- The operator sends the refused messages for one server again, the same ones: the queue takes them at its next run. A second tap
-- finds none refused. Answers how many go again and how many are past their time.
create or replace function public.instance_refused_statuses_again_v1(p_installation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_again int;
  v_late int;
begin
  perform public.instance_operator_require(true);
  update public.identity_status_outbox o set state = 'pending'
   where o.state = 'refused' and o.target_installation_id = p_installation_id
     and o.event_id in (select r.event_id from public.identity_status_refused_now() r)
     and public.identity_status_in_time(o.valid_until);
  get diagnostics v_again = row_count;
  select count(*) into v_late from public.identity_status_refused_now() r
   where r.target_installation_id = p_installation_id and not public.identity_status_in_time(r.valid_until);
  return jsonb_build_object('again', v_again, 'late', v_late);
end;
$function$;
revoke execute on function public.instance_refused_statuses_again_v1(uuid) from public, anon;
grant execute on function public.instance_refused_statuses_again_v1(uuid) to authenticated;
comment on function public.instance_refused_statuses_again_v1(uuid) is 'Sends the refused status messages for one joined server again, as they are; the operator only.';

-- The operator settled refused messages with the operator of the other server, in another way than by this queue: the note says with
-- whom and how. Nothing is sent. One that is settled already keeps its first note, also when two operators do it at the same time.
create or replace function public.instance_refused_statuses_settle_v1(p_messages uuid[], p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_note text := regexp_replace(coalesce(p_note, ''), '^\s+|\s+$', '', 'g');
  v_settled int;
begin
  perform public.instance_operator_require(true);
  if v_note = '' then
    perform public.refuse('DKN02', jsonb_build_object('reason', 'settle_note_missing'), 'a note is required');
  end if;
  if char_length(v_note) > 500 then
    perform public.refuse('DKN02', jsonb_build_object('reason', 'settle_note_too_long'), 'the note has at most 500 characters');
  end if;
  update public.identity_status_outbox o
     set handled_at = now(), handled_by = auth.uid(), handled_note = v_note -- real time: when the operator settled it
   where o.event_id = any(p_messages) and o.state = 'refused' and o.handled_at is null;
  get diagnostics v_settled = row_count;
  return jsonb_build_object('settled', v_settled);
end;
$function$;
revoke execute on function public.instance_refused_statuses_settle_v1(uuid[], text) from public, anon;
grant execute on function public.instance_refused_statuses_settle_v1(uuid[], text) to authenticated;
comment on function public.instance_refused_statuses_settle_v1(uuid[], text) is 'Records that refused status messages were settled with the operator of the other server; sends nothing; the operator only.';

-- For the operator: what was settled last, the newest first: the server, how many messages, the note, who and when.
create or replace function public.instance_settled_statuses_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(false);
  return coalesce((select jsonb_agg(jsonb_build_object('server', x.origin, 'count', x.count, 'note', x.handled_note, 'at', x.handled_at,
      'who', coalesce(nullif(public.profile_full_name(p), ''), nullif(p.display_name, ''), split_part(u.email, '@', 1)))
      order by x.handled_at desc, x.origin collate "C")
    from (select e.origin, o.handled_note, o.handled_at, o.handled_by, count(*) as count
            from public.identity_status_outbox o
            join public.enrolled_installations e on e.installation_id = o.target_installation_id
           where o.handled_at is not null
           group by e.origin, o.handled_note, o.handled_at, o.handled_by
           order by o.handled_at desc, e.origin collate "C"
           limit 20) x
    left join auth.users u on u.id = x.handled_by
    left join public.profiles p on p.id = x.handled_by), '[]'::jsonb);
end;
$function$;
revoke execute on function public.instance_settled_statuses_v1() from public, anon;
grant execute on function public.instance_settled_statuses_v1() to authenticated;
comment on function public.instance_settled_statuses_v1() is 'The refused status messages that operators settled, with note, name and time, for the operator; it names no person the messages are about.';

select public.set_deskilo_schema_version(1566);
