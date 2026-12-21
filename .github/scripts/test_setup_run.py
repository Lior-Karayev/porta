"""Tests of .github/scripts/setup-run.py (INF #185): the allowlist lint, the classification and the SQL generator.
Run: python -I -m unittest discover -s .github/scripts -p 'test_setup_run.py'   (standard library only)"""
import hashlib
import importlib.util
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("setup_run", os.path.join(HERE, "setup-run.py"))
setup_run = importlib.util.module_from_spec(spec)
spec.loader.exec_module(setup_run)

PATH = "supabase/setup/runs/20261222-demo.sql"
GIT = "a" * 40

GOOD = """-- Demo community and gates (reviewed)
select porta_setup.create_community(p_name => 'Porta Demo', p_time_zone => 'Asia/Jerusalem');
select porta_setup.add_gate(p_community => 'Porta Demo', p_gate => 'Main gate');
select porta_setup.set_gate_active(p_community => 'Porta Demo', p_gate => 'Main gate', p_active => true);
-- verify:
select porta_setup.verify_community(p_name => 'Porta Demo', p_time_zone => 'Asia/Jerusalem');
select porta_setup.verify_gate(p_community => 'Porta Demo', p_gate => 'Main gate', p_active => true);
select porta_setup.verify_gate_count(p_community => 'Porta Demo', p_active => true, p_expected => 1);
"""


def lint(text, path=PATH):
    return setup_run.lint(path, text.encode("utf-8"))


def refused(test, text, needle=None, path=PATH):
    with test.assertRaises(setup_run.RunFileError) as caught:
        lint(text, path)
    if needle:
        test.assertIn(needle, str(caught.exception))


