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
