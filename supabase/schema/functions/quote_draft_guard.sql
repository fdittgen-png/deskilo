-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.quote_draft_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  if (old.origin_quote_id is not null or old.deposit_quote_id is not null or old.deposit_order_id is not null)
     and coalesce(current_setting('deskilo.quote_conversion', true), '') is distinct from old.id::text then
    raise exception 'an invoice draft that came from a quote changes only through the quote'
      using errcode = 'DKQ09';
  end if;
  if tg_op = 'UPDATE' and (new.origin_quote_id is distinct from old.origin_quote_id
                           or new.deposit_quote_id is distinct from old.deposit_quote_id
                           or new.deposit_order_id is distinct from old.deposit_order_id) then
    raise exception 'the quote of an invoice draft never changes' using errcode = 'DKQ09';
  end if;
  return case tg_op when 'DELETE' then old else new end;
end
$function$
