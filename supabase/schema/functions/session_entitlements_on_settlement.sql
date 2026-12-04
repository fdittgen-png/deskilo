-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlements_on_settlement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    perform public.session_entitlements_follow_settlement(old.workspace_id, old.invoice_id);
  end if;
  if tg_op in ('INSERT', 'UPDATE') and (tg_op = 'INSERT' or new.invoice_id is distinct from old.invoice_id
                                        or new.status is distinct from old.status or new.paid_cents is distinct from old.paid_cents
                                        or new.writeoff_at is distinct from old.writeoff_at) then
    perform public.session_entitlements_follow_settlement(new.workspace_id, new.invoice_id);
  end if;
  return null;
end;
$function$
