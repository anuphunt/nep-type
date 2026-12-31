"""The "Nepali digits (१२३)" setting: saved choice, mode defaults, IBus toggle and typing."""
import json
import os
import queue
import sys
import tempfile
import time
import types
import unittest
from pathlib import Path
from unittest.mock import patch

from neptype_ibus import settings
from neptype_ibus.bridge import CoreBridge
from neptype_ibus.policy import CompositionPolicy, TAB
from neptype_ibus.worker import CandidateWorker

ESCAPE = 0xff1b
DEFAULTS = {"nepali": False, "english": False, "allNepali": True}


class SettingsFileTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory(); self.addCleanup(self.folder.cleanup)
        self.path = Path(self.folder.name) / "neptype" / "settings.json"

    def test_round_trip_keeps_other_settings(self):
        self.assertEqual(settings.load_nepali_digits(self.path), {})
        self.path.parent.mkdir(parents=True); self.path.write_text('{"other": 1}')
        self.assertEqual(settings.load_nepali_digits(self.path), {})  # absent keys: mode defaults
        self.assertTrue(settings.save_nepali_digits("nepali", True, self.path))
        self.assertEqual(settings.load_nepali_digits(self.path), {"nepali": True})
        self.assertTrue(settings.save_nepali_digits("allNepali", False, self.path))
        self.assertEqual(settings.load_nepali_digits(self.path), {"nepali": True, "allNepali": False})
        self.assertEqual(json.loads(self.path.read_text()), {"other": 1, "nepaliDigits": False, "nepaliDigitsMixed": True})
        self.path.write_text('{"nepaliDigits": true}')  # saved by an earlier version
        self.assertEqual(settings.load_nepali_digits(self.path), {"allNepali": True})

    def test_space_before_purnabiram_is_off_until_turned_on(self):
        self.assertIs(settings.load_purnabiram_space(self.path), False)
        self.assertTrue(settings.save_nepali_digits("allNepali", True, self.path))
        self.assertIs(settings.load_purnabiram_space(self.path), False)
        self.assertTrue(settings.save_purnabiram_space(True, self.path))
        self.assertIs(settings.load_purnabiram_space(self.path), True)
        self.assertEqual(json.loads(self.path.read_text()), {"nepaliDigits": True, "purnabiramSpace": True})
        self.assertTrue(settings.save_purnabiram_space(False, self.path))
        self.assertIs(settings.load_purnabiram_space(self.path), False)
        self.path.write_text('{"purnabiramSpace": "yes"}')
        self.assertIs(settings.load_purnabiram_space(self.path), False)

    def test_unreadable_or_odd_values_mean_not_chosen(self):
        self.path.parent.mkdir(parents=True)
        for text in ("not json", "[]", '{"nepaliDigits": "yes"}', '{"nepaliDigits": 1}'):
            self.path.write_text(text)
            self.assertEqual(settings.load_nepali_digits(self.path), {})

    def test_config_location(self):
        self.assertEqual(settings.config_path({"XDG_CONFIG_HOME": self.folder.name}),
                         Path(self.folder.name) / "neptype" / "settings.json")
        # A relative XDG_CONFIG_HOME is ignored, as the XDG spec says.
        self.assertEqual(settings.config_path({"XDG_CONFIG_HOME": "relative"}),
                         Path.home() / ".config" / "neptype" / "settings.json")
        self.assertEqual(settings.config_path({}), Path.home() / ".config" / "neptype" / "settings.json")

    def test_effective_value(self):
        self.assertTrue(settings.effective_nepali_digits(None, True))
        self.assertFalse(settings.effective_nepali_digits(None, False))
        self.assertFalse(settings.effective_nepali_digits(False, True))
        self.assertTrue(settings.effective_nepali_digits(True, False))


