-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employment_end_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_follows integer, p_until date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.employment_writer(p_workspace_id, p_member_id);
  v_digest text := md5(jsonb_build_array(p_member_id, p_follows, p_until)::text);
  v_done jsonb := public.request_begin(p_workspace_id, p_request_id, 'employment_end', v_digest);
  t public.employment_terms;
  v_revision integer;
begin
  if v_done is not null then
    return v_done;
  end if;
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id for update;
  v_me := public.employment_writer(p_workspace_id, p_member_id);
  v_revision := public.employment_revision(p_member_id);
  if p_follows is distinct from v_revision then
    raise exception 'the employment changed since it was read' using errcode = 'DKO05', detail = 'employment_changed';
  end if;
  if p_until is null then
    raise exception 'an employment ends on a day' using errcode = 'DKO01', detail = 'employment_dates';
  end if;
  for t in select * from public.employment_current(p_member_id) c
            where c.valid_until is null or c.valid_until > p_until
            order by c.valid_from nulls first loop
    if t.valid_from >= p_until then
      t.state := 'withdrawn';
    else
      t.valid_until := p_until;
    end if;
    t.cause := 'command';
    t.changed_by := v_me;
    v_revision := public.employment_write(t);
  end loop;
  if v_revision = p_follows then
    raise exception 'no terms of this person last until that day' using errcode = 'DKO01', detail = 'employment_nothing_to_end';
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'employment_end', v_digest,
    jsonb_build_object('member_id', p_member_id, 'revision', v_revision));
end;
$function$
