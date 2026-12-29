-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_outbox_put(p_link_id uuid, p_kind text, p_content jsonb DEFAULT '{}'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  l public.remote_business_links;
  v_event uuid;
begin
  update public.remote_business_links set sequence_out = sequence_out + 1 where link_id = p_link_id returning * into l;
  insert into public.business_outbox (workspace_id, link_id, generation, kind, sequence, body)
  values (l.workspace_id, l.link_id, l.generation, p_kind, l.sequence_out,
          (p_content || jsonb_build_object('method', 'hmac-sha256-v1', 'kind', p_kind, 'link_id', l.link_id, 'generation', l.generation, 'sequence', l.sequence_out))::text)
  returning event_id into v_event;
  return v_event;
end;
$function$
