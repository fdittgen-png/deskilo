-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_financial_activity_v2(p_kind text, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if p_kind is null or p_kind not in ('invoices','payments','usage') then
    raise exception 'invalid activity kind' using errcode = '22023';
  end if;
  if (p_before_at is null)<>(p_before_id is null) then
    raise exception 'invalid cursor' using errcode = '22023';
  end if;
  return coalesce((select jsonb_agg(page order by page.occurred_at desc,page.id desc) from (
    -- only the documents of this page are asked what is left of them
    select listed.*, left_of.still_due_cents, left_of.paid_in_full from (
    select activity.* from (
      select i.id,i.workspace_id,w.name as workspace_name,i.issued_at as occurred_at,
        i.number as reference,i.title as description,i.total_cents as amount_cents,i.currency,
        null::integer as minutes,
        case when i.voided_at is not null then 'voided'
          when i.settled_by_invoice_id is not null then 'regrouped' else 'issued' end as status,
        i.member_id as financial_subject_id, i.credit_of_invoice_id is not null as credits_invoice
      from public.invoices i join public.members m on m.id=i.member_id
        join public.workspaces w on w.id=i.workspace_id
      where p_kind='invoices' and m.id in (select public.my_finance_subjects())
      union all
      select l.id,l.workspace_id,w.name,l.created_at,''::text,l.description,l.amount_cents,w.currency_code,
        null::integer,'confirmed'::text,l.member_id,null::boolean
      from public.ledger_entries l join public.members m on m.id=l.member_id
        join public.workspaces w on w.id=l.workspace_id
      where p_kind='payments' and m.id in (select public.my_finance_subjects()) and l.category='payment' and l.kind='credit'
      union all
      -- Captures appear exactly once, through the settled ledger credit above;
      -- #3925: a reversed one is listed beside it, as the provider reversed it.
      select p.id,p.workspace_id,w.name,coalesce(p.reversed_at,p.created_at),p.reference,p.provider,
        p.amount_cents,p.currency,null::integer,p.status,p.member_id,null::boolean
      from public.payment_intents p join public.members m on m.id=p.member_id
        join public.workspaces w on w.id=p.workspace_id
      where p_kind='payments' and m.id in (select public.my_finance_subjects()) and p.status in ('created','failed','reversed')
      union all
      select u.id,u.workspace_id,w.name,u.reserved_from,''::text,u.space_label,null::integer,w.currency_code,
        u.counted_minutes,u.basis,u.member_id,null::boolean
      from public.usage_records u join public.members m on m.id=u.member_id
        join public.workspaces w on w.id=u.workspace_id
      where p_kind='usage' and m.user_id=auth.uid()
    ) activity
    where p_before_at is null or (activity.occurred_at,activity.id)<(p_before_at,p_before_id)
    order by activity.occurred_at desc,activity.id desc limit 50
    ) listed
    left join lateral (
      -- a payment that waits for its approval has paid nothing yet
      select b.to_collect + b.waiting as still_due_cents,
             b.to_collect + b.waiting = 0 and b.given_up = 0 and b.paid > 0 as paid_in_full
        from public.invoice_balance(listed.id) b
    ) left_of on p_kind = 'invoices' and listed.status = 'issued' and not listed.credits_invoice and listed.amount_cents >= 0
  ) page),'[]'::jsonb);
end;
$function$
