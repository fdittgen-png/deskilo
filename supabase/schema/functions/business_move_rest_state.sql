-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_rest_state(p_rooms uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_reads jsonb := '{}';
  v_table text;
  v_n bigint;
begin
  foreach v_table in array public.records_of_access_at_rest() loop
    execute format('select count(*) from public.%I where workspace_id = any ($1)', v_table) into v_n using p_rooms;
    v_reads := v_reads || jsonb_build_object(v_table, v_n);
  end loop;
  return jsonb_build_object('reads', v_reads,
    'rest', (select jsonb_agg(jsonb_build_array(r.workspace_id, r.rested_at, r.rights_used, r.right_last_at) order by r.workspace_id)
               from public.businesses_at_rest r where r.workspace_id = any (p_rooms)),
    'files', (select md5(coalesce(string_agg(concat_ws('|', o.bucket_id, o.name, o.updated_at, o.metadata ->> 'eTag', o.metadata ->> 'size'),
                                             chr(10) order by o.bucket_id, o.name collate "C"), ''))
                from storage.objects o where public.file_business(o.bucket_id, o.name) = any (p_rooms)));
end
$function$
