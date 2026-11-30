-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_expense_event_stamp()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  v_native text := nullif(current_setting('deskilo.purchase_bridge', true), '');
begin
  if new.type = 'expense' and v_native is not null then
    new.payload := new.payload
      || jsonb_build_object('purchase_id', v_native, 'payer', 'member')
      -- Several rates or classes: the event carries no rate of its own; the
      -- input tax is read from the purchase lines (vat_input_amounts).
      || case when current_setting('deskilo.purchase_vat_lines', true) = 'on'
              then jsonb_build_object('vat', jsonb_build_object('source', 'lines'))
              else '{}'::jsonb end;
  end if;
  return new;
end;
$function$
