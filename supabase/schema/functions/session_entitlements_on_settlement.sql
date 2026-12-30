-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlements_on_settlement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  if tg_op in ('UPDATE', 'DELETE') then
    for v_id in select x from public.invoices_collected_by(old.invoice_id) x loop
      perform public.session_entitlements_follow_settlement(old.workspace_id, v_id);
    end loop;
  end if;
  if tg_op in ('INSERT', 'UPDATE') and (tg_op = 'INSERT' or new.invoice_id is distinct from old.invoice_id
                                        or new.status is distinct from old.status or new.paid_cents is distinct from old.paid_cents
                                        or new.writeoff_at is distinct from old.writeoff_at) then
    for v_id in select x from public.invoices_collected_by(new.invoice_id) x loop
      perform public.session_entitlements_follow_settlement(new.workspace_id, v_id);
    end loop;
  end if;
  return null;
end;
$function$
