-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.valuation_batch_json(b asset_valuation_batches)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', b.id, 'revision', b.revision, 'basis', b.basis, 'source_system', b.source_system,
    'source_reference', b.source_reference, 'source_hash', b.source_hash,
    'period_from', b.period_from, 'period_to', b.period_to, 'currency', b.currency,
    'movements', b.movements, 'complete_scope', b.complete_scope, 'status', b.status,
    'supersedes', b.supersedes, 'reason', b.reason, 'reviewed_at', b.reviewed_at,
    'rows', (select count(*) from public.asset_valuation_rows r where r.batch_id = b.id),
    'mismatches', (select count(*) from public.asset_valuation_rows r
                    where r.batch_id = b.id and public.valuation_bridge(r) = 'mismatch'));
$function$
