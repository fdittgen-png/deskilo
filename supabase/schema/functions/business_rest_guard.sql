-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_rest_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_new jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  v_old jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  v_older_view boolean := current_setting('transaction_isolation') not in ('read committed', 'read uncommitted');
  v_any boolean := exists (select 1 from public.businesses_at_rest);
  v_businesses uuid[];
  v_marks text[];
begin
  if not v_any and not v_older_view then
    perform set_config('deskilo.at_rest', '-', true);
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  v_businesses := array(select distinct x from unnest(public.businesses_of_row(tg_table_name, v_new)
                                                      || public.businesses_of_row(tg_table_name, v_old)) x);
  if v_older_view then
    begin
      perform 1 from public.workspaces w where w.id = any (v_businesses) order by w.id for share;
    exception when serialization_failure then
      perform public.refuse('DKR25', jsonb_build_object('reason', 'older_view'),
                            'this business was put to rest or woken meanwhile: try again');
    end;
  end if;
  if not exists (select 1 from public.businesses_at_rest r where r.workspace_id = any (v_businesses)) then
    if cardinality(v_businesses) = 1 then perform set_config('deskilo.at_rest', v_businesses[1]::text, true); end if;
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  -- a person who leaves or is erased does not wait: rest_lets_person names the two rooms of the business
  if not exists (select 1 from public.businesses_at_rest r
                  where r.workspace_id = any (v_businesses)
                    and r.workspace_id::text <> all (string_to_array(coalesce(current_setting('deskilo.rest_lets', true), ''), ','))) then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  if tg_op = 'INSERT' and tg_table_name = any (public.records_of_access_at_rest()) then return new; end if;
  v_marks := public.read_marks_at_rest(tg_table_name);
  if (tg_op = 'INSERT' and v_marks = '{*}')
     or (tg_op = 'UPDATE' and cardinality(v_marks) > 0
         and v_new - v_marks - public.system_column_names() = v_old - v_marks - public.system_column_names()) then
    return null;
  end if;
  perform public.refuse('DKR24', jsonb_build_object('reason', 'at_rest'),
                        'this business is at rest: nothing is lost, and nothing can be changed until it goes on. Ask the operator of the server');
  return null;
end
$function$
