-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_fee_rule_json(r session_fee_rules)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', r.id, 'engagement_id', r.engagement_id, 'practitioner_id', e.practitioner_id,
           'service_id', r.service_id, 'service_name', (select s.name from public.services s where s.id = r.service_id),
           'basis', r.basis, 'amount_minor', r.amount_minor, 'share_points', r.share_points, 'currency', r.currency, 'valid_from', r.valid_from,
           'valid_until', r.valid_until,
           'used_until', (select max(l.day) from public.session_fee_lines l join public.session_fee_statements t on t.id = l.statement_id
                           where l.rule_id = r.id and t.state = 'confirmed'))
    from public.session_practitioner_engagements e where e.id = r.engagement_id;
$function$
