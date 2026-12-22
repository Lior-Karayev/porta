"""Tests of scripts/har_to_nfr02.py: python -I -m unittest discover -s scripts/tests -v  (from the repository root)."""
import contextlib
import io
import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import har_to_nfr02 as har  # noqa: E402

START = "2026-12-21T10:00:00.000Z"


def entry(url, offset_ms, time_ms, transfer=None, headers=-1, body=-1, pageref=None):
    seconds, ms = divmod(offset_ms, 1000)
    response = {"headersSize": headers, "bodySize": body}
    if transfer is not None:
        response["_transferSize"] = transfer
    item = {
        "startedDateTime": "2026-12-21T10:00:%02d.%03dZ" % (seconds, ms),
        "time": time_ms,
        "request": {"url": url},
        "response": response,
    }
    if pageref:
        item["pageref"] = pageref
    return item


def load(status_end_ms=1800, status_transfer=2000, extra=None):
    """One cold load: the page, a script, the status RPC (ends at status_end_ms) and a later image."""
    entries = [
        entry("https://porta.web.app/i/", 0, 300, transfer=4000),
        entry("https://porta.web.app/app.js", 300, 700, transfer=150000),
        entry("https://x.supabase.co/rest/v1/rpc/guest_status", 1000, status_end_ms - 1000, transfer=status_transfer),
        entry("https://porta.web.app/late.png", status_end_ms + 50, 400, transfer=500000),
    ]
    return entries + (extra or [])


def har_file(directory, name, entries, pages=None):
    log = {"entries": entries}
    if pages is not None:
        log["pages"] = pages
    path = os.path.join(directory, name)
    with open(path, "w", encoding="utf-8") as handle:
        json.dump({"log": log}, handle)
    return path


def run(args):
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        code = har.run(args)
    return code, out.getvalue(), err.getvalue()