def fake_ibus():
    class FakeEngine:
        def __init__(self, *a, **kw): self.events = []
        def register_properties(self, props): self.events.append(("register", [(p.key, p.state) for p in props.items]))
        def update_property(self, prop): self.events.append(("update", prop.key, prop.state))
        def commit_text(self, text): self.events.append(("commit", text))
        def update_preedit_text(self, text, cursor, visible): self.events.append(("preedit", text, visible))
        def hide_lookup_table(self): pass
        def update_lookup_table(self, table, visible): self.events.append(("lookup", table))
    class FakeProp:
        @staticmethod
        def new(key, kind, label, icon, tooltip, sensitive, visible, state, children):
            return types.SimpleNamespace(key=key, kind=kind, label=label, tooltip=tooltip, state=state, sensitive=sensitive)
    class FakeList:
        def __init__(self): self.items = []
        @staticmethod
        def new(): return FakeList()
        def append(self, value): self.items.append(value)
    class FakeTable:
        def __init__(self): self.candidates, self.labels = [], []
        @staticmethod
        def new(*args): return FakeTable()
        def append_candidate(self, text): self.candidates.append(text)
        def append_label(self, text): self.labels.append(text)
    ibus = types.SimpleNamespace(Engine=FakeEngine, Text=types.SimpleNamespace(new_from_string=lambda x: x),
        Property=FakeProp, PropList=FakeList, LookupTable=FakeTable,
        PropType=types.SimpleNamespace(NORMAL=0, TOGGLE=1), PropState=types.SimpleNamespace(UNCHECKED=0, CHECKED=1))
    repository = types.ModuleType("gi.repository"); repository.IBus = ibus
    repository.GObject = types.SimpleNamespace(type_register=lambda _: None)
    repository.GLib = types.SimpleNamespace(idle_add=lambda fn, *a: fn(*a))
    gi = types.ModuleType("gi"); gi.repository = repository
    return gi, repository


class RecordingWorker:
    def __init__(self): self.jobs = []
    def submit(self, raw, generation, language="nepali", word=None, nepali_digits=False, before=""):
        self.jobs.append((raw, generation, language, nepali_digits))
        self.before = before
    def close(self): pass


class EnginePropertyTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory(); self.addCleanup(self.folder.cleanup)
        self.config = Path(self.folder.name) / "neptype" / "settings.json"
        gi, repository = fake_ibus()
        modules = patch.dict(sys.modules, {"gi": gi, "gi.repository": repository})
        environ = patch.dict(os.environ, {"XDG_CONFIG_HOME": self.folder.name})
        modules.start(); environ.start()
        self.addCleanup(modules.stop); self.addCleanup(environ.stop)
        sys.modules.pop("neptype_ibus.engine", None)
        from neptype_ibus.engine import NepTypeEngine, DIGITS_PROPERTY
        self.Engine, self.key = NepTypeEngine, DIGITS_PROPERTY

    def digits_state(self, engine): return engine._digits_property().state

    def test_default_follows_mode_and_cycling_saves_nothing(self):
        e = self.Engine(); e.do_enable()
        keys = [key for key, _ in e.events[-1][1]]
        self.assertEqual(keys, ["neptype-language", self.key, "neptype-purnabiram-space"])
        self.assertEqual(e._digits_property().label, "Nepali digits (१२३)")
        self.assertEqual(e._digits_property().kind, 1)  # a toggle
        e._defaults_ready(dict(DEFAULTS))  # as the engine reports them
        self.assertEqual(self.digits_state(e), 0)  # Nepali + EN: off
        self.assertTrue(e._digits_property().sensitive)  # but it can be turned on
        self.assertIn("in Nepali + EN and All Nepali", e._digits_property().tooltip)
        e.do_property_activate("neptype-language", 0)  # English
        self.assertEqual(self.digits_state(e), 0)
        self.assertFalse(e._digits_property().sensitive)
        e.do_property_activate("neptype-language", 0)  # All Nepali
        self.assertEqual(e.language, "allNepali")
        self.assertEqual(self.digits_state(e), 1)
        self.assertTrue(e._digits_property().sensitive)
        self.assertIn(("update", self.key, 1), e.events)
        e.do_property_activate("neptype-language", 0)  # back to Nepali + EN
        self.assertEqual(self.digits_state(e), 0)
        self.assertEqual(e.saved_digits, {})
        self.assertFalse(self.config.exists())

    def test_each_mode_keeps_its_own_choice_across_a_restart(self):
        e = self.Engine(); e._defaults_ready(dict(DEFAULTS))
        e.language = "english"
        e.do_property_activate(self.key, 1)  # the dimmed switch changes nothing
        self.assertEqual((self.digits_state(e), e.saved_digits), (0, {}))
        self.assertFalse(self.config.exists())
        e.language = "nepali"
        e.do_property_activate(self.key, 1)
        self.assertEqual(self.digits_state(e), 1)
        self.assertEqual(json.loads(self.config.read_text()), {"nepaliDigitsMixed": True})
        e.language = "allNepali"
        self.assertEqual(self.digits_state(e), 1)  # its default
        e.do_property_activate(self.key, 0)
        self.assertEqual(self.digits_state(e), 0)
        restarted = self.Engine(); restarted._defaults_ready(dict(DEFAULTS))
        self.assertEqual(self.digits_state(restarted), 1)  # Nepali + EN
        restarted.language = "allNepali"
        self.assertEqual(self.digits_state(restarted), 0)

    def test_the_composition_gets_the_new_modes_choice(self):
        e = self.Engine(); worker = RecordingWorker()
        e.saved_digits = {"nepali": True, "allNepali": False}
        e.policy = CompositionPolicy(worker, e); e.policy.nepali_digits = True
        shown = []
        for _ in range(3):
            e.do_property_activate("neptype-language", 0)
            shown.append((e.language, e.policy.nepali_digits))
        self.assertEqual(shown, [("english", None), ("allNepali", False), ("nepali", True)])

    def test_a_choice_saved_elsewhere_applies_on_focus(self):
        e = self.Engine(); e._defaults_ready(dict(DEFAULTS)); e.language = "allNepali"
        self.assertEqual(self.digits_state(e), 1)
        from neptype_ibus import settings
        settings.save_nepali_digits("allNepali", False)  # as the typing pad would
        e.do_focus_in()
        self.assertEqual(e.saved_digits, {"allNepali": False})
        self.assertEqual(self.digits_state(e), 0)

    def test_space_before_purnabiram_switch_works_in_every_mode_and_is_shared(self):
        key = "neptype-purnabiram-space"
        e = self.Engine(); worker = RecordingWorker(); e.policy = CompositionPolicy(worker, e)
        self.assertEqual((e._purnabiram_property().label, e._purnabiram_property().state), ("Space before ।", 0))
        for language in ("nepali", "english", "allNepali"):
            e.language = language
            self.assertTrue(e._purnabiram_property().sensitive)
        e.do_property_activate(key, 1)
        self.assertIn(("update", key, 1), e.events)
        self.assertTrue(e.policy.purnabiram_space)
        self.assertEqual(json.loads(self.config.read_text()), {"purnabiramSpace": True})
        self.assertEqual(self.Engine()._purnabiram_property().state, 1)  # after a restart
        from neptype_ibus import settings
        settings.save_purnabiram_space(False)  # as the typing pad would
        e.do_focus_in()
        self.assertEqual(e._purnabiram_property().state, 0)
        self.assertFalse(e._ensure_policy().purnabiram_space)
        # The two marks are shown without the space.
        e.lookup(["\u00a0।", "."], 0)
        table = [event[1] for event in e.events if event[0] == "lookup"][-1]
        self.assertEqual((table.candidates, table.labels), (["।", "."], ["Choice", "Choice"]))

    def test_switch_reaches_the_token_being_typed_without_committing(self):
        e = self.Engine(); worker = RecordingWorker(); e.language = "allNepali"
        e.policy = CompositionPolicy(worker, e)
        self.assertTrue(e.do_process_key_event(ord("1"), 0, 0))
        self.assertEqual(worker.jobs[-1][3], False)
        e.do_property_activate(self.key, 1)
        self.assertEqual(worker.jobs[-1][:1] + worker.jobs[-1][3:], ("1", True))
        self.assertEqual(e.policy.raw, "1")
        self.assertFalse(any(event[0] == "commit" for event in e.events))

    def test_lookup_keeps_typed_digits_as_original(self):
        e = self.Engine(); worker = RecordingWorker()
        e.policy = CompositionPolicy(worker, e); e.policy.nepali_digits = True
        for key in "123": e.do_process_key_event(ord(key), 0, 0)
        raw, generation, _, _ = worker.jobs[-1]
        e.policy.candidates_ready(generation, raw, ["१२३", "123"], False, "१२३")
        self.assertIn(("preedit", "१२३", True), e.events)
        table = [event[1] for event in e.events if event[0] == "lookup"][-1]
        self.assertEqual((table.candidates, table.labels), (["123", "१२३"], ["Original", "Choice"]))
        self.assertFalse(e.do_process_key_event(32, 0, 0))
        self.assertIn(("commit", "१२३"), e.events)


