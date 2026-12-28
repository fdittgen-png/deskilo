-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_list_export(p_workspace_id uuid, p_spec jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_out jsonb; v_table text := p_spec->>'table';
begin
  execute format('select jsonb_agg(public.configuration_row_out($1, %1$L, to_jsonb(t)) order by %3$s, t.id) from public.%1$I t where t.workspace_id = $1 and (%2$s)', v_table,
    case v_table
      when 'expense_categories' then $w$t.retired_at is null and public.configuration_list_own('expense_categories', to_jsonb(t))$w$
      when 'payment_term_profiles' then $w$t.retired_at is null and (t.is_default or public.configuration_list_own('payment_term_profiles', to_jsonb(t)))$w$
      when 'customer_groups' then 't.archived_at is null'
      when 'price_rule_lines' then 't.active and t.practitioner_id is null'
      when 'unit_conversions' then 't.authored and not t.needs_review'
      else 'true' end,
    case v_table when 'item_groups' then '(t.parent_id is not null), t.name' when 'price_rule_lines' then 't.unit, t.from_units' else 't.created_datetime' end)
    into v_out using p_workspace_id;
  return coalesce(v_out, '[]'::jsonb);
end;
$function$
