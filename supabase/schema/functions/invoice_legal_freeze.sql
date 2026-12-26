-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_legal_freeze()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.legal_snapshot is null then
    new.legal_snapshot := public.invoice_legal_snapshot(
      new.workspace_id, new.member_id, new.parties);
    -- #5295: the dated rules the issue read, named, with the days that chose them
    new.legal_snapshot := public.invoice_legal_snapshot_credited(new); new.legal_snapshot := public.invoice_legal_snapshot_ruled(new);
  end if;
  return new;
end;
$function$
