-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one reader is added; an app of the last release does not call it and reads each list as it did)
--
-- What waits in one business, for the page What needs you and the number on the menu: one read instead of one per list.
-- workspace_waiting_v1(business, only) answers {"figures": {source: {"count": n, ...}}, "failed": [source]}.
--   * It runs with the rights of the caller. Each figure is taken from the table or the function the app reads for that
--     source today, under the same policies, so it tells nobody more than those reads do.
--   * A source whose function is off, or whose permission the caller lacks, is absent: it is not read.
--   * A source whose read is refused is named in "failed" and the others stand. A call that is cancelled or runs out of
--     time gives no answer at all.
--   * "only" limits the answer to the sources it names; a name it does not know is ignored.
-- A figure holds a count and days, no name and no amount. One exception: a single waiting invoice of a linked business
-- comes with what its line says (number, sender, gross, currency, due day). The due count tasks come by day, because the
-- reader decides which days have come.

create or replace function public.workspace_waiting_v1(p_workspace_id uuid, p_only text[] default null)
returns jsonb language plpgsql stable security invoker set search_path = public as $fn$
declare
  v_source text;
  v_said jsonb;
  v_figures jsonb := '{}'::jsonb;
  v_failed jsonb := '[]'::jsonb;
begin
  for v_source in
    select s.id
      from (values
        (1, 'members', '{}'::text[], '{manageMembers}'::text[]),
        (2, 'reversals', '{moneyTab}', '{viewFinances}'),
        (3, 'purchaseApprovals', '{purchases}', '{approveExpenses}'),
        (4, 'settlementReviews', '{onlinePayments}', '{manageIntegrations}'),
        (5, 'linkedInvoices', '{purchases}', '{approveExpenses,viewFinances}'),
        (6, 'eInvoiceInbox', '{einvoiceCustomerDelivery,invoicing}', '{approveExpenses,viewFinances}'),
        (7, 'bankLines', '{bankImport}', '{viewFinances}'),
        (8, 'vatReturns', '{vatDeclarations,invoicing}', '{viewFinances}'),
        (9, 'accountingConnections', '{accountingConnectors,moneyTab}', '{manageBilling}'),
        (10, 'rightsRequests', '{memberDataExport}', '{managePrivacy,manageMembers}'),
        (11, 'linkRequests', '{}', '{manageMembers}'),
        (12, 'stockLow', '{stockReorder,stockManagement}', '{managePurchases}'),
        (13, 'stockCounts', '{stockCounts,stockManagement}', '{approveStockAdjustments}'),
        (14, 'stockCountTasks', '{stockCycleCounts,stockCounts,stockManagement}', '{countStock}'),
        (15, 'stockTransfers', '{stockManagement}', '{manageStock}'),
        (16, 'placeOffers', '{sessions}', '{makeReservations}')) s(at, id, features, permissions)
     where (p_only is null or s.id = any (p_only))
       and not exists (select 1 from unnest(s.permissions) p where public.has_permission(p_workspace_id, p) is not true)
       and not exists (select 1 from unnest(s.features) f where public.feature_effective(p_workspace_id, f) is not true)
       -- only the owner prepares and files a VAT return
       and (s.id <> 'vatReturns' or exists (
             select 1 from public.members me
              where me.workspace_id = p_workspace_id and me.user_id = auth.uid() and me.status = 'active' and me.is_owner))
     order by s.at
  loop
    -- each source stands alone: a refusal of one leaves the others
    begin
      case v_source
        when 'members' then
          -- who waits is said by id, so that a request about the same person is not counted twice
          select jsonb_build_object('count', count(*), 'since', min(m.created_datetime),
                                    'waits', coalesce(jsonb_object_agg(m.id, m.created_datetime), '{}'::jsonb))
            into v_said from public.members m
           where m.workspace_id = p_workspace_id and m.status = 'pending';
        when 'reversals' then
          select jsonb_build_object('count', count(*), 'since', min(i.reversed_at))
            into v_said from public.payment_intents i
           where i.workspace_id = p_workspace_id and i.status = 'reversed' and i.reversal_reviewed_at is null;
        when 'purchaseApprovals' then
          v_said := jsonb_build_object('count',
            public.purchase_approval_page_v1(p_workspace_id, p_limit => 1) -> 'count');
        when 'settlementReviews' then
          select jsonb_build_object('count', count(*))
            into v_said from public.provider_settlement_reviews r
           where r.workspace_id = p_workspace_id and r.handled_at is null;
        when 'linkedInvoices', 'eInvoiceInbox' then
          with received as materialized (
            select i.*, (i.origin = 'linked' or i.source_invoice_id is not null) as delivered
              from public.einvoice_inbox i
             where i.workspace_id = p_workspace_id and i.status = 'received'
          ), linked as materialized (
            -- taken over by a purchase that is a draft or waits for its decision: no longer waiting here
            select r.* from received r
             where r.delivered and public.feature_effective(p_workspace_id, 'purchases')
               and (not exists (select 1 from public.purchase_sources s
                                 where s.workspace_id = p_workspace_id and s.source_kind = 'inbox' and s.source_id = r.id)
                    or exists (select 1 from public.purchase_sources s
                                 join public.purchase_documents d on d.id = s.purchase_id and d.workspace_id = p_workspace_id
                                where s.workspace_id = p_workspace_id and s.source_kind = 'inbox' and s.source_id = r.id
                                  and d.state not in ('draft', 'pending')))
          )
          select case v_source when 'linkedInvoices' then
              jsonb_build_object('count', (select count(*) from linked), 'document', (
                select jsonb_build_object('id', l.id, 'number', l.invoice_number, 'supplier_name', l.supplier_name,
                         'gross_cents', l.gross_cents, 'currency', l.currency, 'due_date', l.due_date,
                         'document_type', l.document_type)
                  from linked l where (select count(*) from linked) = 1))
            else
              jsonb_build_object('count',
                (select count(*) from received r where r.origin is distinct from 'linked'
                    and not exists (select 1 from linked l where l.id = r.id))
                + (select count(*) from public.einvoice_deliveries d
                    where d.workspace_id = p_workspace_id and d.state in ('waiting', 'set_aside')))
            end
            into v_said;
        when 'bankLines' then
          select jsonb_build_object('count', coalesce(sum((s ->> 'open')::bigint), 0))
            into v_said from jsonb_array_elements(public.bank_statements_v1(p_workspace_id)) s;
        when 'vatReturns' then
          select jsonb_build_object('count', count(*), 'since', min(d.created_at))
            into v_said from public.vat_declarations d
           where d.workspace_id = p_workspace_id and d.status not in ('filed', 'submitted');
        when 'accountingConnections' then
          select jsonb_build_object('count', count(*))
            into v_said from jsonb_array_elements(public.accounting_connections_v1(p_workspace_id)) c
           where c ->> 'revoked_at' is null and c ->> 'status' is distinct from 'connected';
        when 'rightsRequests' then
          select jsonb_build_object('count', count(*), 'since', min(r.received_at),
                                    'due', min(coalesce(r.extended_due_on, r.due_on)))
            into v_said from public.rights_requests r
           where r.workspace_id = p_workspace_id and r.status in ('received', 'extended');
        when 'linkRequests' then
          select jsonb_build_object('count', count(*), 'since', min((l ->> 'requested_at')::timestamptz))
            into v_said
            from (select jsonb_array_elements(public.billing_party_links_asked_v1(p_workspace_id)) as l
                  union all
                  select jsonb_array_elements(public.party_links_asked_v1(p_workspace_id))) asked
           where l ->> 'state' = 'requested';
        when 'stockLow' then
          select jsonb_build_object('count', count(*), 'since', min((r ->> 'since')::timestamptz))
            into v_said from jsonb_array_elements(public.stock_low_v1(p_workspace_id) -> 'rows') r;
        when 'stockCounts' then
          v_said := jsonb_build_object('count', jsonb_array_length(public.stock_counts_v1(p_workspace_id, 'recorded')));
        when 'stockCountTasks' then
          -- one row per due day, with the task where the day has one only
          select jsonb_build_object('count', coalesce(sum(x.tasks), 0), 'days', coalesce(jsonb_agg(jsonb_strip_nulls(
                     jsonb_build_object('due', x.due, 'count', x.tasks, 'task', x.task)) order by x.due), '[]'::jsonb))
            into v_said
            from (select t ->> 'due_on' as due, count(*) as tasks,
                         case when count(*) = 1 then min(t ->> 'task_id') end as task
                    from jsonb_array_elements(public.stock_count_tasks_v1(p_workspace_id, 'open')) t
                   group by 1) x;
        when 'stockTransfers' then
          select jsonb_build_object('count', count(*), 'since', min(t.created_datetime))
            into v_said from public.stock_transfers t
           where t.workspace_id = p_workspace_id and t.status <> 'received';
        when 'placeOffers' then
          select jsonb_build_object('count', count(*), 'due', min(b.offered_until))
            into v_said from public.session_bookings b
            join public.members me on me.id = b.member_id
           where b.workspace_id = p_workspace_id and me.workspace_id = p_workspace_id and me.user_id = auth.uid()
             and me.status = 'active' and b.state = 'offered' and b.offered_until > now();
      end case;
      v_figures := v_figures || jsonb_build_object(v_source, jsonb_strip_nulls(v_said));
    exception
      -- the codes the functions above refuse with; anything else ends the call
      when sqlstate 'P0001' or sqlstate '22023' or sqlstate '42501' or sqlstate '0A000' or sqlstate '54000'
        or sqlstate 'DKN01' or sqlstate 'DKG01' or sqlstate 'DKG07' or sqlstate 'DKL02' then
      v_failed := v_failed || to_jsonb(v_source);
    end;
  end loop;
  return jsonb_build_object('figures', v_figures, 'failed', v_failed);
end;
$fn$;
revoke execute on function public.workspace_waiting_v1(uuid, text[]) from public, anon;
grant execute on function public.workspace_waiting_v1(uuid, text[]) to authenticated;
comment on function public.workspace_waiting_v1(uuid, text[]) is
  'What waits in one business, one figure per source of What needs you, read with the rights of the caller.';

select public.set_deskilo_schema_version(1438);
