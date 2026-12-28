"""Nonblocking local preedit policy with asynchronous, optional candidates.

Roman text remains the default. Candidate responses are never applied across
input generations, boundaries, focus changes or secure-field transitions.
"""
import unicodedata

BACKSPACE, RETURN, ESCAPE, TAB, ISO_LEFT_TAB = 0xff08, 0xff0d, 0xff1b, 0xff09, 0xfe20
RELEASE_MASK, SHIFT_MASK, CONTROL_MASK, ALT_MASK, SUPER_MASK = 1 << 30, 1 << 0, 1 << 2, 1 << 3, 1 << 26
# How far back a number looks for the start of its line, to see whether it is inside code.
NUMBER_CONTEXT = 1024

def literal_purpose(purpose, input_purpose):
    """Pass through host-declared protected and structured input fields.

    Enum members vary by IBus version; unavailable members are ignored.
    The host can misreport purpose, so this is not a security guarantee.
    """
    if purpose is None:
        return True
    names = ("PASSWORD", "PIN", "URL", "EMAIL", "PHONE", "DIGITS", "NUMBER",
             "TERMINAL", "DATE", "TIME", "DATETIME")
    return any(purpose == value for name in names
               if (value := getattr(input_purpose, name, None)) is not None)

def safe_candidate(value):
    # Treat engine data as untrusted, and never allow a suggestion to inject
    # additional lines, host controls or excessive text into the composition.
    # The one space allowed is the no-break space right before a purnabiram.
    return isinstance(value, str) and 0 < len(value) <= 256 and not any(
        # A candidate must remain one token; even non-breaking spaces can
        # otherwise insert extra words or alter the host's surrounding text.
        unicodedata.category(c) in ("Cc", "Cs", "Zs", "Zl", "Zp") or
        (unicodedata.category(c) == "Cf" and c not in ("\u200c", "\u200d"))
        for c in value.replace("\u00a0।", "।")
    )

def as_typed(value):
    """value with the full stop that was typed where the engine wrote a purnabiram."""
    return value.replace("\u00a0।", "।").replace("।", ".")

