-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.next_document_number(p_workspace_id uuid, p_journal text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_seq public.number_sequences; v_key text; v_value bigint;
begin
  insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
  select p_workspace_id, p_journal, d.prefix, d.date_part, d.reset from public.number_sequence_defaults(p_journal) d
  on conflict (workspace_id, journal)
    do update set journal = public.number_sequences.journal
  returning * into v_seq;
  v_key := public.number_sequence_period_key(p_workspace_id,
             public.number_sequence_effective_reset(v_seq.date_part, v_seq.reset), public.business_now(p_workspace_id));
  if public.number_sequence_restarts(v_seq.period_key, v_key) then
    v_value := 1;
    update public.number_sequences set period_key = v_key, next_value = 2
     where workspace_id = p_workspace_id and journal = p_journal;
  else
    -- Continue, and re-key: a restart change, a legacy pair or a first
    -- draw takes effect at the NEXT boundary, never inside this period.
    v_value := v_seq.next_value;
    update public.number_sequences
       set next_value = next_value + 1,
           period_key = case when length(period_key) = length(v_key)
                             then greatest(period_key, v_key) else v_key end
     where workspace_id = p_workspace_id and journal = p_journal;
  end if;
  return public.number_sequence_format(p_workspace_id, v_seq, v_value, public.number_sequence_moment(p_workspace_id, v_seq.period_key, v_key));
end;
$function$
