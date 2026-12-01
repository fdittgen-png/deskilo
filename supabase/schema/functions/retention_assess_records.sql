-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_assess_records(p_workspace_id uuid, p_classes text[], p_records jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_item jsonb;
  v_one jsonb;
  v_issuers jsonb := '[]'::jsonb;
  v_rank int := 0;
  v_latest date;
  v_governing jsonb;
  v_rule jsonb;
begin
  for v_item in select e from jsonb_array_elements(coalesce(p_records, '[]'::jsonb)) e loop
    v_one := public.retention_assess(p_workspace_id, nullif(v_item ->> 'issuer_site_id', '')::uuid,
                                     p_classes, (v_item ->> 'document_date')::date);
    v_issuers := v_issuers || jsonb_build_array(v_one);
    v_rank := greatest(v_rank, case v_one ->> 'disposition' when 'retain' then 3
                                                             when 'review_required' then 2 else 1 end);
    if (v_one ->> 'retain_until')::date > v_latest or v_latest is null then
      v_latest := (v_one ->> 'retain_until')::date;
    end if;
  end loop;
  for v_rule in select r from jsonb_array_elements(v_issuers) i, jsonb_array_elements(i -> 'rules') r loop
    if (v_rule ->> 'until')::date = v_latest and v_governing is null then v_governing := v_rule; end if;
  end loop;
  return jsonb_build_object(
    'disposition', case v_rank when 3 then 'retain' when 2 then 'review_required'
                               when 1 then 'eligible_for_erasure_review' end,
    'retain_until', v_latest,
    'indefinite', exists (select 1 from jsonb_array_elements(v_issuers) i where (i ->> 'indefinite')::boolean),
    'rule', v_governing,
    'holds', coalesce((select jsonb_agg(h) from jsonb_array_elements(v_issuers) i,
                              jsonb_array_elements(i -> 'holds') h), '[]'::jsonb),
    'reasons', to_jsonb(array(select distinct r from jsonb_array_elements(v_issuers) i,
                                     jsonb_array_elements_text(i -> 'reasons') r order by r)),
    'issuers', v_issuers);
end;
$function$
