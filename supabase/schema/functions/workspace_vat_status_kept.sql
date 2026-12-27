-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_vat_status_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_day date := public.workspace_today(new.id);
begin
  select greatest(v_day, max(bp.period_to) + 1) into v_day
    from public.book_periods bp where bp.workspace_id = new.id and bp.reopened_at is null;
  if not exists (select 1 from public.workspace_vat_statuses s where s.workspace_id = new.id) then
    insert into public.workspace_vat_statuses (workspace_id, vat_regime, valid_from) values (new.id, old.vat_regime, '0001-01-01');
  end if;
  insert into public.workspace_vat_statuses (workspace_id, vat_regime, valid_from) values (new.id, new.vat_regime, v_day)
    on conflict (workspace_id, valid_from) do update set vat_regime = excluded.vat_regime;
  return null;
end;
$function$
