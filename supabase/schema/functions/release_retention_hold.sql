-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.release_retention_hold(p_hold_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hold public.retention_holds;
begin
  select * into v_hold from public.retention_holds where id = p_hold_id for update;
  if v_hold.id is null then
    raise exception 'no such hold' using errcode = 'P0002';
  end if;
  perform public.retention_hold_writer(v_hold.workspace_id);
  if v_hold.released_at is not null then
    raise exception 'this hold is already released' using errcode = '55000';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 1 and 500 then
    raise exception 'a release names its reason' using errcode = '22023';
  end if;
  update public.retention_holds
     set released_at = public.business_now(v_hold.workspace_id), released_by = auth.uid(), release_reason = btrim(p_reason)
   where id = p_hold_id
  returning * into v_hold;
  return public.retention_holds_json(v_hold);
end;
$function$
