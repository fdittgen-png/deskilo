-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_rate_required()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_space text;
begin
  if new.state = 'approved' and old.state is distinct from 'approved' then
    select w.currency_code into v_space from public.workspaces w where w.id = new.workspace_id;
    if new.currency <> v_space and not exists (
         select 1 from public.document_exchange_rates x
          where x.workspace_id = new.workspace_id and x.document_kind = 'purchase'
            and x.document_id = new.id
            and x.currency = new.currency and x.functional_currency = v_space) then
      raise exception 'the purchase % in % has no recorded exchange rate',
        coalesce(nullif(new.original_reference, ''), new.id::text), new.currency
        using errcode = '22023';
    end if;
  end if;
  return new;
end;
$function$
