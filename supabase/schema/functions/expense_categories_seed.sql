CREATE OR REPLACE FUNCTION public.expense_categories_seed(p_workspace_id uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.expense_categories (workspace_id, code, built_in, sort_order, retired_at)
  select p_workspace_id, b.code, true, b.ord, case when b.retired then now() end
    from (values ('coffee', 10, false), ('supplies', 20, false), ('equipment', 30, false), ('other', 40, false),
                 ('scheduled', 50, true)) as b (code, ord, retired)
  on conflict (workspace_id, code) do nothing;
$function$
