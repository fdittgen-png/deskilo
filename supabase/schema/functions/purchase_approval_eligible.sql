-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_approval_eligible(p_workspace_id uuid, p_member_id uuid)
 RETURNS TABLE(id uuid, created_datetime timestamp with time zone, revision integer, can_approve boolean, can_reject boolean, gross_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- whether the member may decide any bill of their own, being the only one who can or the owner on the test side, is
  -- asked once, not for every bill of theirs: without an amount the limit of the business is no answer
  with alone as materialized (
    select public.may_decide_own(p_workspace_id, 'approveExpenses', p_member_id) is not null as any_amount)
  select d.id, d.created_datetime, d.revision, rule.may_approve, not maker.is_maker or alone.any_amount, totals.gross_cents
    from alone
    cross join public.purchase_documents d
    join public.workspaces w on w.id = d.workspace_id
    left join public.document_exchange_rates x
      on x.workspace_id = d.workspace_id and x.document_kind = 'purchase' and x.document_id = d.id
     and x.currency = d.currency and x.functional_currency = w.currency_code
     and public.rate_counts_for_limit(x, p_member_id)
    cross join lateral (select coalesce(sum(l.gross_cents), 0)::bigint as gross_cents
                          from public.purchase_lines l where l.purchase_id = d.id) totals
    cross join lateral (select coalesce(d.submitter_member_id = p_member_id, false)
                               or coalesce(d.submitted_by_member_id = p_member_id, false) as is_maker) maker
    cross join lateral (select case when not maker.is_maker or alone.any_amount then true
                                    when d.currency <> w.currency_code and x.rate is null then false
                                    else public.may_decide_own(p_workspace_id, 'approveExpenses', p_member_id,
                                      case when d.currency = w.currency_code then totals.gross_cents
                                           else public.money_at_rate(totals.gross_cents, d.currency, w.currency_code, x.rate)
                                      end) is not null end as may_approve) rule
   where d.workspace_id = p_workspace_id and d.kind = 'bill' and d.state = 'pending' and rule.may_approve
$function$
