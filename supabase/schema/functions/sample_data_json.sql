-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sample_data_json(p sample_data_batches)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('batch_id', p.id, 'created_at', p.created_at,
                            'cleared_at', p.cleared_at, 'counts', p.counts);
$function$
