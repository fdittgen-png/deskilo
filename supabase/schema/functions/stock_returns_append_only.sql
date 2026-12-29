-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_returns_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  -- the one exception: goods nobody was asked about are open on their delivery again, said by stock_reversals_go_again alone
  if tg_op = 'UPDATE' and tg_table_name = 'stock_reversals' and current_setting('deskilo.goods_go_again', true) = 'on' then
    if to_jsonb(old) -> 'goods_again' = 'null'::jsonb and to_jsonb(new) -> 'goods_again' = 'true'::jsonb
       and to_jsonb(new) - array['goods_again', 'modified_by_user', 'modified_datetime'] = to_jsonb(old) - array['goods_again', 'modified_by_user', 'modified_datetime'] then
      return new;
    end if;
  end if;
  raise exception 'a return is never edited or deleted: a mistake is a correction' using errcode = 'DKG08';
end;
$function$
