-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stopped_outside_of(p_workspace_id uuid, p_source text)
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
    when 'accountingTransfers' then '{manageBilling,viewFinances}'
    when 'accountingUnclear' then '{manageBilling,viewFinances}'
    when 'passNotices' then '{viewRoster}'
    when 'roomNotices' then '{viewRoster}' end;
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
      -- a connection that does not stand has its own line, and its transfers wait for it. One fault usually stops many: one line
      -- for each year, with the year as its id, because the page shows the transfers of one year.
      select jsonb_agg(to_jsonb(x) order by x.since, x.id) into v_said from (
        select to_char(d.event_date, 'YYYY') as id, 'transfer' as what, min(d.modified_datetime) as since, count(*) as count, -- real time: when it left DesKilo
               case when count(*) = 1 then min(d.document_number) end as label
          from public.accounting_deliveries d
          join public.accounting_connections c on c.id = d.connection_id and c.workspace_id = d.workspace_id
         where d.workspace_id = p_workspace_id and d.status = 'failed' and c.status = 'connected' and c.revoked_at is null
         group by to_char(d.event_date, 'YYYY')) x;
    when 'accountingUnclear' then
      -- no answer, a copy that differs or several copies; and a run that broke off after sending. The page shows the transfers of one
      -- year, so each year is a line of its own, with the year as its id.
      select jsonb_agg(to_jsonb(x) order by x.since, x.id) into v_said from (
        select to_char(d.event_date, 'YYYY') as id, 'unclear' as what, min(coalesce(d.sent_at, d.created_datetime)) as since, count(*) as count, -- real time: when it left DesKilo
               case when count(*) = 1 then min(d.document_number collate "C") end as label
          from public.accounting_deliveries d
          join public.accounting_connections c on c.id = d.connection_id and c.workspace_id = d.workspace_id
         where d.workspace_id = p_workspace_id and c.status = 'connected' and c.revoked_at is null
           and (d.status = 'conflict'
                or (d.status = 'sent' and coalesce(d.sent_at, d.created_datetime) <= now() - c_answer_after)) -- real time: the answer of an accounting program
         group by to_char(d.event_date, 'YYYY')) x;
    when 'passNotices' then
      -- the passes that still run are found first, and only their notices are asked whether they are still true
      select jsonb_agg(to_jsonb(x)) into v_said from (
        select 'passNotice' as what, min(f.since) as since, count(distinct f.member_id) as count
          from (select n as notice, d.modified_datetime as since, d.member_id -- real time: when it left DesKilo
                  from public.session_notice_deliveries d
                  join public.session_notices n on n.id = d.notice_id and n.workspace_id = d.workspace_id
                  join public.session_entitlements e on e.id = n.entitlement_id and e.workspace_id = n.workspace_id
                 where d.workspace_id = p_workspace_id and d.kind = 'session_pass_ending' and d.state in ('failed', 'unknown')
                   and e.state = 'active' and e.valid_until >= (select public.workspace_today(p_workspace_id))
                   and exists (select 1 from public.push_config)
                offset 0) f
         where public.session_notice_drop_reason(f.notice) is null
        having count(*) > 0) x;
    when 'roomNotices' then
      -- the page shows the rooms of one day: the line opens the first day on which one of them is held
      select jsonb_agg(to_jsonb(x)) into v_said from (
        select 'roomNotice' as what, min(f.since) as since, count(distinct f.member_id) as count,
               to_char(min(f.starts_at) at time zone (select w.timezone from public.workspaces w where w.id = p_workspace_id), 'YYYY-MM-DD') as target
          from (select n as notice, d.modified_datetime as since, d.member_id, r.starts_at -- real time: when it left DesKilo
                  from public.session_notice_deliveries d
                  join public.session_notices n on n.id = d.notice_id and n.workspace_id = d.workspace_id
                  join public.session_room_reservations r on r.id = n.room_reservation_id and r.workspace_id = n.workspace_id
                 where d.workspace_id = p_workspace_id and d.kind in ('session_room_reserved', 'session_room_moved') and d.state in ('failed', 'unknown')
                   and r.state <> 'cancelled' and r.ends_at > (select public.business_now(p_workspace_id))
                   and exists (select 1 from public.push_config)
                offset 0) f
         where public.session_notice_drop_reason(f.notice) is null
        having count(*) > 0) x;
  end case;
  return coalesce(v_said, '[]'::jsonb);
end;
$function$
