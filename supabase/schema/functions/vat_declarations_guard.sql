-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_declarations_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_writer text := coalesce(current_setting('deskilo.vat_return_writer', true), '');
begin
  if tg_op = 'INSERT' then
    if new.status = 'filed' then
      perform public.refuse('DKV04', '{"reason": "return_guarded"}'::jsonb, 'a VAT return is filed only through mark_vat_declaration_submitted');
    end if;
    if new.status = 'prepared' and v_writer <> 'compute:' || new.id then
      perform public.refuse('DKV04', '{"reason": "return_guarded"}'::jsonb, 'the figures of a VAT return come only from compute_vat_return');
    end if;
    return new;
  end if;
  if old.status = 'filed'
     and (new.workspace_id, new.period_start, new.period_end, new.status,
          new.lines, new.total_net_cents, new.total_vat_cents, new.currency,
          new.invoice_count, new.number, new.submitted_at,
          new.submitted_channel, new.submitted_receipt, new.filer)
     is distinct from
         (old.workspace_id, old.period_start, old.period_end, old.status,
          old.lines, old.total_net_cents, old.total_vat_cents, old.currency,
          old.invoice_count, old.number, old.submitted_at,
          old.submitted_channel, old.submitted_receipt, old.filer) then
    perform public.refuse('DKV04', '{"reason": "return_guarded"}'::jsonb, 'a filed VAT return is immutable');
  end if;
  if (new.number, new.submitted_at, new.submitted_channel, new.submitted_receipt)
     is distinct from
     (old.number, old.submitted_at, old.submitted_channel, old.submitted_receipt)
     or new.status is distinct from old.status then
    if not (new.status = 'filed' and v_writer = 'file:' || old.id)
       and not (new.status = 'prepared' and v_writer = 'compute:' || old.id
                and (new.number, new.submitted_at, new.submitted_channel,
                     new.submitted_receipt)
                    is not distinct from
                    (old.number, old.submitted_at, old.submitted_channel,
                     old.submitted_receipt)) then
      perform public.refuse('DKV04', '{"reason": "return_guarded"}'::jsonb, 'a VAT return is filed only through mark_vat_declaration_submitted');
    end if;
  end if;
  if (new.workspace_id, new.period_start, new.period_end, new.lines,
      new.total_net_cents, new.total_vat_cents, new.currency, new.invoice_count, new.filer)
     is distinct from
     (old.workspace_id, old.period_start, old.period_end, old.lines,
      old.total_net_cents, old.total_vat_cents, old.currency, old.invoice_count, old.filer)
     and v_writer <> 'compute:' || old.id then
    perform public.refuse('DKV04', '{"reason": "return_guarded"}'::jsonb, 'the figures of a VAT return come only from compute_vat_return');
  end if;
  return new;
end;
$function$
