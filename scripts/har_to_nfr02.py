#!/usr/bin/env python3
"""HAR file(s) of the guest page -> the NFR-02 numbers (task N-3, #152).

NFR-02 (docs/testing/NFR_VERIFICATION_PLAN.md section 4.2): the guest page shows its status in <= 3 s and
transfers <= 1 MB compressed up to that moment, in ALL 10 cold loads on "Fast 4G".

usage:  python scripts/har_to_nfr02.py LOAD1.har [LOAD2.har ...] [options]
        (one HAR per cold load, or one HAR that holds several page loads; both work)

For each load the script prints:
  status_ms  time from the start of the navigation to the END of the status request, the response that
             carries the community name and validity (the first entry whose URL contains one of the
             --status-url texts). The first paint of the status comes right after it, so this is a lower
             bound of the render time; the page-side mark of P-F04 (N-3, Daniel) replaces it through
             --cutoff-ms when it exists: one value per load (LABEL=MS, repeated, or --cutoff-file with
             one "label,ms" row per load), because the mark differs from load to load. onContentLoad and
             onLoad are shown for context only.
  bytes      bytes on the wire up to that moment (response headers plus the compressed body of every entry
             that finished at or before it): Chrome's _transferSize when the HAR has it, otherwise
             headersSize + bodySize (bodySize is the compressed size). The page that was served from the
             cache counts 0, which is why the plan says "disable cache" between loads.
and the verdict: PASS only when there are --loads loads (default 10) and every one is within --max-ms
(default 3000) and --max-bytes (default 1000000, a decimal megabyte: the stricter reading of "1 MB").
One miss, or fewer loads than --loads, is not a pass (the plan: "one miss fails the NFR").

Privacy: the plan stores HARs without the token. The script never prints a URL, and it warns (exit code
unaffected) when a HAR still holds a "#" fragment anywhere but in a response body: a request URL, a redirect
URL, any other URL field, a page title (Chrome writes the page URL there) or a link in a header or an
initiator. It names the places in the file (for example pages[0].title), never the value.

exit code: 0 PASS, 1 FAIL or INCOMPLETE, 2 input error (unreadable file, not a HAR, a time that is not a
number, a --cutoff-ms that does not fit the loads). A load without a status request is reported as a failed
load, not as an input error.
Standard library only (Python 3.8 or newer).
"""
import argparse
import csv
import json
import os
import re
import sys
from datetime import datetime, timedelta, timezone

DEFAULT_STATUS_URLS = ("/rest/v1/rpc/", "/functions/v1/")

# A link with a fragment inside any text: a scheme or a path, then text without a space, then "#" and something.
LINK_WITH_FRAGMENT = re.compile(r"(?:[A-Za-z][A-Za-z0-9+.-]*://|/)[^\s\"'<>#]*#\S")
# Fields that hold a URL as a whole: a "#" anywhere in them is a fragment.
URL_FIELDS = ("url", "redirectURL", "_documentURL", "documentURL", "referrer")
# Response and post bodies are page content, not links: a "#" there (CSS, JS) is not the token.
BODY_PARENTS = ("content", "postData")


class HarError(Exception):
    pass


def parse_time(text):
    """ISO 8601 as written by Chrome ('2026-12-21T10:00:00.123Z' or with an offset) -> aware datetime."""
    m = re.fullmatch(r"(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2}:\d{2})(?:\.(\d+))?(Z|[+-]\d{2}:?\d{2})?", str(text).strip())
    if not m:
        raise HarError("unreadable time %r" % (text,))
    date, clock, frac, zone = m.groups()
    micro = int(((frac or "0") + "000000")[:6])
    if zone in (None, "Z"):
        tz = timezone.utc
    else:
        sign = 1 if zone[0] == "+" else -1
        digits = zone[1:].replace(":", "")
        tz = timezone(sign * timedelta(hours=int(digits[:2]), minutes=int(digits[2:])))
    base = datetime.strptime(date + "T" + clock, "%Y-%m-%dT%H:%M:%S")
    return base.replace(microsecond=micro, tzinfo=tz)


def millis(delta):
    return delta.total_seconds() * 1000.0