class SetupRunTest(unittest.TestCase):
    def test_a_good_routine_file(self):
        result = lint(GOOD)
        self.assertEqual(result["class"], "routine")
        self.assertEqual(result["calls"], ["create_community", "add_gate", "set_gate_active"])
        self.assertEqual(len(result["verifies"]), 3)
        self.assertEqual(result["sha256"], hashlib.sha256(GOOD.encode()).hexdigest())

    def test_make_administrator_and_remove_member_make_a_run_privileged(self):
        for call in ("make_administrator(p_community => 'C', p_email => 'a@b.test')",
                     "remove_member(p_community => 'C', p_email => 'a@b.test')"):
            text = "select porta_setup.%s;\n-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n" % call
            self.assertEqual(lint(text)["class"], "privileged")

    def test_the_directive_makes_a_run_privileged(self):
        text = "-- privileged: yes\n" + GOOD
        result = lint(text)
        self.assertEqual(result["class"], "privileged")
        self.assertIn("-- privileged: yes", result["privileged_because"])

    def test_a_deactivation_alone_is_routine(self):
        text = ("select porta_setup.set_gate_active(p_community => 'C', p_gate => 'G', p_active => false);\n"
                "-- verify:\nselect porta_setup.verify_gate(p_community => 'C', p_gate => 'G', p_active => false);\n")
        self.assertEqual(lint(text)["class"], "routine")

    def test_crlf_is_accepted(self):
        self.assertEqual(lint(GOOD.replace("\n", "\r\n"))["class"], "routine")

    def test_a_statement_may_span_lines(self):
        text = ("select porta_setup.create_community(\n  p_name => 'C',\n  p_time_zone => 'UTC'\n);\n"
                "-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n")
        self.assertEqual(lint(text)["calls"], ["create_community"])

    # ---- fail closed
    def test_arbitrary_sql_is_refused(self):
        for statement in ("drop table public.communities;", "select 1;", "delete from public.gates;",
                          "insert into public.gates (name) values ('x');", "do $$ begin end $$;",
                          "select porta_private.rate_limit_purge(now());", "select porta_setup.run_begin('a','b','c','d');",
                          "select pg_sleep(100);", "set role postgres;", "alter role porta_setup superuser;",
                          "create function f() returns int language sql as 'select 1';"):
            refused(self, statement + "\n" + GOOD, None)

    def test_psql_meta_commands_comments_and_blocks_are_refused(self):
        for line in ("\\! echo hi", "\\i /etc/passwd", "/* block */", "\\set x 1"):
            refused(self, line + "\n" + GOOD)

    def test_the_run_functions_and_other_procedures_are_not_calls(self):
        for proc in ("run_call(p_index => 1, p_procedure => 'x', p_result => 'created')", "run_finish()", "_guard(p_admin => true)"):
            text = "select porta_setup.%s;\n-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n" % proc
            refused(self, text)

    def test_a_verify_function_before_the_marker_and_a_call_after_it_are_refused(self):
        refused(self, "select porta_setup.verify_community(p_name => 'C');\n-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n", "must be a setup procedure")
        refused(self, GOOD + "select porta_setup.add_gate(p_community => 'C', p_gate => 'G');\n", "only verify_*")

    def test_the_marker_and_a_verify_block_are_required(self):
        refused(self, GOOD.split("-- verify:")[0], "needs a '-- verify:'")
        refused(self, GOOD.split("select porta_setup.verify_community")[0], "needs a '-- verify:'")
        refused(self, "-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n", "no call")
        refused(self, GOOD + "-- verify:\n", "twice")

    def test_arguments_must_be_named_known_and_complete(self):
        base = "select porta_setup.%s;\n-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n"
        refused(self, base % "add_gate('C', 'G')", "name => value")
        refused(self, base % "add_gate(p_community => 'C')", "missing")
        refused(self, base % "add_gate(p_community => 'C', p_gate => 'G', p_extra => 'x')", "unknown argument")
        refused(self, base % "add_gate(p_community => 'C', p_community => 'D', p_gate => 'G')", "twice")
        refused(self, base % "add_gate()", "no arguments")
        refused(self, base % "set_gate_active(p_community => 'C', p_gate => 'G', p_active => 'true')", "true or false")
        refused(self, base % "add_gate(p_community => 'C', p_gate => 5)", "string")
        refused(self, base % "add_gate(p_community => (select 'x'), p_gate => 'G')", "name => value")
        refused(self, base % "add_gate(p_community => 'C' || 'D', p_gate => 'G')", "name => value")
        refused(self, base % "add_gate(p_community => 'C' p_gate => 'G')", "name => value")

    def test_strings_are_bounded_and_clean(self):
        base = "select porta_setup.add_gate(p_community => '%s', p_gate => 'G');\n-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n"
        refused(self, base % ("x" * 201), "too long")
        refused(self, base % "a\\b", "backslash")
        refused(self, base % "a\tb", "control")

    def test_invisible_and_formatting_characters_in_a_string_are_refused(self):
        base = "select porta_setup.add_gate(p_community => 'C', p_gate => '%s');\n-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n"
        for ch in ("\u202e", "\u200b", "\u2028", "\u0085", "\u00a0", "\ufeff", "\u2029",
                   "\u3164", "\u115f", "\u2800", "\u034f", "\ufe0f", "\ufffc", "\u0336"):
            refused(self, base % ("Main" + ch + "gate"), "invisible")
        self.assertEqual(lint(base % "Main gate")["calls"], ["add_gate"])
        self.assertEqual(lint(base % "Hebrew \u05e9\u05e2\u05e8")["calls"], ["add_gate"])

    def test_a_trailing_comma_and_a_trailing_newline_in_the_path_are_refused(self):
        refused(self, "select porta_setup.add_gate(p_community => 'C', p_gate => 'G',);\n-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n", "trailing comma")
        refused(self, GOOD, "path", path=PATH + "\n")

    def test_text_after_a_statement_and_trailing_comments_are_refused(self):
        refused(self, "select porta_setup.add_gate(p_community => 'C', p_gate => 'G'); select 1;\n" + GOOD, "after the end")
        refused(self, "select porta_setup.add_gate(p_community => 'C', p_gate => 'G'); -- why\n" + GOOD, "after the end")
        refused(self, "select porta_setup.add_gate(p_community => 'C', -- why\n p_gate => 'G');\n" + GOOD, "whole line")

    def test_an_unterminated_statement_or_string_is_refused(self):
        refused(self, GOOD + "select porta_setup.verify_community(p_name => 'C')", "ends inside")
        refused(self, GOOD + "select porta_setup.verify_community(p_name => 'C);\n", "ends inside")

    def test_a_semicolon_or_comment_marker_inside_a_string_is_data(self):
        text = ("select porta_setup.add_gate(p_community => 'C; drop table x', p_gate => 'G -- not a comment');\n"
                "-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n")
        result = lint(text)
        self.assertEqual(result["_calls"][0]["arguments"]["p_community"], "C; drop table x")

    def test_path_size_and_encoding(self):
        for bad in ("supabase/setup/runs/demo.sql", "supabase/setup/runs/20261222_Demo.sql", "supabase/setup/other/20261222-a.sql",
                    "supabase/setup/runs/20261222-a.sql.txt", "supabase/setup/runs/../runs/20261222-a.sql", "supabase/setup/runs/2026-12-22-a.sql"):
            refused(self, GOOD, "path", path=bad)
        refused(self, GOOD + "-- " + "x" * 70000 + "\n", "larger")
        with self.assertRaises(setup_run.RunFileError):
            setup_run.lint(PATH, b"\xff\xfe select")
        refused(self, GOOD.replace("Demo", "Demo\x00"), "NUL")

    def test_too_many_calls(self):
        calls = "select porta_setup.add_gate(p_community => 'C', p_gate => 'G');\n" * 200
        refused(self, calls + "-- verify:\nselect porta_setup.verify_community(p_name => 'C');\n", "more than")

    # ---- the SQL generator
    def test_the_sql_is_rebuilt_from_tokens_and_quotes_are_doubled(self):
        text = ("select porta_setup.add_gate(p_community => 'O''Brien', p_gate => 'Gate; drop table x');\n"
                "-- verify:\nselect porta_setup.verify_gate(p_community => 'O''Brien', p_gate => 'Gate; drop table x', p_active => true);\n")
        data = text.encode()
        script = setup_run.sql(PATH, data, hashlib.sha256(data).hexdigest(), GIT, "123")
        self.assertIn("porta_setup.add_gate(p_community => 'O''Brien', p_gate => 'Gate; drop table x')", script)
        self.assertTrue(script.startswith("\\set ON_ERROR_STOP on\n"))
        self.assertIn("begin;", script)
        self.assertIn("run_finish()", script)
        self.assertTrue(script.index("run_begin") < script.index("run_call") < script.index("run_verify") < script.index("run_finish"))
        self.assertIn("commit;", script)
        # one transaction: exactly one begin and one commit
        self.assertEqual(script.count("\nbegin;"), 1)
        self.assertEqual(script.count("\ncommit;"), 1)

    def test_the_comments_of_the_file_never_reach_the_script(self):
        text = "-- secret note \\! rm -rf /\n" + GOOD
        data = text.encode()
        script = setup_run.sql(PATH, data, hashlib.sha256(data).hexdigest(), GIT, "7")
        self.assertNotIn("secret note", script)
        self.assertNotIn("rm -rf", script)

    def test_the_checksum_git_sha_and_run_id_are_checked(self):
        data = GOOD.encode()
        sha = hashlib.sha256(data).hexdigest()
        with self.assertRaises(setup_run.RunFileError):
            setup_run.sql(PATH, data, "0" * 64, GIT, "1")
        with self.assertRaises(setup_run.RunFileError):
            setup_run.sql(PATH, data, sha, "xyz", "1")
        with self.assertRaises(setup_run.RunFileError):
            setup_run.sql(PATH, data, sha, GIT, "1; drop table x")
        with self.assertRaises(setup_run.RunFileError):
            setup_run.sql(PATH, GOOD.replace("Main gate", "x'; drop").encode(), sha, GIT, "1")


if __name__ == "__main__":
    unittest.main()
