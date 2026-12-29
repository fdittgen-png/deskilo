-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_receivables_summary_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rows jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not coalesce(public.has_permission(p_workspace_id, 'viewFinances'), false)
     or public.feature_effective(p_workspace_id, 'invoicing') is not true then
    raise exception using errcode = '42501', message = 'business receivables are not available';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'currency', t.currency,
           'to_collect_cents', t.to_collect, 'declared_cents', t.declared,
           'received_unmatched_cents', t.received, 'awaiting_cents', t.awaiting,
           'refund_due_cents', t.refund,
           -- a payout that waits for its approval: neither offered again nor part of what customers owe
           'refund_waiting_cents', t.refund_waiting,
           'receivable_cents', t.to_collect + t.declared + t.received + t.awaiting,
           'invoices', t.n) order by t.currency), '[]'::jsonb)
    into v_rows
    from (select r.currency,
                 coalesce(sum(r.still_due_cents) filter (where r.bucket = 'to_collect'), 0) as to_collect,
                 coalesce(sum(r.still_due_cents) filter (where r.bucket = 'declared'), 0) as declared,
                 coalesce(sum(r.still_due_cents) filter (where r.bucket = 'received_unmatched'), 0) as received,
                 coalesce(sum(r.awaiting_cents), 0) as awaiting,
                 coalesce(sum(r.still_due_cents) filter (where r.bucket = 'refund_due'), 0) as refund,
                 coalesce(sum(r.payout_waiting_cents), 0) as refund_waiting,
                 count(*) as n
            from public.business_receivable_rows(p_workspace_id) r
           group by r.currency) t;
  return jsonb_build_object('workspace_id', p_workspace_id, 'rows', v_rows);
end;
$function$