def transfer_bytes(entry):
    """Bytes on the wire of one entry (headers + compressed body)."""
    response = entry.get("response") or {}
    size = response.get("_transferSize")
    if isinstance(size, (int, float)) and size >= 0:
        return int(size)
    total = 0
    for key in ("headersSize", "bodySize"):
        value = response.get(key)
        if isinstance(value, (int, float)) and value > 0:  # -1 means unknown
            total += int(value)
    return total


def load_har(path):
    try:
        with open(path, "r", encoding="utf-8-sig") as handle:
            data = json.load(handle)
        log = data["log"]
        entries = log["entries"]
    except (OSError, ValueError, KeyError, TypeError) as error:
        raise HarError("%s: not a readable HAR file (%s)" % (path, error.__class__.__name__))
    if not isinstance(entries, list):
        raise HarError("%s: log.entries is not a list" % path)
    return log


def find_fragments(node, path="log", in_body=False):
    """Places in the HAR where a URL still has a '#' fragment (PMQ-03). Returns paths like 'log.pages[0].title';
    never a value. Browsers do not send the fragment, so request URLs are usually clean; Chrome writes the page
    URL, fragment included, to pages[].title. Anything that looks like a link is checked, except bodies."""
    found = []
    if isinstance(node, dict):
        for key, value in node.items():
            child = "%s.%s" % (path, key)
            if isinstance(value, str):
                if in_body and key == "text":
                    continue
                is_title = path.endswith("]") and ".pages[" in path and key == "title"
                if (key in URL_FIELDS and "#" in value) or (is_title and "#" in value) or LINK_WITH_FRAGMENT.search(value):
                    found.append(child)
            else:
                found.extend(find_fragments(value, child, key in BODY_PARENTS))
    elif isinstance(node, list):
        for index, value in enumerate(node):
            child = "%s[%d]" % (path, index)
            if isinstance(value, str):
                if LINK_WITH_FRAGMENT.search(value):
                    found.append(child)
            else:
                found.extend(find_fragments(value, child, in_body))
    return found


def split_loads(log, source):
    """One list of (label, page start, page timings, entries) per page load in the HAR."""
    pages = log.get("pages") or []
    entries = log["entries"]
    loads = []
    if pages:
        for index, page in enumerate(pages):
            ref = page.get("id")
            mine = [e for e in entries if e.get("pageref") == ref]
            if not mine:
                continue
            label = source if len(pages) == 1 else "%s#%d" % (source, index + 1)
            loads.append((label, parse_time(page["startedDateTime"]), page.get("pageTimings") or {}, mine))
        if not loads:
            raise HarError("%s: no entry belongs to a page of the HAR" % source)
        return loads
    if not entries:
        raise HarError("%s: the HAR has no entries" % source)
    start = min(parse_time(e["startedDateTime"]) for e in entries)
    return [(source, start, {}, entries)]


def measure(label, start, timings, entries, status_urls, cutoff_ms):
    """The numbers of one load. A load without a status request has status_ms None (a failed load)."""
    ends = []
    for entry in entries:
        began = millis(parse_time(entry["startedDateTime"]) - start)
        try:
            duration = max(float(entry.get("time") or 0), 0.0)
        except (TypeError, ValueError):
            raise HarError("%s: an entry has a time that is not a number" % label)
        ends.append((began + duration, entry))
    ends.sort(key=lambda pair: pair[0])
    status_ms = None
    note = ""
    if cutoff_ms is not None:
        status_ms = float(cutoff_ms)
        note = "cutoff given"
    else:
        for end, entry in ends:
            url = (entry.get("request") or {}).get("url", "")
            if any(text in url for text in status_urls):
                status_ms = end
                break
        if status_ms is None:
            note = "no status request found (see --status-url)"
    used = [entry for end, entry in ends if status_ms is not None and end <= status_ms + 1e-6]

    def timing(name):
        value = timings.get(name)
        return value if isinstance(value, (int, float)) and value >= 0 else None

    return {
        "load": label,
        "status_ms": status_ms,
        "bytes": sum(transfer_bytes(e) for e in used) if status_ms is not None else None,
        "requests": len(used) if status_ms is not None else None,
        "on_content_load_ms": timing("onContentLoad"),
        "on_load_ms": timing("onLoad"),
        "note": note,
    }


