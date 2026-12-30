-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_document_number(p_workspace_id uuid, p_journal text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_seq public.number_sequences; v_key text;
begin
  if not public.is_member_of(p_workspace_id) then raise exception 'not a member'; end if;
  select * into v_seq from public.number_sequences
   where workspace_id = p_workspace_id and journal = p_journal;
  if not found then
    select d.prefix, d.date_part, d.reset into v_seq.prefix, v_seq.date_part, v_seq.reset
      from public.number_sequence_defaults(p_journal) d;
    v_seq.suffix := ''; v_seq.digits := 4; v_seq.period_key := ''; v_seq.next_value := 1;
  end if;
  v_key := public.number_sequence_period_key(p_workspace_id,
             public.number_sequence_effective_reset(v_seq.date_part, v_seq.reset), public.business_now(p_workspace_id));
  return public.number_sequence_format(p_workspace_id, v_seq,
    case when public.number_sequence_restarts(v_seq.period_key, v_key) then 1 else v_seq.next_value end,
    public.number_sequence_moment(p_workspace_id, v_seq.period_key, v_key));
end;
$function$
