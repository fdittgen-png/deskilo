# SPDX-License-Identifier: AGPL-3.0-or-later
"""A different installation retains its own identity and disabled MCP runtime."""
from fnmatch import fnmatchcase
from runtime import Refused

# These are authority/configuration, not the synthetic business fixture.
# push_config is the address and the key of the installation's own functions:
# the row of another one would send its calls there. instance_owner_claims says
# who may take the ownership of this installation, and is written before the rows
# of a backup come; instance_delegates says who acts for its owner.
EXCLUDED = ['installation_identity', 'identity_authority', 'identity_bindings',
            'identity_federation_clients',
            'database_administrators', 'database_authority_audit',
            'platform_admins', 'instance_owner_claims', 'instance_delegates',
            'platform_access_log', 'push_config', 'mcp_*', 'workspace_mcp_*']
# Accounts and how they sign in; never sessions, tokens or second factors.
ACCOUNTS = ['auth.users', 'auth.identities']
SETTINGS = ('mcp_limits', 'mcp_disclosure_maximum', 'mcp_installation_settings')


def travels(name):
    """Whether the rows of the public table [name] are in a backup."""
    return not any(fnmatchcase(name, pattern) for pattern in EXCLUDED)


def counters_that_stay(owners):
    """Of the counters [owners], each with the table it belongs to or None, those whose table is in no backup. pg_dump takes a counter for
    itself; set in another installation, it would give the next row there a number that is used."""
    return sorted(name for name, table in owners.items() if not travels(table or name))


def dump_selection(owners):
    """The arguments of pg_dump that choose exactly the rows of a backup, out of a database with the counters [owners]."""
    return (['--table=public.*'] + ['--table=' + name for name in ACCOUNTS]
            + ['--exclude-table-data=public.' + name for name in [*EXCLUDED, *counters_that_stay(owners)]])


def identity(stack):
    return stack.sql('select installation_id from public.installation_identity;')


def configuration(stack):
    return {table: stack.sql(f'select coalesce(jsonb_agg(to_jsonb(t) order by singleton), '
                            f"'[]'::jsonb) from public.\"{table}\" t;")
            for table in SETTINGS}


def no_authority(stack):
    tables = stack.sql("select tablename from pg_tables where schemaname='public' "
        "and (tablename like 'mcp_%' or tablename like 'workspace_mcp_%' or "
        "tablename in ('identity_bindings','identity_authority','identity_federation_clients','database_administrators','platform_admins','instance_delegates')) "
        "and tablename <> 'mcp_runtime';").splitlines()
    for table in tables:
        if not table.replace('_', '').isalnum():
            raise Refused('authority_catalog_invalid')
        # Singleton settings are installed by migrations, not account grants.
        # They never travel in the dump and the target retains its own copy.
        if table in SETTINGS:
            continue
        if stack.sql(f'select count(*) from public."{table}";') != '0':
            raise Refused('unexpected_authority')
    if stack.sql('select count(*) from public.mcp_runtime where enabled;') != '0':
        raise Refused('mcp_runtime_enabled')


def retained_target_identity(stack, source_id, target_id, target_configuration):
    if not target_id or target_id == source_id or identity(stack) != target_id:
        raise Refused('installation_identity_not_isolated')
    no_authority(stack)
    if configuration(stack) != target_configuration:
        raise Refused('target_configuration_changed')
    if stack.sql('select count(*) from auth.sessions;') != '0':
        raise Refused('source_sessions_transferred')
