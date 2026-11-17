#!/usr/bin/env python3
"""Reads telemetry from the Worker's Analytics Engine dataset (007-telemetry-logging).

    tools/telemetry.py summary [--days N]     captures by outcome, and p50/p95 timings
    tools/telemetry.py errors  [--days N]     errors by stage and message
    tools/telemetry.py recent  [--limit N]    the newest entries
    tools/telemetry.py install ID [--limit N] one install's newest entries
    tools/telemetry.py events [--event NAME] [--where field=value]... [--install ID] [--days N] [--limit N]
                                              usage events by name, install and time (asked of the server),
                                              then by --where values in their fields (on this Mac)

Needs CF_ANALYTICS_TOKEN (a token with Account Analytics: Read) and CF_ACCOUNT_ID, from the environment or from
~/.config/literacy/cf-analytics.env. Every request stops after 30 seconds.
"""
import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request

UUID = re.compile(r"^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$")


def settings():
    values = {}
    path = os.path.expanduser("~/.config/literacy/cf-analytics.env")
    if os.path.exists(path):
        for line in open(path):
            key, _, value = line.strip().partition("=")
            if key and value:
                values[key] = value
    for key in ("CF_ANALYTICS_TOKEN", "CF_ACCOUNT_ID"):
        values[key] = os.environ.get(key, values.get(key, ""))
        if not values[key]:
            sys.exit(f"{key} is not set (environment or ~/.config/literacy/cf-analytics.env)")
    return values


def query(sql):
    s = settings()
    request = urllib.request.Request(
        f"https://api.cloudflare.com/client/v4/accounts/{s['CF_ACCOUNT_ID']}/analytics_engine/sql",
        data=(sql + " FORMAT JSON").encode(),
        headers={"Authorization": f"Bearer {s['CF_ANALYTICS_TOKEN']}"},
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.load(response)["data"]
    except urllib.error.HTTPError as error:
        sys.exit(f"query failed ({error.code}): {error.read().decode()[:300]}")
    except (urllib.error.URLError, TimeoutError) as error:
        sys.exit(f"query failed: {error}")


def table(rows):
    if not rows:
        print("(no rows)")
        return
    columns = list(rows[0])
    cells = [[("" if row[c] is None else str(row[c])) for c in columns] for row in rows]
    widths = [max(len(c), *(len(r[i]) for r in cells)) for i, c in enumerate(columns)]
    print("  ".join(c.ljust(w) for c, w in zip(columns, widths)))
    for row in cells:
        print("  ".join(v.ljust(w) for v, w in zip(row, widths)))


def since(days):
    return f"timestamp > NOW() - INTERVAL '{int(days)}' DAY"


FIELD = re.compile(r"^[A-Za-z0-9_]{1,64}$")


FETCH = 1000  # rows asked of the engine; --where and --limit apply to these on the Mac


def literal(value, what):
    """A SQL string literal. Only documented SQL is used, so a single quote cannot be escaped: it is refused."""
    if "'" in value:
        sys.exit(f"{what} must not contain a single quote: {value!r}")
    return f"'{value}'"


def events_sql(event=None, install=None, days=7):
    """Usage entries (blob1 'usage', blob2 the name, blob13 the values as JSON) in time, by name and install."""
    conditions = ["blob1 = 'usage'", since(days)]
    if event:
        conditions.append(f"blob2 = {literal(event, '--event')}")
    if install:
        if not UUID.match(install):
            sys.exit("--install needs the install id (a UUID)")
        conditions.append(f"index1 = {literal(install.lower(), '--install')}")
    return (f"SELECT timestamp, blob2 AS event, blob4 AS version, blob13 AS fields, index1 AS install "
            f"FROM literacy_telemetry WHERE {' AND '.join(conditions)} ORDER BY timestamp DESC LIMIT {FETCH}")


def parse_where(items):
    """[(field, value)] from field=value strings."""
    pairs = []
    for item in items:
        field, sep, value = item.partition("=")
        if not sep or not FIELD.match(field):
            sys.exit(f"--where needs field=value with a field of letters, digits and _: {item!r}")
        literal(value, "--where value")
        pairs.append((field, value))
    return pairs


def matches(row, pairs):
    try:
        fields = json.loads(row.get("fields") or "{}")
    except ValueError:
        return False
    if not isinstance(fields, dict):
        return False
    for field, value in pairs:
        got = fields.get(field)
        if isinstance(got, bool):
            got = "true" if got else "false"
        if got is None or str(got) != value:
            return False
    return True


def filter_rows(rows, pairs, limit):
    return [row for row in rows if matches(row, pairs)][:int(limit)]


# Columns are in research R10 / data-model.md "Data point".
ENTRY = ("SELECT timestamp, blob1 AS kind, blob2 AS outcome_or_stage, blob3 AS pair, blob4 AS version, "
         "blob5 AS mode, double1 AS passages, double13 AS collect_ms, blob13 AS message, index1 AS install")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["summary", "errors", "recent", "install", "events"])
    parser.add_argument("id", nargs="?")
    parser.add_argument("--days", type=int, default=7)
    parser.add_argument("--event")
    parser.add_argument("--where", action="append", default=[], metavar="field=value")
    parser.add_argument("--install")
    parser.add_argument("--limit", type=int, default=20)
    args = parser.parse_args()
    if args.command == "summary":
        print(f"Captures by outcome, last {args.days} days")
        table(query("SELECT blob2 AS outcome, SUM(_sample_interval) AS captures FROM literacy_telemetry "
                    f"WHERE blob1 = 'event' AND {since(args.days)} GROUP BY outcome ORDER BY captures DESC"))
        print("\nTimings in ms (p50 / p95)")
        table(query("SELECT quantileWeighted(0.5)(double4, _sample_interval) AS first_shown_p50, "
                    "quantileWeighted(0.95)(double4, _sample_interval) AS first_shown_p95, "
                    "quantileWeighted(0.95)(double7, _sample_interval) AS recognize_p95, "
                    "quantileWeighted(0.95)(double11, _sample_interval) AS translate_p95 "
                    f"FROM literacy_telemetry WHERE blob1 = 'event' AND {since(args.days)}"))
    elif args.command == "errors":
        print(f"Errors by stage, last {args.days} days")
        table(query("SELECT blob2 AS stage, blob13 AS message, SUM(_sample_interval) AS errors FROM literacy_telemetry "
                    f"WHERE blob1 = 'error' AND {since(args.days)} GROUP BY stage, message ORDER BY errors DESC"))
    elif args.command == "events":
        pairs = parse_where(args.where)
        rows = query(events_sql(args.event, args.install, args.days))
        if len(rows) >= FETCH:
            print(f"(only the newest {FETCH} entries in the window were fetched; narrow --days, --event or --install)",
                  file=sys.stderr)
        table(filter_rows(rows, pairs, args.limit))
    elif args.command == "recent":
        table(query(f"{ENTRY} FROM literacy_telemetry ORDER BY timestamp DESC LIMIT {int(args.limit)}"))
    else:
        if not args.id or not UUID.match(args.id):
            sys.exit("install needs the install id (a UUID)")
        table(query(f"{ENTRY} FROM literacy_telemetry WHERE index1 = '{args.id.lower()}' "
                    f"ORDER BY timestamp DESC LIMIT {int(args.limit)}"))


if __name__ == "__main__":
    main()
