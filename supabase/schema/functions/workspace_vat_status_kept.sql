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
  v_known boolean := exists (select 1 from public.workspace_vat_statuses s where s.workspace_id = new.id);
  v_closed_to date;
begin
  select max(bp.period_to) into v_closed_to from public.book_periods bp where bp.workspace_id = new.id and bp.reopened_at is null;
  if not v_known and old.vat_regime = 'not_subject' and old.vat_regime_confirmed_at is null then
    select greatest(v_closed_to, max(public.book_file_last_day(be))) + 1 into v_day
      from public.book_exports be where be.workspace_id = new.id;
    if v_day is null then return null; end if;
  else
    v_day := greatest(v_day, v_closed_to + 1);
  end if;
  delete from public.workspace_vat_statuses s where s.workspace_id = new.id and s.valid_from > v_day;
  if not v_known then
    insert into public.workspace_vat_statuses (workspace_id, vat_regime, valid_from) values (new.id, old.vat_regime, '0001-01-01');
  end if;
  insert into public.workspace_vat_statuses (workspace_id, vat_regime, valid_from) values (new.id, new.vat_regime, v_day)
    on conflict (workspace_id, valid_from) do update set vat_regime = excluded.vat_regime;
  return null;
end;
$function$
