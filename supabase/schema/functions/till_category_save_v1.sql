-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_category_save_v1(p_workspace_id uuid, p_code text, p_name text, p_sort_order integer, p_archived boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.till_categories;
  v_name text := nullif(btrim(coalesce(p_name, '')), '');
begin
  perform public.command_actor(p_workspace_id, 'configureTill', 'tillCategories',
    'only who configures the tills sets the till categories', 'till categories are off in this business');
  if v_name is null or char_length(v_name) > 40 then
    perform public.refuse('DKL13', '{"reason": "category_name"}'::jsonb, 'a till category has a name of at most 40 characters');
  end if;
  if exists (select 1 from public.till_categories c
              where c.workspace_id = p_workspace_id and not c.archived and lower(c.name) = lower(v_name)
                and c.code is distinct from p_code) then
    perform public.refuse('DKL13', '{"reason": "category_name_taken"}'::jsonb, 'another till category has this name');
  end if;
  if p_code is null then
    insert into public.till_categories (workspace_id, code, name, sort_order, archived)
    values (p_workspace_id, public.till_category_code_for(p_workspace_id, v_name), v_name,
            coalesce(p_sort_order, (select coalesce(max(c.sort_order), 0) + 10 from public.till_categories c
                                     where c.workspace_id = p_workspace_id)),
            coalesce(p_archived, false))
    returning * into v_row;
  else
    update public.till_categories
       set name = v_name, sort_order = coalesce(p_sort_order, sort_order), archived = coalesce(p_archived, archived)
     where workspace_id = p_workspace_id and code = p_code
     returning * into v_row;
    if v_row.id is null then
      perform public.refuse('DKG04', '{"reason": "till_category"}'::jsonb, 'not a till category of this business');
    end if;
  end if;
  return jsonb_build_object('code', v_row.code, 'name', v_row.name, 'sort_order', v_row.sort_order, 'archived', v_row.archived);
end;
$function$
