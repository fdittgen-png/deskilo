-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_export_evidence_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.user_id is null
     and row(new.id, new.workspace_id, new.report_id, new.report_revision, new.format,
             new.filter_fingerprint, new.result_hash, new.requests, new.computed_at)
         is not distinct from
         row(old.id, old.workspace_id, old.report_id, old.report_revision, old.format,
             old.filter_fingerprint, old.result_hash, old.requests, old.computed_at) then
    return new;
  end if;
  raise exception 'the export evidence is append-only';
end;
$function$