class Host:
    def __init__(self): self.committed = ""; self.display = ""
    def preedit(self, text, visible, cursor=None): self.display = text if visible else ""
    def commit(self, text): self.committed += text
    def lookup(self, options, selection): self.candidates = (list(options), selection)


class PolicyTests(unittest.TestCase):
    def setUp(self):
        self.host, self.worker = Host(), RecordingWorker()
        self.p = CompositionPolicy(self.worker, self.host)

    def type(self, text):
        for char in text: self.assertTrue(self.p.process(ord(char), 0))

    def deliver(self, values, composing=None):
        raw, generation, _, _ = self.worker.jobs[-1]
        self.p.candidates_ready(generation, raw, values, False, composing)

    def test_number_after_letters_sends_the_text_before_it(self):
        self.p.nepali_digits = True
        self.p.look("covid", "")
        self.type("19")
        self.assertEqual(self.worker.before, "covid")

    def test_number_sees_its_whole_line_for_inline_code(self):
        # A code span that opened more than 64 characters back still reaches the engine.
        self.p.nepali_digits = True
        line = "`" + "a" * 80 + " "
        self.p.look("first line\n" + line, "")
        self.type("12")
        self.assertEqual(self.worker.before, "first line\n" + line)

    def test_number_on_a_line_that_starts_out_of_reach_stays_as_typed(self):
        # The start of the line is too far back to know whether it is code, so no Nepali digits.
        self.p.nepali_digits = True
        self.p.look("x" * 2000 + " ", "")
        self.type("12")
        self.assertEqual(self.worker.jobs[-1], ("12", 2, "nepali", False))

    def test_number_shows_nepali_digits_when_on(self):
        self.p.nepali_digits = True
        self.type("123")
        self.assertEqual(self.worker.jobs[-1], ("123", 3, "nepali", True))
        self.deliver(["१२३", "123"], "१२३")
        self.assertEqual(self.host.display, "१२३")
        self.assertEqual(self.host.candidates, (["123", "१२३"], 1))  # Original keeps 123
        self.assertFalse(self.p.process(32, 0))
        self.assertEqual(self.host.committed, "१२३")

    def test_typed_digits_stay_a_choice(self):
        self.p.nepali_digits = True
        self.type("123"); self.deliver(["१२३", "123"], "१२३")
        self.assertTrue(self.p.process(TAB, 0))
        self.assertEqual(self.p.options[self.p.selection], "123")
        self.assertFalse(self.p.process(32, 0))
        self.assertEqual(self.host.committed, "123")
        self.type("45"); self.deliver(["४५", "45"], "४५")
        self.assertTrue(self.p.process(ESCAPE, 0))  # Escape gives back the typed keys
        self.assertEqual(self.host.committed, "12345")

    def test_off_or_unchosen(self):
        self.type("12")
        self.assertEqual(self.worker.jobs[-1][3], False)
        self.deliver(["12"])
        self.assertEqual(self.host.display, "12")
        self.p.set_nepali_digits(None)  # mode default: the worker asks the engine
        self.assertEqual(self.worker.jobs[-1][3], None)
        with self.assertRaises(ValueError): self.p.set_nepali_digits("yes")

    def test_untrusted_composing_text_is_ignored(self):
        self.p.nepali_digits = True
        self.type("12"); self.deliver(["१२", "12"], "१\n२")
        self.assertEqual((self.host.display, self.p.selection), ("12", 0))
        self.type("3"); self.deliver(["१२३"], "९९९")  # not among the choices
        self.assertEqual((self.host.display, self.p.selection), ("123", 0))

    def test_letter_after_digits_goes_back_to_typed_text(self):
        self.p.nepali_digits = True
        self.type("5"); self.deliver(["५", "5"], "५")
        self.type("k")
        self.assertEqual(self.host.display, "5k")
        self.deliver(["5k"])
        self.assertEqual(self.host.display, "5k")


