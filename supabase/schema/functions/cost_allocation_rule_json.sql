-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cost_allocation_rule_json(r bi_cost_allocation_rules)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', r.id, 'rule_id', r.rule_id, 'revision', r.revision,
    'category', r.category, 'purchase_line_id', r.purchase_line_id,
    'effective_from', r.effective_from, 'effective_to', r.effective_to,
    'basis', r.basis, 'weights', r.weights, 'retired', r.retired,
    'author_member_id', r.author_member_id, 'created_at', r.created_datetime);
$function$