def judge(rows, loads_wanted, max_ms, max_bytes):
    """-> (verdict, list of reasons). Every load must pass; fewer loads than wanted is INCOMPLETE."""
    reasons = []
    for row in rows:
        if row["status_ms"] is None:
            row["ok"] = False
            reasons.append("%s: %s" % (row["load"], row["note"]))
            continue
        slow = row["status_ms"] > max_ms
        big = row["bytes"] > max_bytes
        row["ok"] = not (slow or big)
        if slow:
            reasons.append("%s: status %.0f ms > %d ms" % (row["load"], row["status_ms"], max_ms))
        if big:
            reasons.append("%s: %d bytes > %d bytes" % (row["load"], row["bytes"], max_bytes))
    if any(not row["ok"] for row in rows):
        return "FAIL", reasons
    if len(rows) < loads_wanted:
        return "INCOMPLETE", ["%d of %d loads measured" % (len(rows), loads_wanted)]
    return "PASS", reasons


def fmt(value, spec):
    return "-" if value is None else format(value, spec)


def print_table(rows):
    header = ("load", "status_ms", "bytes", "requests", "onContentLoad_ms", "onLoad_ms", "ok")
    lines = [header]
    for row in rows:
        lines.append((
            row["load"], fmt(row["status_ms"], ".0f"), fmt(row["bytes"], "d"), fmt(row["requests"], "d"),
            fmt(row["on_content_load_ms"], ".0f"), fmt(row["on_load_ms"], ".0f"), "yes" if row["ok"] else "NO",
        ))
    widths = [max(len(str(line[i])) for line in lines) for i in range(len(header))]
    for line in lines:
        print("  ".join(str(cell).ljust(widths[i]) if i == 0 else str(cell).rjust(widths[i]) for i, cell in enumerate(line)))


def summary(rows):
    ms = sorted(r["status_ms"] for r in rows if r["status_ms"] is not None)
    size = sorted(r["bytes"] for r in rows if r["bytes"] is not None)
    if not ms:
        return "no load with a status request"
    middle = len(ms) // 2
    median = ms[middle] if len(ms) % 2 else (ms[middle - 1] + ms[middle]) / 2
    return "status_ms: min %.0f, median %.0f, max %.0f; bytes: max %d (%d loads)" % (ms[0], median, ms[-1], size[-1], len(ms))


