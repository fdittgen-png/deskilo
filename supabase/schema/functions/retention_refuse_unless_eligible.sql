-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_refuse_unless_eligible(p_what text, p_assessment jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if coalesce(p_assessment ->> 'disposition', 'eligible_for_erasure_review') = 'eligible_for_erasure_review' then
    return;
  end if;
  perform public.refuse('DKE01', p_assessment, format('retention: the %s of this space are kept %s; nothing was deleted', p_what,
      case when (p_assessment ->> 'indefinite')::boolean
             then 'under a legal hold: ' || (p_assessment -> 'holds' -> 0 ->> 'reason')
           when p_assessment ->> 'disposition' = 'retain'
             then 'until ' || (p_assessment ->> 'retain_until') || ' under '
                  || coalesce(p_assessment -> 'rule' ->> 'source', 'the retention rule')
           else 'until a person reviews the retention rule ('
                || array_to_string(array(select jsonb_array_elements_text(p_assessment -> 'reasons')), ', ')
                || coalesce('; its clock ended on ' || (p_assessment ->> 'retain_until'), '') || ')'
      end));
end;
$function$