class FakeCore:
    """Stands in for neptype-conformance; records requests."""
    requests = []
    def __init__(self, executable, timeout): pass
    def request(self, op, **args):
        FakeCore.requests.append((op, args))
        if op == "nepaliDigitsDefault": return {"result": DEFAULTS[args["language"]]}
        if op == "set_language": return {"state": {"language": args["language"], "composing": False, "roman": ""}}
        if op != "append": return {}
        text, on = args["text"], args.get("nepaliDigits", False)
        nepali = "".join(chr(0x966 + int(c)) if c.isdigit() else c for c in text) if on else text
        candidates = [nepali, text] if nepali != text else [text]
        return {"accepted": True, "state": {"roman": text, "composing": True, "language": FakeCore.language,
                                            "candidates": candidates, "composingText": nepali}}
    def close(self): pass


class WorkerTests(unittest.TestCase):
    def run_job(self, language, nepali_digits):
        FakeCore.requests, FakeCore.language = [], language
        delivered, defaults = queue.Queue(), []
        worker = CandidateWorker("unused", lambda fn, *a: fn(*a), lambda *a: delivered.put(a),
                                 core_factory=FakeCore, deliver_defaults=defaults.append)
        try:
            worker.submit("12", 1, language, None, nepali_digits)
            return delivered.get(timeout=2), defaults
        finally: worker.close()

    def test_unchosen_uses_the_engine_default_for_the_mode(self):
        result, defaults = self.run_job("allNepali", None)
        self.assertEqual(result, (1, "12", ["१२", "12"], False, "१२"))
        self.assertEqual(defaults, [DEFAULTS])
        self.assertIn(("append", {"text": "12", "nepaliDigits": True}), FakeCore.requests)
        result, _ = self.run_job("nepali", None)
        self.assertEqual(result, (1, "12", ["12"], False))
        self.assertIn(("append", {"text": "12"}), FakeCore.requests)

    def test_saved_choice_wins(self):
        result, _ = self.run_job("nepali", True)
        self.assertEqual(result[4], "१२")
        result, _ = self.run_job("allNepali", False)
        self.assertEqual(result, (1, "12", ["12"], False))
        self.assertNotIn("nepaliDigitsDefault", [op for op, _ in FakeCore.requests])

    def test_defaults_can_be_asked_before_typing(self):
        FakeCore.requests = []
        defaults = queue.Queue()
        worker = CandidateWorker("unused", lambda fn, *a: fn(*a), lambda *a: None,
                                 core_factory=FakeCore, deliver_defaults=defaults.put)
        try:
            worker.request_defaults()
            self.assertEqual(defaults.get(timeout=2), DEFAULTS)
        finally: worker.close()


