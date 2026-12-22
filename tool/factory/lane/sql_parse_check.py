# SPDX-License-Identifier: AGPL-3.0-or-later
"""Parse check for DesKilo SQL files without a database.

Usage: sqlparse-venv/bin/python -I sql_parse_check.py FILE...
Prints one line per problem ("path:line: message") and exits 1 if any file fails.

Why the real Postgres parser: libpg_query (via pglast) is the parser of the server
itself, so what it rejects the db-preview would reject too. Nothing is executed:
this only parses text, and catches the slips that cost a 15-minute preview (a
stray parenthesis, a missing end; in a plpgsql body, a CASE inside an IF).
"""
import re
import sys

import pglast
from pglast import parser


def _line_of(text, pos):
    """1-based line of a 0-based character offset, so the message points at the file."""
    return text.count("\n", 0, max(pos, 0)) + 1


def _strip_psql(text):
    r"""Blank out psql meta-command lines (\set, \i, \echo ...): they are client
    commands, not SQL, and the server parser would reject them. Lines are kept
    (emptied, not removed) so reported line numbers still match the file."""
    return "\n".join("" if l.lstrip().startswith("\\") else l for l in text.split("\n"))


def check(path):
    """Returns the problems of one file as "path:line: message" strings."""
    raw = open(path, encoding="utf-8").read()
    text = _strip_psql(raw)
    # The parser reports byte offsets; one ASCII stand-in per non-ASCII character makes
    # bytes and characters the same, so the reported line is the real one. Inside a
    # string or comment the stand-in changes nothing the parser checks.
    text = re.sub(r"[^\x00-\x7f]", "?", text)
    # psql variables (:'name', :name) are substituted by the client; a placeholder
    # literal of the same shape keeps the parser on the statement around them.
    text = re.sub(r":'[A-Za-z_][A-Za-z0-9_]*'", "'x'", text)
    text = re.sub(r"(?<![:\w]):[A-Za-z_][A-Za-z0-9_]*\b", "null", text)
    out = []
    try:
        stmts = parser.parse_sql(text)
    except pglast.parser.ParseError as e:
        # args[1] is the error offset; exact here because the text is ASCII (see above).
        return [f"{path}:{_line_of(text, e.args[1])}: {e.args[0]}"]
    for raw_stmt in stmts:
        node = raw_stmt.stmt
        kind = type(node).__name__
        start = raw_stmt.stmt_location or 0
        length = raw_stmt.stmt_len or (len(text) - start)
        sql = text[start:start + length]
        is_fn = kind == "CreateFunctionStmt"
        is_do = kind == "DoStmt"
        if not (is_fn or is_do):
            continue
        lang = None
        for opt in (node.options if is_fn else node.args) or ():
            if opt.defname == "language":
                lang = opt.arg.sval if hasattr(opt.arg, "sval") else str(opt.arg)
        # A DO block without LANGUAGE is plpgsql; a function must say it.
        if (lang or ("plpgsql" if is_do else "")).lower() != "plpgsql":
            continue
        if is_do:
            # parse_plpgsql reads CREATE FUNCTION only: wrap the DO body as one.
            body = next(a.arg.sval for a in node.args if a.defname == "as")
            sql = ("create function pg_temp.do_block() returns void language plpgsql as $do$"
                   + body + "$do$")
        try:
            # The _json variant, not parse_plpgsql: libpg_query writes invalid JSON for a
            # trigger function's implicit variables, so decoding it fails on valid code.
            # Only whether the parse raised matters here.
            parser.parse_plpgsql_json(sql)
        except Exception as e:  # pglast raises its own error types per version
            msg = str(e).split("\n")[0]
            # A record[] variable is a type question the server answers, not syntax:
            # without a database the parser cannot resolve it, so it is not reported.
            if "pseudo-type" in msg:
                continue
            out.append(f"{path}:{_line_of(text, start)}: plpgsql body: {msg}")
    return out


def main(paths):
    bad = 0
    for p in paths:
        for problem in check(p):
            print(problem)
            bad += 1
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
