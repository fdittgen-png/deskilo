-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.file_change_allowed(p_bucket text, p_name text, p_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_new uuid := public.file_business(p_bucket, p_name);
  v_business uuid;
begin
  if p_bucket in ('floor-plans', 'bank-statements', 'invoice-originals') and v_new::text is distinct from split_part(p_name, '/', 1) then
    return false;
  end if;
  for v_business in
    select v_new where v_new is not null
    union
    select f.b from (select public.file_business(o.bucket_id, o.name) as b from storage.objects o where o.id = p_id) f where f.b is not null
    order by 1
  loop
    if not coalesce(public.is_member_of(v_business), false) then return false; end if;
    case public.file_business_rests(v_business)
      when 'at_rest' then
        perform public.refuse('DKR24', jsonb_build_object('reason', 'at_rest'),
                              'this business is at rest: nothing is lost, and nothing can be changed until it goes on. Ask the operator of the server');
      when 'older_view' then
        perform public.refuse('DKR25', jsonb_build_object('reason', 'older_view'),
                              'this business was put to rest or woken meanwhile: try again');
      else null;
    end case;
  end loop;
  return true;
end
$function$
