-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_usage_note(p_spec jsonb, p_envelope jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if p_envelope->>'workspace_id' is not null and auth.uid() is not null then
    insert into public.mcp_usage (request_id, installation_id, workspace_id, local_user_id, client_id,
                                  operation, mutation, outcome, event_id)
    values ((p_envelope->>'request_id')::uuid, public.installation_id(),
            (p_envelope->>'workspace_id')::uuid, auth.uid(), left(auth.jwt()->>'client_id', 200),
            case when p_spec is null then 'unknown' else p_envelope->>'operation' end,
            coalesce(p_spec->>'mutation', 'read') <> 'read',
            coalesce(p_envelope->>'status', 'unknown'),
            case when p_envelope->'data'->>'event_id'
                      ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                 then (p_envelope->'data'->>'event_id')::uuid end);
  end if;
  return p_envelope;
end;
$function$