class HarToNfr02Test(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = self.tmp.name

    def tearDown(self):
        self.tmp.cleanup()

    def files(self, count, **kwargs):
        return [har_file(self.dir, "load%02d.har" % i, load(**kwargs)) for i in range(count)]

    def test_ten_good_loads_pass_and_count_only_up_to_the_status_request(self):
        code, out, _ = run(self.files(10))
        self.assertEqual(code, 0, out)
        self.assertIn("NFR-02: PASS", out)
        self.assertIn("1800", out)
        self.assertIn("156000", out)  # 4000 + 150000 + 2000; the image after the status request is not counted

    def test_one_slow_load_fails_the_whole_run(self):
        files = self.files(9) + [har_file(self.dir, "slow.har", load(status_end_ms=3200))]
        code, out, _ = run(files)
        self.assertEqual(code, 1)
        self.assertIn("NFR-02: FAIL", out)
        self.assertIn("slow.har: status 3200 ms > 3000 ms", out)

    def test_one_heavy_load_fails(self):
        files = self.files(9) + [har_file(self.dir, "big.har", load(status_transfer=900000))]
        code, out, _ = run(files)
        self.assertEqual(code, 1)
        self.assertIn("big.har: 1054000 bytes > 1000000 bytes", out)

    def test_fewer_than_ten_loads_is_incomplete_not_a_pass(self):
        code, out, _ = run(self.files(9))
        self.assertEqual(code, 1)
        self.assertIn("NFR-02: INCOMPLETE", out)
        self.assertIn("9 of 10 loads measured", out)

    def test_the_limits_are_inclusive(self):
        code, out, _ = run(self.files(1, status_end_ms=3000) + ["--loads", "1"])
        self.assertEqual(code, 0, out)

    def test_a_load_without_a_status_request_fails(self):
        path = har_file(self.dir, "nostatus.har", [entry("https://porta.web.app/i/", 0, 300, transfer=4000)])
        code, out, _ = run([path, "--loads", "1"])
        self.assertEqual(code, 1)
        self.assertIn("no status request found", out)

    def test_status_url_option_and_cutoff_option(self):
        path = har_file(self.dir, "a.har", load())
        code, out, _ = run([path, "--loads", "1", "--status-url", "/app.js"])
        self.assertEqual(code, 0)
        self.assertIn("154000", out)  # page + app.js only
        code, out, _ = run([path, "--loads", "1", "--cutoff-ms", "400"])
        self.assertEqual(code, 0)
        self.assertIn("4000", out)

    def test_sizes_without_transfer_size_use_headers_plus_compressed_body(self):
        entries = [entry("https://x.supabase.co/rest/v1/rpc/s", 0, 500, headers=300, body=1200)]
        code, out, _ = run([har_file(self.dir, "plain.har", entries), "--loads", "1"])
        self.assertEqual(code, 0)
        self.assertIn("1500", out)

    def test_one_har_with_several_pages_is_split_into_loads(self):
        pages, entries = [], []
        for i in range(3):
            ref = "page_%d" % i
            pages.append({"id": ref, "startedDateTime": START, "pageTimings": {"onContentLoad": 900, "onLoad": 2500}})
            entries += [dict(e, pageref=ref) for e in load()]
        code, out, _ = run([har_file(self.dir, "all.har", entries, pages), "--loads", "3"])
        self.assertEqual(code, 0, out)
        self.assertIn("all.har#3", out)
        self.assertIn("900", out)

    def test_csv_output_and_no_url_is_printed(self):
        path = har_file(self.dir, "a.har", load())
        csv_path = os.path.join(self.dir, "out.csv")
        code, out, _ = run([path, "--loads", "1", "--csv", csv_path])
        self.assertEqual(code, 0)
        self.assertNotIn("supabase.co", out)
        with open(csv_path, encoding="utf-8") as handle:
            self.assertEqual(len(handle.read().strip().splitlines()), 2)

    def test_a_fragment_in_a_url_is_warned_about(self):
        path = har_file(self.dir, "t.har", load(extra=[entry("https://porta.web.app/i/#abc", 5000, 10)]))
        code, out, _ = run([path, "--loads", "1"])
        self.assertIn("warning: a URL in the HAR still has a '#' fragment", out)
        self.assertNotIn("abc", out)

    def paged(self, name, title="Porta", extra_entry=None, **page):
        """A HAR with one page (so the page URL can sit in pages[].title, as Chrome writes it)."""
        entries = [dict(e, pageref="page_1") for e in load()]
        if extra_entry:
            entries.append(dict(extra_entry, pageref="page_1"))
        pages = [dict({"id": "page_1", "startedDateTime": START, "title": title, "pageTimings": {}}, **page)]
        return har_file(self.dir, name, entries, pages)

    def test_a_fragment_only_in_the_page_title_is_warned_about(self):
        # PMQ-03: Chrome puts the page URL, fragment included, in pages[].title; no request URL has it.
        path = self.paged("t.har", title="https://porta.web.app/i/#tokenvalue123")
        code, out, _ = run([path, "--loads", "1"])
        self.assertEqual(code, 0)
        self.assertIn("warning: a URL in the HAR still has a '#' fragment", out)
        self.assertIn("log.pages[0].title", out)
        self.assertNotIn("tokenvalue123", out)

    def test_a_fragment_in_a_redirect_or_a_header_link_is_warned_about(self):
        redirect = entry("https://porta.web.app/r", 5000, 10)
        redirect["response"]["redirectURL"] = "https://porta.web.app/i/#tokenvalue123"
        out = run([self.paged("r.har", extra_entry=redirect), "--loads", "1"])[1]
        self.assertIn("redirectURL", out)
        self.assertNotIn("tokenvalue123", out)
        header = entry("https://porta.web.app/h", 5000, 10)
        header["request"]["headers"] = [{"name": "Referer", "value": "https://porta.web.app/i/#tokenvalue123"}]
        out = run([self.paged("h.har", extra_entry=header), "--loads", "1"])[1]
        self.assertIn("headers[0].value", out)
        self.assertNotIn("tokenvalue123", out)

    def test_a_hash_in_a_response_body_or_a_plain_title_is_not_a_fragment(self):
        body = entry("https://porta.web.app/site.css", 5000, 10)
        body["response"]["content"] = {"text": "a.b { color: #fff } see https://porta.web.app/x#y"}
        out = run([self.paged("b.har", title="Porta - invitation", extra_entry=body), "--loads", "1"])[1]
        self.assertNotIn("warning", out)

    def test_a_clean_har_has_no_warning(self):
        out = run([har_file(self.dir, "c.har", load()), "--loads", "1"])[1]
        self.assertNotIn("warning", out)

    def three_loads(self):
        pages, entries = [], []
        for i in range(3):
            ref = "page_%d" % i
            pages.append({"id": ref, "startedDateTime": START, "pageTimings": {}})
            entries += [dict(e, pageref=ref) for e in load()]
        return har_file(self.dir, "all.har", entries, pages)

    def test_cutoff_per_load_matched_by_label(self):
        # PMQ-04: the page-side mark differs per load, so each load gets its own value.
        path = self.three_loads()
        code, out, _ = run([path, "--loads", "3", "--cutoff-ms", "all.har#1=400", "--cutoff-ms", "all.har#2=1100",
                            "--cutoff-ms", "all.har#3=2200"])
        self.assertEqual(code, 0, out)
        lines = {os.path.basename(line.split()[0]): line.split() for line in out.splitlines() if "all.har#" in line}
        self.assertEqual([lines["all.har#%d" % i][1] for i in (1, 2, 3)], ["400", "1100", "2200"])
        # the bytes follow each cutoff: 400 ms = the page only, 1100 ms adds app.js, 2200 ms adds the status RPC
        self.assertEqual([lines["all.har#%d" % i][2] for i in (1, 2, 3)], ["4000", "154000", "156000"])

    def test_cutoff_by_full_path_and_by_file_name_and_from_a_file(self):
        path = self.three_loads()
        full = [path + "#1=400", path + "#2=500", path + "#3=600"]
        args = [path, "--loads", "3"] + [x for value in full for x in ("--cutoff-ms", value)]
        self.assertEqual(run(args)[0], 0)
        csv_path = os.path.join(self.dir, "cut.csv")
        with open(csv_path, "w", encoding="utf-8") as handle:
            handle.write("label,ms\nall.har#1,400\nall.har#2,500\nall.har#3,600\n")
        code, out, _ = run([path, "--loads", "3", "--cutoff-file", csv_path])
        self.assertEqual(code, 0, out)
        self.assertIn("600", out)

    def test_a_bare_cutoff_with_several_loads_is_an_input_error(self):
        code, _, err = run([self.three_loads(), "--loads", "3", "--cutoff-ms", "400"])
        self.assertEqual(code, 2)
        self.assertIn("LABEL=MS", err)

    def test_a_cutoff_that_fits_no_load_or_misses_a_load_is_an_input_error(self):
        path = self.three_loads()
        code, _, err = run([path, "--loads", "3", "--cutoff-ms", "all.har#1=400", "--cutoff-ms", "all.har#2=400"])
        self.assertEqual(code, 2)
        self.assertIn("no value for the load", err)
        code, _, err = run([path, "--loads", "3", "--cutoff-ms", "all.har#1=1", "--cutoff-ms", "all.har#2=1",
                            "--cutoff-ms", "all.har#3=1", "--cutoff-ms", "all.har#9=1"])
        self.assertEqual(code, 2)
        self.assertIn("no load is called", err)
        self.assertEqual(run([path, "--loads", "3", "--cutoff-ms", "all.har#1=abc"])[0], 2)

    def test_an_entry_time_that_is_not_a_number_is_exit_code_2_not_a_traceback(self):
        entries = load()
        entries[1]["time"] = "fast"
        code, _, err = run([har_file(self.dir, "n.har", entries), "--loads", "1"])
        self.assertEqual(code, 2)
        self.assertIn("not a number", err)

    def test_unreadable_input_is_exit_code_2(self):
        bad = os.path.join(self.dir, "bad.har")
        with open(bad, "w", encoding="utf-8") as handle:
            handle.write("not json")
        self.assertEqual(run([bad])[0], 2)
        self.assertEqual(run([os.path.join(self.dir, "missing.har")])[0], 2)

    def test_time_offsets_and_fractions_are_read(self):
        a = har.parse_time("2026-12-21T12:00:00.5+02:00")
        b = har.parse_time("2026-12-21T10:00:00.500000Z")
        self.assertEqual(a, b)


if __name__ == "__main__":
    unittest.main()
