-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_originals_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  -- it leaves only with what it belongs to: the cascade of its invoice's or its business's own deletion
  if pg_trigger_depth() > 1
     and (not exists (select 1 from public.workspaces w where w.id = old.workspace_id)
          or not exists (select 1 from public.invoices i where i.id = old.invoice_id)) then
    return old;
  end if;
  raise exception 'an invoice''s original is never deleted' using errcode = 'DKL03';
end;
$function$