class CompositionPolicy:
    def __init__(self, worker, host, language="nepali"):
        if language not in ("nepali", "english", "allNepali"):
            raise ValueError("invalid language")
        self.worker, self.host = worker, host
        self.language = language
        self.raw = ""
        self.options = []
        self.selection = 0
        self.generation = 0
        self.disabled = worker is None
        self.secure = False
        self.closed = False
        self.code_before_token = False
        self.tail = 0         # letters of raw after the caret
        self.word = None      # (word, its Roman) when a finished word was taken up again
        self.follows = False  # more text on the line after that word
        self.default = 0      # the choice Space uses without Tab
        self.keep_typed = False  # the typed letters were picked and punctuation followed
        self.touched = None   # the finished word at the caret, as last reported
        self.looking = 0
        self.stop = None      # what a full stop typed at the caret is written as, as last reported
        self.around = None    # the text last looked up, while the caret is still there
        self.purnabiram_space = False  # "Space before ।"
        self.marks = []       # । and . while both are offered for the full stop just written
        self.mark = 0         # the one in the text
        self.mark_typed = ""  # the full stop as typed, with the space the mark replaced
        self.mark_seen = False  # the host has reported the mark right before the caret
        # Nepali digits: the saved choice (True/False), or None for the mode's
        # default, which the worker asks the engine for.
        self.nepali_digits = False
        self.composing = None  # the token as the engine shows it (१२३ for 123), when it differs
        self.before = ""       # the host's text right before the caret, as last reported
        # The text before the caret back to the start of its line, up to NUMBER_CONTEXT
        # characters, or None when the line starts further back than that.
        self.number_before = ""
        self.token_before = "" # number_before when the token being typed started (covid|19 stays 0-9)

    def look(self, before, after):
        """The host reported its text around the caret. Find the word there in the
        background, so a letter typed against it can correct the whole word."""
        self.looking += 1
        self.touched = self.stop = self.around = None
        self.before = before[-64:] if before else ""
        # Inline code is decided by the backticks on the caret's line, so a number needs the
        # whole line. A line that starts out of reach could be inside code: it stays 0-9.
        window = before[-NUMBER_CONTEXT:] if before else ""
        self.number_before = window if len(before or "") <= NUMBER_CONTEXT or "\n" in window or "\r" in window else None
        if self.marks:
            if before.endswith(self.marks[self.mark]): self.mark_seen = True
            elif self.mark_seen: self._close_marks()  # the caret or the text moved away
        if self.raw or self.disabled or self.secure or self.closed or self.language == "english" or not before:
            return
        self.around = (before[-64:], after[:64])
        self._look_around()

    def _look_around(self):
        lookup = getattr(self.worker, "look", None)
        if lookup: lookup(*self.around, self.looking, **self._spaced())

    def _spaced(self):
        return {"purnabiram_space": True} if self.purnabiram_space else {}

    def word_ready(self, token, before, after, word, stop=None):
        if token != self.looking or self.raw or self.closed or self.secure: return
        self.stop = stop
        if not word: return
        rest = after[len(word["after"]):]
        self.touched = dict(word, follows=bool(rest) and rest[0] not in "\r\n")

    def _take(self, touched, letter):
        """Move the finished word at the caret into the composition, with the new letter."""
        take = getattr(self.host, "take_word", None)
        if not take or not take(len(touched["before"]), len(touched["after"])): return False
        roman, self.tail = touched["roman"], touched["tail"]
        at = len(roman) - self.tail
        self.raw = roman[:at] + letter + roman[at:]
        word = touched["before"] + touched["after"]
        self.word = None if word == roman else (word, roman)
        self.follows = touched["follows"]
        return True

    def _write_mark(self, old, text):
        """Write text over old, which is right before the caret."""
        write = getattr(self.host, "replace_before", None)
        return bool(write and write(len(old), text))

    def _show_marks(self):
        self.mark_seen = False  # until the host reports the new mark
        lookup = getattr(self.host, "lookup", None)
        if lookup: lookup(self.marks, self.mark)

    def _close_marks(self):
        self.marks = []
        lookup = getattr(self.host, "lookup", None)
        if lookup: lookup([], 0)

    def _key_after_mark(self, keyval, state):
        """The key after a full stop while । and . are shown. Tab swaps them. Any other
        key closes them and, except Escape, then does what it always does."""
        marks, mark, seen = self.marks, self.marks[self.mark], self.mark_seen
        self._close_marks()
        if state & (CONTROL_MASK | ALT_MASK | SUPER_MASK): return False
        if keyval in (TAB, ISO_LEFT_TAB) and seen:
            if self._write_mark(mark, marks[1 - self.mark]):
                self.marks, self.mark = marks, 1 - self.mark
                self._show_marks()
            return True
        # More than one full stop is an ellipsis. Put back what was typed.
        if keyval == ord(".") and mark != "." and seen: self._write_mark(mark, self.mark_typed)
        return keyval == ESCAPE

    def _clear(self):
        self.raw, self.tail, self.word, self.follows = "", 0, None, False

    def _show(self):
        # Keep the original keys in the host-owned preedit even when the
        # lookup panel highlights a candidate. If the host commits preedit on
        # focus loss, it receives the user's keys rather than a preview.
        # A number typed with Nepali digits on shows its Nepali digits; the typed
        # 0-9 stay available as the original choice.
        if self.tail: self.host.preedit(self.raw, True, len(self.raw) - self.tail)
        else: self.host.preedit(self.composing or self.raw, bool(self.raw))
        lookup = getattr(self.host, "lookup", None)
        if lookup:
            lookup(self.options if self.raw and len(self.options) > 1 else [], self.selection)

    def _invalidate(self):
        self.generation += 1
        self.options = [self.raw] if self.raw else []
        self.selection = self.default = 0
        self.composing = None
        self.keep_typed = False

    def _queue(self):
        self._invalidate()
        # Treat an open backtick span as literal. Any backtick in the current
        # token also suppresses suggestions, even when it closes the span.
        if self.raw and not self.code_before_token and "`" not in self.raw:
            if self.nepali_digits is not False and self.token_before is not None:
                self.worker.submit(self.raw, self.generation, self.language, self.word, self.nepali_digits, self.token_before, **self._spaced())
            elif self.word: self.worker.submit(self.raw, self.generation, self.language, self.word, **self._spaced())
            else: self.worker.submit(self.raw, self.generation, self.language, **self._spaced())

    def _keep_pick(self, mark):
        """The choices once mark is typed, until the engine's arrive: a picked word keeps its
        place, and so do typed letters picked as they are."""
        picked = self.options[self.selection] if self.selection != self.default else None
        if picked is None and not self.keep_typed: return None
        return picked + mark if picked and picked != self.raw else ""

    def candidates_ready(self, generation, raw, values, error, composing=None):
        # Called only on the IBus thread by the supplied scheduler.
        if self.closed or self.secure or self.code_before_token or "`" in raw or generation != self.generation or raw != self.raw or not raw:
            return
        # A word picked before its punctuation was typed (see _keep_pick).
        pick = self.options[self.selection] if self.selection != self.default else None
        if error and not pick:
            # Keep the marked original under user control and stop waiting for
            # candidates. A key or focus transition can still commit it.
            self._invalidate()
            self._show()
            return
        keep_typed = self.keep_typed
        options = [raw] + list(dict.fromkeys(v for v in values if safe_candidate(v) and v != raw))
        if pick:
            # The engine may end it with । instead of the full stop typed. It may also stand
            # past the choices shown: a full stop adds one.
            pick = next((v for v in options if as_typed(v) == as_typed(pick)), pick)
            if pick not in options[:9]: options[8:] = [pick]
        self.options = options[:9]
        # A corrected Nepali word stays Nepali unless another choice is made.
        self.selection = self.default = 1 if self.word and len(self.options) > 1 else 0
        if not self.tail and composing != raw and safe_candidate(composing) and composing in self.options:
            # A number with Nepali digits is written as shown unless another choice is made.
            self.composing = composing
            self.selection = self.default = self.options.index(composing)
        if raw == "." and values and values[0] == "।":
            # A full stop on its own is written as the purnabiram unless the full stop is chosen.
            self.options = ["।", "."]
        if pick: self.selection = self.options.index(pick)
        elif keep_typed: self.selection, self.keep_typed = 0, True
        self._show()

    def flush_original(self, restore=False):
        # What the person sees is given back: the typed keys, or a number in the
        # Nepali digits it is shown with. Escape (restore) gives back the typed keys.
        original = self.raw if restore else (self.composing or self.raw)
        self._clear()
        self.code_before_token = False
        self._invalidate()
        if original:
            self.host.commit(original)
            self._show()

    def close(self):
        if self.closed: return
        self.flush_original()
        self.closed = True
        if self.worker: self.worker.close()

    def abandon_unverified_owner(self):
        """Stop without editing a host whose focus/range ownership is unknown.

        IBus can deliver focus-in before an earlier focus-out. The old preedit
        may be lost or remain host-managed, but must not be committed to a
        different client. Never emit the original to logs or another host.
        """
        if self.closed: return
        self.closed = True
        self._clear()
        self.touched = self.stop = self.around = None
        self.marks = []
        self.code_before_token = False
        self._invalidate()
        if self.worker: self.worker.close()

    def set_secure(self, secure):
        self.secure = secure
        if secure:
            # The content-purpose notification might arrive after focus has
            # changed, so even a "restore original" commit could leak data.
            self.abandon_unverified_owner()

    def set_nepali_digits(self, value):
        """The setting changed: True, False, or None for the mode's default.
        A token being typed is looked up again; nothing is committed."""
        if value not in (True, False, None):
            raise ValueError("invalid Nepali digits setting")
        if self.closed or self.nepali_digits is value:
            return
        self.nepali_digits = value
        if self.raw and not self.disabled:
            self._queue(); self._show()

    def set_purnabiram_space(self, on):
        """"Space before ।" changed: what the engine said for the old choice no longer
        counts, so it is asked again. Nothing in the text changes."""
        if self.closed or self.purnabiram_space == on: return
        self.purnabiram_space = on
        self.looking += 1
        self.stop = None
        if self.marks: self._close_marks()
        if self.disabled or self.secure or self.language == "english": return
        if self.raw: self._queue(); self._show()
        elif self.around: self._look_around()

    def set_language(self, language):
        if language not in ("nepali", "english", "allNepali"):
            raise ValueError("invalid language")
        if self.closed or self.language == language:
            return
        # Before switching, give back exactly the original marked keys; an
        # already-selected preview must never be committed by the switch.
        self.flush_original()
        if self.marks: self._close_marks()
        self.stop = None
        self.language = language

    def process(self, keyval, state):
        if state & RELEASE_MASK or self.disabled or self.secure or self.closed or self.language == "english": return False
        touched, stop = self.touched, self.stop
        if not 0xffe1 <= keyval <= 0xffee:
            # Any key can change the text or move the caret. Only a new report counts then.
            self.touched = self.stop = self.around = None
            self.looking += 1
            if self.marks and self._key_after_mark(keyval, state): return True
        if state & (CONTROL_MASK | ALT_MASK | SUPER_MASK):
            self.flush_original(); return False
        if keyval == ESCAPE and self.raw:
            self.flush_original(restore=True); return True
        if keyval in (TAB, ISO_LEFT_TAB) and self.raw:
            if len(self.options) > 1:
                backwards = keyval == ISO_LEFT_TAB or bool(state & SHIFT_MASK)
                self.selection = (self.selection + (-1 if backwards else 1)) % len(self.options)
                self._show(); return True
            # Let focus traversal proceed only after preserving the marked text.
            self.flush_original()
            return False
        if keyval == BACKSPACE and self.raw:
            # Undo a preview first without deleting a character from the
            # original; a second Backspace edits the Roman token normally.
            if self.selection != self.default:
                self.selection = self.default
                self._show(); return True
            at = len(self.raw) - self.tail
            if at == 0: return True  # the caret is at the start of the word
            self.raw = self.raw[:at - 1] + self.raw[at:]
            self._queue(); self._show(); return True
        if keyval == ord(".") and stop and not self.raw and not self.code_before_token:
            # The space as the host has it: a no-break space in web editors.
            space = (self.before[-1:] or " ") if stop["replacesSpace"] else ""
            if self._write_mark(space, stop["choices"][0]):
                self.marks, self.mark, self.mark_typed = list(stop["choices"]), 0, space + "."
                self._show_marks(); return True
        letter = 33 <= keyval <= 126 and chr(keyval).isalpha()
        if letter and not self.raw and touched:
            # Inside an email, a link or code the letter goes in as typed.
            if not touched["editable"]: return False
            if touched["before"] and self._take(touched, chr(keyval)):
                self._queue(); self._show(); return True
        if 33 <= keyval <= 126 and (letter or not self.tail):
            if len(self.raw) >= 256:
                self.flush_original(); return False
            at = len(self.raw) - self.tail
            if not self.raw: self.token_before = self.number_before
            kept = self._keep_pick(chr(keyval)) if chr(keyval) in ".,?!;:)" and not self.tail else None
            self.raw = self.raw[:at] + chr(keyval) + self.raw[at:]
            self._queue()
            if kept: self.options, self.selection = [self.raw, kept], 1
            elif kept is not None: self.keep_typed = True
            self._show(); return True
        if self.raw:
            # Only deliberate whitespace boundaries may accept a selected
            # preview. Cursor navigation, forward-delete, non-ASCII input and
            # unknown host keys must preserve the original before handoff.
            # Punctuation inside a corrected word finishes it the same way.
            if keyval not in (32, RETURN) and not (self.tail and 33 <= keyval <= 126):
                self.flush_original()
                return False
            # Preserve code spans across whitespace. Other host actions or
            # focus transitions reset this context to avoid carrying it to a
            # different client. Escaped/nested backticks remain unsupported.
            next_code = self.code_before_token ^ (self.raw.count("`") % 2 == 1)
            result = self.raw if self.code_before_token or "`" in self.raw else (self.options[self.selection] if self.options else self.raw)
            # The text after a corrected word already starts with its space.
            spaced = keyval == 32 and self.tail > 0 and self.follows
            self._clear()
            self.code_before_token = next_code
            self._invalidate()
            self.host.commit(result)
            self._show()
            return spaced
        return False

def should_consume_key(keyval, keycode, state):
    return False