def write_csv(path, rows):
    with open(path, "w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(["load", "status_ms", "bytes", "requests", "on_content_load_ms", "on_load_ms", "ok"])
        for row in rows:
            writer.writerow([row["load"], fmt(row["status_ms"], ".1f"), row["bytes"] if row["bytes"] is not None else "",
                             row["requests"] if row["requests"] is not None else "",
                             fmt(row["on_content_load_ms"], ".0f"), fmt(row["on_load_ms"], ".0f"), "yes" if row["ok"] else "no"])


def parse_cutoffs(options, cutoff_file):
    """--cutoff-ms values and --cutoff-file rows -> (bare value or None, {label: ms}). PMQ-04: the page-side mark
    differs per load, so a value counts for one named load; a bare number is only for a run with a single load."""
    bare = None
    named = {}

    def number(text, where):
        try:
            value = float(text)
        except ValueError:
            raise HarError("%s: %r is not a number of milliseconds" % (where, text))
        if not 0 <= value < float("inf"):
            raise HarError("%s: the cutoff must be a number of milliseconds >= 0" % where)
        return value

    for option in options or []:
        label, sep, text = option.rpartition("=")
        if sep:
            named[label.strip()] = number(text, "--cutoff-ms")
        elif bare is not None:
            raise HarError("--cutoff-ms: more than one bare value; give LABEL=MS for each load")
        else:
            bare = number(option, "--cutoff-ms")
    if cutoff_file:
        try:
            with open(cutoff_file, "r", encoding="utf-8-sig", newline="") as handle:
                rows = list(csv.reader(handle))
        except OSError as error:
            raise HarError("%s: cannot read the cutoff file (%s)" % (cutoff_file, error.__class__.__name__))
        for row in rows:
            if not row or not "".join(row).strip():
                continue
            if len(row) != 2:
                raise HarError("%s: every row must be label,ms" % cutoff_file)
            if row[0].strip().lower() == "label" and not row[1].strip()[:1].isdigit():
                continue  # a header row
            named[row[0].strip()] = number(row[1], cutoff_file)
    return bare, named


def label_names(label):
    """The names a load answers to: its label as printed, and the same with only the file name of the path."""
    path, hash_, number = label.partition("#")
    return {label, os.path.basename(path) + hash_ + number}


def assign_cutoffs(labels, bare, named):
    """-> {label: cutoff ms or None}. Every load gets its own value or none; a value that matches no load, or a
    run that gives values for only some of the loads, is an input error (a wrong mark must not pass silently)."""
    if bare is not None and named:
        raise HarError("--cutoff-ms: do not mix a bare value with LABEL=MS values")
    if bare is not None:
        if len(labels) != 1:
            raise HarError("--cutoff-ms: a bare value fits one load, but %d were read; give LABEL=MS for each load "
                           "(the page-side mark differs per load)" % len(labels))
        return {labels[0]: bare}
    if not named:
        return {label: None for label in labels}
    result, used = {}, set()
    for label in labels:
        hits = [key for key in named if key in label_names(label)]
        if len(hits) != 1:
            raise HarError("--cutoff-ms: no value for the load %s" % label if not hits else
                           "--cutoff-ms: more than one value for the load %s" % label)
        result[label] = named[hits[0]]
        used.add(hits[0])
    unused = sorted(set(named) - used)
    if unused:
        raise HarError("--cutoff-ms: no load is called %s" % ", ".join(unused))
    return result


def run(argv):
    parser = argparse.ArgumentParser(description="HAR file(s) of the guest page -> the NFR-02 numbers.")
    parser.add_argument("har", nargs="+", help="HAR file: one cold load each, or one file with several loads")
    parser.add_argument("--status-url", action="append", dest="status_urls", metavar="TEXT",
                        help="text of the URL of the status request (repeatable; default: %s)" % ", ".join(DEFAULT_STATUS_URLS))
    parser.add_argument("--cutoff-ms", action="append", metavar="LABEL=MS",
                        help="count to this moment instead of the end of the status request (the page-side render mark "
                        "of P-F04, in ms from the start of the navigation). One per load, matched by the load label "
                        "as printed (or its file name): --cutoff-ms load01.har=1450 --cutoff-ms load02.har=1620. "
                        "A bare number is accepted only when the run has exactly one load")
    parser.add_argument("--cutoff-file", metavar="FILE", help="CSV with one 'label,ms' row per load (same meaning)")
    parser.add_argument("--loads", type=int, default=10, help="loads the NFR needs (default 10)")
    parser.add_argument("--max-ms", type=int, default=3000, help="limit of the status time (default 3000)")
    parser.add_argument("--max-bytes", type=int, default=1000000, help="limit of the compressed bytes (default 1000000)")
    parser.add_argument("--csv", metavar="FILE", help="also write the table to this CSV file")
    args = parser.parse_args(argv)
    status_urls = tuple(args.status_urls) if args.status_urls else DEFAULT_STATUS_URLS

    rows = []
    fragments = []
    try:
        bare, named = parse_cutoffs(args.cutoff_ms, args.cutoff_file)
        loads = []
        for path in args.har:
            log = load_har(path)
            places = find_fragments(log)
            if places:
                fragments.append((path, places))
            loads.extend(split_loads(log, path))
        cutoffs = assign_cutoffs([load_[0] for load_ in loads], bare, named)
        for label, start, timings, entries in loads:
            rows.append(measure(label, start, timings, entries, status_urls, cutoffs[label]))
    except (HarError, KeyError, TypeError, ValueError) as error:
        print("error: %s" % (error if isinstance(error, HarError) else "unexpected HAR structure (%r)" % (error,)), file=sys.stderr)
        return 2

    verdict, reasons = judge(rows, args.loads, args.max_ms, args.max_bytes)
    print_table(rows)
    print()
    print(summary(rows))
    for path, places in fragments:
        shown = ", ".join(places[:5]) + (" ..." if len(places) > 5 else "")
        print("warning: a URL in the HAR still has a '#' fragment; remove it before the HAR is attached (the token): "
              "%s, %d place(s): %s" % (path, len(places), shown))
    for reason in reasons:
        print("  - " + reason)
    print("NFR-02: %s (limits: %d ms, %d bytes, %d loads)" % (verdict, args.max_ms, args.max_bytes, args.loads))
    if args.csv:
        write_csv(args.csv, rows)
    return 0 if verdict == "PASS" else 1


if __name__ == "__main__":
    sys.exit(run(sys.argv[1:]))
