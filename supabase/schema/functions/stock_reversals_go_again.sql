-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_reversals_go_again(p_workspace_id uuid, p_reversal_ids uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform set_config('deskilo.goods_go_again', 'on', true);
  update public.stock_reversals r set goods_again = true
   where r.workspace_id = p_workspace_id and r.id = any (p_reversal_ids) and r.goods_again is null;
  perform set_config('deskilo.goods_go_again', 'off', true);
end;
$function$
