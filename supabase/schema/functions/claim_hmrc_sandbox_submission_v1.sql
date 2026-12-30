-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.claim_hmrc_sandbox_submission_v1(p_declaration_id uuid, p_holder text, p_seconds integer, p_boxes_sha256 text, p_recovery_marker text)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.claim_hmrc_submission_core(p_declaration_id, p_holder, p_seconds, p_boxes_sha256, p_recovery_marker)
$function$
