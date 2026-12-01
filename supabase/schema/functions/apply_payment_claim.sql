-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_payment_claim(p_ledger uuid, p_ids uuid[], p_payer uuid, p_source uuid, p_currency text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_payer public.members;
  v_invoice public.invoices;
  v_left bigint;
  v_due bigint;
  v_amount int;
  v_reason text;
  v_applied jsonb := '[]'::jsonb;
  v_left_out jsonb := '[]'::jsonb;
begin
  select * into v_payer from public.members where id = p_payer;
  begin
  perform 1 from public.invoices i where i.id = any (p_ids) order by i.id for update;
  for v_invoice in
    select * from public.invoices i
     where i.id = any (p_ids)
     order by i.issued_at nulls last, i.number, i.id
  loop
    select l.amount_cents - public.payment_used_cents(l.id) into v_left
      from public.ledger_entries l where l.id = p_ledger;
    v_reason := case
      when coalesce(v_left, 0) <= 0 then 'payment_used'
      when upper(v_invoice.currency) is distinct from upper(p_currency) then 'other_currency'
      else public.invoice_match_blocker(v_invoice.id)
    end;
    if v_reason is not null then
      v_left_out := v_left_out || jsonb_build_array(jsonb_build_object(
        'invoice_id', v_invoice.id, 'number', v_invoice.number, 'reason', v_reason));
      continue;
    end if;
    v_due := public.invoice_still_due_cents(v_invoice.id);
    v_amount := least(v_due, v_left)::int;
    perform public.match_invoice_part(v_payer, v_invoice.id, p_ledger,
      case when v_amount = v_due then 'exact' else 'under_accepted' end,
      case when v_amount = v_due then '' else 'part of a claimed payment' end,
      v_amount, p_source);
    v_applied := v_applied || jsonb_build_array(jsonb_build_object(
      'invoice_id', v_invoice.id, 'number', v_invoice.number, 'amount_cents', v_amount));
  end loop;
  exception
    when others then
      -- What passes on a retry is raised again, so the whole settlement is
      -- retried: a transaction rollback (class 40), a lock not available
      -- (55P03), a lack of resources (class 53). Only what a retry would
      -- meet again is recorded.
      if left(sqlstate, 2) in ('40', '53') or sqlstate = '55P03' then
        raise;
      end if;
      return jsonb_build_object('applied', '[]'::jsonb, 'left_out', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'invoice_id', i.id, 'number', i.number, 'reason', 'error',
                 'code', sqlstate, 'words', sqlerrm) order by i.number), '[]'::jsonb)
          from public.invoices i where i.id = any (p_ids)));
  end;
  return jsonb_build_object('applied', v_applied, 'left_out', v_left_out);
end;
$function$
