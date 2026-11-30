-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.expense_category_resolve(p_workspace_id uuid, p_id uuid, p_text text, p_held uuid)
 RETURNS TABLE(category_id uuid, snapshot text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.expense_categories;
  v_code text := lower(btrim(coalesce(p_text, '')));
begin
  if p_id is not null then
    select * into v from public.expense_categories c where c.id = p_id and c.workspace_id = p_workspace_id;
  elsif v_code <> '' then
    select * into v from public.expense_categories c where c.workspace_id = p_workspace_id and c.code = v_code;
  end if;
  if v.id is null or (v.retired_at is not null and v.id is distinct from p_held) then
    raise exception 'expense_category_unknown' using errcode = 'DKX01', detail = 'expense_category_unknown';
  end if;
  return query select v.id, coalesce(nullif(btrim(v.label), ''), v.code);
end;
$function$
