"""Coalescing background candidate lookup, never called synchronously by IBus.

The schedule callback must dispatch onto the host/UI thread. The lookup process
is intentionally experimental; it is not a production native bridge.
"""
import threading
import time
from .bridge import CoreBridge, BridgeError

def valid_word(word, before, after):
    """The reply must describe the text it was asked about before anything is replaced."""
    if not isinstance(word, dict) or not all(isinstance(word.get(k), str) for k in ("before", "after", "roman")): return False
    roman, tail = word["roman"], word.get("tail")
    return (before.endswith(word["before"]) and after.startswith(word["after"]) and isinstance(word.get("editable"), bool) and
            0 < len(roman) <= 128 and roman.isascii() and roman.isalpha() and type(tail) is int and 0 <= tail <= len(roman))

def valid_stop(stop, purnabiram_space=False):
    marks = [["।", "."], [".", "।"]]
    # The purnabiram brings its no-break space only with "Space before ।" on.
    if purnabiram_space: marks += [["\u00a0।", "."], [".", "\u00a0।"]]
    return isinstance(stop, dict) and stop.get("choices") in marks and isinstance(stop.get("replacesSpace"), bool)

class CandidateWorker:
    def __init__(self, executable, schedule, deliver, timeout=0.25, core_factory=CoreBridge,
                 retry_delay=1.0, clock=time.monotonic, deliver_word=None, deliver_defaults=None):
        self.deliver_word, self.looking = deliver_word, None
        # Whether each mode types Nepali digits before the person chooses; asked from the engine.
        self.deliver_defaults, self.defaults, self.wants_defaults = deliver_defaults, None, False
        self.executable, self.schedule, self.deliver = executable, schedule, deliver
        self.timeout, self.core_factory = timeout, core_factory
        self.retry_delay, self.clock = max(0.0, retry_delay), clock
        self.condition = threading.Condition()
        self.pending = None
        self.closed = False
        self.thread = threading.Thread(target=self._run, daemon=True, name="neptype-candidate-worker")
        self.thread.start()

    def look(self, before, after, token, purnabiram_space=False):
        """Find the finished word around the caret, and what a full stop typed there becomes."""
        with self.condition:
            if not self.closed and self.deliver_word:
                self.looking = (before, after, token, purnabiram_space)
                self.condition.notify()

    def submit(self, text, generation, language="nepali", word=None, nepali_digits=False, before="", purnabiram_space=False):
        """nepali_digits: True or False as saved, or None for the mode's default.
        before: the host's text before the token, so a number after letters stays 0-9.
        purnabiram_space: whether "Space before ।" is on."""
        with self.condition:
            if not self.closed:
                self.pending = (text, generation, language, word, nepali_digits, before, purnabiram_space) # newer text supersedes queued work
                self.condition.notify()

    def request_defaults(self):
        """Start the engine to learn each mode's Nepali digits default."""
        with self.condition:
            if not self.closed and self.deliver_defaults:
                self.wants_defaults = True
                self.condition.notify()

    def _learn_defaults(self, core):
        """Each mode's default, once per engine. Unknown (None) if the engine cannot say."""
        if self.defaults is None:
            defaults = {}
            for language in ("nepali", "english", "allNepali"):
                value = core.request("nepaliDigitsDefault", language=language).get("result")
                if not isinstance(value, bool): return None
                defaults[language] = value
            self.defaults = defaults
            if self.deliver_defaults:
                with self.condition:
                    if self.closed: return self.defaults
                self.schedule(self.deliver_defaults, dict(defaults))
        return self.defaults

    def close(self):
        # No join, process operation, or callback on the caller's event thread.
        with self.condition:
            self.closed = True
            self.pending = self.looking = None
            self.wants_defaults = False
            self.condition.notify()

    def _run(self):
        core = None
        core_language = "nepali"
        retry_at = 0.0
        try:
            while True:
                with self.condition:
                    while self.pending is None and self.looking is None and not self.wants_defaults and not self.closed:
                        self.condition.wait()
                    if self.closed: return
                    if self.pending is None and self.looking is None:
                        self.wants_defaults = False
                        defaults_only = True
                    else: defaults_only = False
                if defaults_only:
                    try:
                        if core is None:
                            if self.clock() < retry_at: continue
                            core = self.core_factory(self.executable, timeout=self.timeout)
                            core_language = "nepali"
                        self._learn_defaults(core)
                    except Exception:
                        if core is not None: core.close(); core = None
                        retry_at = self.clock() + self.retry_delay
                    continue
                with self.condition:
                    looking, job = (None, self.pending) if self.pending else (self.looking, None)
                    if job: self.pending = None
                    else: self.looking = None
                if looking:
                    before, after, token, purnabiram_space = looking
                    spaced = {"purnabiramSpace": True} if purnabiram_space else {}
                    try:
                        if core is None:
                            if self.clock() < retry_at: continue
                            core = self.core_factory(self.executable, timeout=self.timeout)
                            core_language = "nepali"
                        word = core.request("touched_word", before=before, after=after).get("result")
                        if word is not None and not valid_word(word, before, after):
                            raise BridgeError("invalid word response")
                        stop = core.request("full_stop", before=before, **spaced).get("result")
                        if stop is not None and not valid_stop(stop, purnabiram_space):
                            raise BridgeError("invalid full stop response")
                    except Exception:
                        # Typing still works; a letter then starts a new word.
                        if core is not None: core.close(); core = None
                        retry_at = self.clock() + self.retry_delay
                        continue
                    with self.condition:
                        if self.closed: return
                    self.schedule(self.deliver_word, token, before, after, word, stop)
                    continue
                text, generation, language, word, nepali_digits, before, purnabiram_space = job
                spaced = {"purnabiramSpace": True} if purnabiram_space else {}
                composing = text
                try:
                    # Keep input responsive and avoid repeatedly spawning a
                    # broken or unavailable engine on every keystroke. The
                    # Roman token stays available throughout this cooldown.
                    if core is None and self.clock() < retry_at:
                        raise BridgeError("candidate engine cooling down")
                    if language not in ("nepali", "allNepali"):
                        raise BridgeError("invalid candidate language")
                    if core is None:
                        core = self.core_factory(self.executable, timeout=self.timeout)
                        core_language = "nepali"
                    # Each lookup uses the complete local token. It deliberately
                    # does not reuse preceding-word context across host sessions.
                    core.request("cancel")
                    if language != core_language:
                        switched = core.request("set_language", language=language)
                        switched_state = switched.get("state")
                        if (not isinstance(switched_state, dict) or switched_state.get("language") != language or
                                switched_state.get("composing") is not False or switched_state.get("roman") != ""):
                            raise BridgeError("candidate mode switch failed")
                        core_language = language
                    if nepali_digits is None:
                        defaults = self._learn_defaults(core)
                        nepali_digits = bool(defaults and defaults.get(language))
                    if not nepali_digits: response = core.request("append", text=text, **spaced)
                    elif before: response = core.request("append", text=text, nepaliDigits=True, before=before, **spaced)
                    else: response = core.request("append", text=text, nepaliDigits=True, **spaced)
                    state = response.get("state")
                    if word and isinstance(state, dict):
                        state["candidates"] = core.request("continued", word=word[0], spelled=word[1], text=text, **spaced).get("result")
                    if (not isinstance(state, dict) or state.get("roman") != text or
                            state.get("composing") is not True or state.get("language") != language):
                        # A delayed or duplicated reply can have the same session
                        # ID while belonging to an earlier token. Never present
                        # those candidates as suggestions for the current word.
                        raise BridgeError("candidate response does not match token")
                    values = state.get("candidates")
                    # Do not send an unbounded response to the IBus event
                    # thread. Reject the result rather than partially trusting
                    # a malformed or unexpectedly large response.
                    if (not response.get("accepted") or not isinstance(values, list) or
                            len(values) > 256 or not all(isinstance(v, str) for v in values)):
                        raise BridgeError("invalid candidate response")
                    if nepali_digits:
                        composing = state.get("composingText", text)
                        if not isinstance(composing, str) or len(composing) > 256 or (composing != text and composing not in values):
                            raise BridgeError("invalid composing text")
                    error = False
                    retry_at = 0.0
                except Exception:
                    values, error = [], True
                    if core is not None:
                        core.close(); core = None
                    # An already-active cooldown must not extend on each key.
                    if self.clock() >= retry_at:
                        retry_at = self.clock() + self.retry_delay
                with self.condition:
                    if self.closed: return
                if composing != text and not error:
                    self.schedule(self.deliver, generation, text, values, error, composing)
                else:
                    self.schedule(self.deliver, generation, text, values, error)
        finally:
            if core is not None: core.close()
