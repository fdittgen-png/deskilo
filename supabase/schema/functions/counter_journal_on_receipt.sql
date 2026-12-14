-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_on_receipt()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_stream text;
  v_kind text;
begin
  -- a sale is finalised from its draft; a correction and a payment are written final at once
  if not (new.state = 'finalized' and (tg_op = 'INSERT' or old.state = 'draft')) then return new; end if;
  if not public.feature_effective(new.workspace_id, 'counterIscaFr') then return new; end if;
  -- a correction is on the till of the sale it corrects
  v_stream := public.counter_journal_stream(coalesce(new.till_session_id,
    (select r.till_session_id from public.counter_receipts r where r.id = new.corrects_receipt_id)));
  v_kind := case new.kind when 'correction' then 'correction' when 'payment' then 'payment' else 'receipt' end;
  perform public.counter_journal_append(new.workspace_id, v_stream, v_kind, new.id, jsonb_build_object(
    'receipt_id', new.id, 'number', new.number, 'kind', new.kind, 'currency', new.currency,
    'total_minor', new.total_minor, 'tax_minor', new.tax_minor, 'finalized_at', new.finalized_at,
    'corrects_receipt_id', new.corrects_receipt_id, 'source_ref', new.source_ref,
    'frozen_sha256', encode(extensions.digest(convert_to(coalesce(new.frozen::text, ''), 'UTF8'), 'sha256'), 'hex')));
  -- a payment settles an invoice the invoice already counts: it is in the chain, never in the sales totals
  if v_kind = 'payment' then return new; end if;
  insert into public.counter_grand_totals as g (workspace_id, stream, currency, sales_minor, corrections_minor, receipts)
  values (new.workspace_id, v_stream, new.currency,
          case when v_kind = 'receipt' then greatest(new.total_minor, 0) else 0 end,
          case when v_kind = 'correction' then abs(new.total_minor) else 0 end, 1)
  on conflict (workspace_id, stream, currency) do update
     set sales_minor = g.sales_minor + excluded.sales_minor,
         corrections_minor = g.corrections_minor + excluded.corrections_minor,
         receipts = g.receipts + 1;
  return new;
end;
$function$
