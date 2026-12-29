-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_receivables_page_v1(p_workspace_id uuid, p_currency text, p_bucket text DEFAULT NULL::text, p_after_issued timestamp with time zone DEFAULT NULL::timestamp with time zone, p_after_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 100)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit int := least(greatest(coalesce(p_limit, 100), 1), 200);
  v_rows jsonb;
  v_count int;
  v_last_issued timestamptz;
  v_last_id uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not coalesce(public.has_permission(p_workspace_id, 'viewFinances'), false)
     or public.feature_effective(p_workspace_id, 'invoicing') is not true then
    raise exception using errcode = '42501', message = 'business receivables are not available';
  end if;
  if (p_after_issued is null) <> (p_after_id is null) then
    raise exception using errcode = '22023', message = 'both cursor fields are required';
  end if;
  if p_bucket is not null and p_bucket not in
     ('to_collect', 'declared', 'received_unmatched', 'awaiting', 'refund_due') then
    raise exception using errcode = '22023', message = 'unknown receivable state';
  end if;
  with q as (
    select r.*, row_number() over (order by r.issued_at desc, r.id desc) as rn
      from public.business_receivable_rows(p_workspace_id) r
     where r.currency = p_currency
       and (p_bucket is null or r.bucket = p_bucket)
       and (p_after_id is null or (r.issued_at, r.id) < (p_after_issued, p_after_id))
  ), page as (
    select * from q where rn <= v_limit order by rn
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'invoice_id', id, 'number', number, 'issued_at', issued_at, 'due_on', due_on,
           'member_id', member_id, 'member_name', member_name, 'currency', currency,
           'total_cents', total_cents, 'still_due_cents', still_due_cents,
           'awaiting_cents', awaiting_cents, 'refund_waiting_cents', payout_waiting_cents, 'state', bucket) order by rn), '[]'::jsonb),
         count(*), (array_agg(issued_at order by rn desc))[1], (array_agg(id order by rn desc))[1]
    into v_rows, v_count, v_last_issued, v_last_id
    from page;
  return jsonb_build_object(
    'rows', v_rows,
    'next', case when exists (select 1 from (
                 select 1 from public.business_receivable_rows(p_workspace_id) r
                  where r.currency = p_currency and (p_bucket is null or r.bucket = p_bucket)
                    and (r.issued_at, r.id) < (v_last_issued, v_last_id) limit 1) z)
                 and v_count = v_limit
            then jsonb_build_object('issued_at', v_last_issued, 'id', v_last_id) end);
end;
$function$