@unittest.skipUnless(os.environ.get("NEPTYPE_TEST_CORE"), "No core binary provided")
class LiveCoreTests(unittest.TestCase):
    def setUp(self):
        self.core = CoreBridge(os.environ["NEPTYPE_TEST_CORE"], timeout=2)
        self.addCleanup(self.core.close)

    def append(self, text, nepali_digits=True, language="allNepali"):
        self.core.request("cancel")
        self.core.request("set_language", language=language)
        return self.core.request("append", text=text, nepaliDigits=nepali_digits)["state"]

    def test_numbers_show_nepali_digits_and_keep_the_typed_ones(self):
        # A number right after letters (covid|19) keeps 0-9.
        self.core.request("cancel"); self.core.request("set_language", language="allNepali")
        state = self.core.request("append", text="19", nepaliDigits=True, before="covid")["state"]
        self.assertEqual(state["composingText"], "19")
        self.core.request("cancel")
        state = self.core.request("append", text="19", nepaliDigits=True, before="covid ")["state"]
        self.assertEqual(state["composingText"], "१९")
        # A code span opened more than 64 characters back on the line keeps 0-9.
        self.core.request("cancel")
        state = self.core.request("append", text="19", nepaliDigits=True, before="`" + "a" * 80 + " ")["state"]
        self.assertEqual(state["composingText"], "19")
        for language in ("nepali", "allNepali"):
            state = self.append("3", language=language)
            self.assertEqual((state["roman"], state["composingText"], state["candidates"]), ("3", "३", ["३", "3"]))
        for typed, shown in (("3.5", "३.५"), ("10:30", "१०:३०"), ("2083/08/29", "२०८३/०८/२९"), ("50%", "५०%"), ("$50", "$५०"), ("5?", "५?")):
            state = self.append(typed)
            self.assertEqual((state["roman"], state["composingText"], state["candidates"]), (typed, shown, [shown, typed]))

    def test_tokens_that_stay_as_typed(self):
        for typed in ("5kg", "4G", "2nd", "covid19", "3.5kg", "10:30pm", "ram123@gmail.com", "123ram@gmail.com", "1_000"):
            state = self.append(typed)
            self.assertEqual((state["roman"], state["composingText"]), (typed, typed))
            self.assertNotIn("५", "".join(state["candidates"]))
        state = self.append("123", nepali_digits=False)
        self.assertEqual((state["composingText"], state["candidates"]), ("123", ["123"]))

    def test_mode_defaults(self):
        values = {language: self.core.request("nepaliDigitsDefault", language=language)["result"]
                  for language in ("nepali", "english", "allNepali")}
        self.assertEqual(values, DEFAULTS)
        self.core.request("cancel")
        self.core.request("set_language", language="english")
        self.assertFalse(self.core.request("append", text="3", nepaliDigits=True)["accepted"])

    def test_typing_a_number_in_all_nepali_through_the_worker(self):
        pending, host = queue.Queue(), Host()
        p = CompositionPolicy(None, host, language="allNepali")
        p.nepali_digits = None  # not chosen: All Nepali's default (on)
        worker = CandidateWorker(os.environ["NEPTYPE_TEST_CORE"], lambda fn, *a: pending.put((fn, a)), p.candidates_ready, timeout=2)
        p.worker, p.disabled = worker, False
        try:
            for key in "2083": self.assertTrue(p.process(ord(key), 0))
            deadline = time.monotonic() + 4
            while host.display != "२०८३" and time.monotonic() < deadline:
                fn, args = pending.get(timeout=4); fn(*args)
            self.assertEqual(host.display, "२०८३")
            self.assertEqual(p.options, ["2083", "२०८३"])
            self.assertFalse(p.process(32, 0))
            self.assertEqual(host.committed, "२०८३")
        finally: p.close()


if __name__ == "__main__":
    unittest.main()
