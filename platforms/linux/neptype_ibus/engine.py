"""Opt-in asynchronous IBus experiment; unverified in a real IBus session."""
import os
from gi.repository import GObject, IBus, GLib
from .policy import CompositionPolicy, literal_purpose
from .worker import CandidateWorker
from . import settings

DIGITS_PROPERTY = "neptype-nepali-digits"
PURNABIRAM_PROPERTY = "neptype-purnabiram-space"

class NepTypeEngine(IBus.Engine):
    __gtype_name__ = "NepTypeExperimentalEngine"

    def __init__(self, *args, **kwargs):
        # IBus's optional focus-id API identifies *input contexts*, not apps.
        # Enable only by explicit experiment until tested against real GI and
        # IBus versions. Older daemons keep the conservative untagged path.
        self.focus_id_mode = os.environ.get("NEPTYPE_IBUS_FOCUS_ID") == "1"
        if self.focus_id_mode:
            kwargs["has_focus_id"] = True
        super().__init__(*args, **kwargs)
        self.policy = None
        self.secure = False
        self.active_context_id = None
        # In-memory engine-wide mode; IBus client identifiers cannot reliably
        # distinguish apps on all supported desktops, so do not persist per-app.
        self.language = "nepali"
        # Nepali digits: the person's saved choice in each Nepali mode (none until they
        # flip the switch there), and each mode's default as the engine reports it.
        self.saved_digits = settings.load_nepali_digits()
        self.digit_defaults = {}
        self.purnabiram_space = settings.load_purnabiram_space()
        self.took_word = False
        # Connecting keeps IBus's own handler, which stores the text for the host.
        if hasattr(self, "connect"):
            self.connect("set-surrounding-text", self._surrounding_text)

    def _surrounding_text(self, _engine, text, cursor, anchor):
        """The host's text around the caret. Looked at in memory only, never kept or logged."""
        if self.secure or (self.focus_id_mode and self.active_context_id is None): return
        value = text.get_text() if hasattr(text, "get_text") else ""
        policy = self._ensure_policy()
        if cursor == anchor and 0 <= cursor <= len(value): policy.look(value[:cursor], value[cursor:])
        else: policy.look("", "")

    def _commits_on_focus_loss(self):
        mode = getattr(IBus, "PreeditFocusMode", None)
        return mode is not None and hasattr(mode, "COMMIT") and callable(getattr(self, "update_preedit_text_with_mode", None))

    def take_word(self, before, after):
        """Remove the finished word at the caret; it continues as the preedit.

        Only where the host supports it and IBus gives the preedit back on focus
        loss, so a word that was already in the text is never lost.
        """
        surrounding = getattr(getattr(IBus, "Capabilite", None), "SURROUNDING_TEXT", 0)
        if not (surrounding and getattr(self, "client_capabilities", 0) & surrounding and self._commits_on_focus_loss()):
            return False
        self.delete_surrounding_text(-before, before + after)
        self.took_word = True
        return True

    def replace_before(self, count, text):
        """Write text in place of the count characters before the caret, where the host allows it."""
        surrounding = getattr(getattr(IBus, "Capabilite", None), "SURROUNDING_TEXT", 0)
        if not surrounding or not getattr(self, "client_capabilities", 0) & surrounding: return False
        if count: self.delete_surrounding_text(-count, count)
        self.commit(text)
        return True

    def _mode_property(self):
        label = {"nepali": "नेपाली", "english": "English", "allNepali": "सबै ने"}[self.language]
        tooltip = ("Finish or cancel the current word before switching language."
                   if self.policy and self.policy.raw else
                   "Cycle Nepali + EN, English and All Nepali suggestions. Tab or Shift-Tab previews a choice; Space or Return uses it. Backspace restores the original.")
        return IBus.Property.new(
            "neptype-language", IBus.PropType.NORMAL,
            IBus.Text.new_from_string(label), "",
            IBus.Text.new_from_string(tooltip),
            True, True, IBus.PropState.UNCHECKED, None,
        )

    def nepali_digits_shown(self):
        """What the switch shows: off in English, else the mode's saved choice or its default."""
        if self.language == "english": return False
        return settings.effective_nepali_digits(self.saved_digits.get(self.language), self.digit_defaults.get(self.language, False))

    def _digits_property(self):
        state = IBus.PropState.CHECKED if self.nepali_digits_shown() else IBus.PropState.UNCHECKED
        return IBus.Property.new(
            DIGITS_PROPERTY, IBus.PropType.TOGGLE,
            IBus.Text.new_from_string("Nepali digits (१२३)"), "",
            IBus.Text.new_from_string("Type numbers with Nepali digits (१२३) in Nepali + EN and All Nepali. The typed 0-9 stay available as a choice."),
            self.language != "english", True, state, None,
        )

    def _purnabiram_property(self):
        return IBus.Property.new(
            PURNABIRAM_PROPERTY, IBus.PropType.TOGGLE,
            IBus.Text.new_from_string("Space before ।"), "",
            IBus.Text.new_from_string("Put a space before every purnabiram NepType writes."),
            True, True, IBus.PropState.CHECKED if self.purnabiram_space else IBus.PropState.UNCHECKED, None,
        )

    def _register_mode(self):
        props = IBus.PropList.new()
        props.append(self._mode_property())
        props.append(self._digits_property())
        props.append(self._purnabiram_property())
        self.register_properties(props)

    def _defaults_ready(self, defaults):
        """The engine reported each mode's Nepali digits default (on the IBus thread)."""
        if isinstance(defaults, dict):
            self.digit_defaults = {k: v for k, v in defaults.items() if isinstance(v, bool)}
            if self.language not in self.saved_digits: self.update_property(self._digits_property())
        return False

    def set_nepali_digits(self, on):
        """The person flipped the switch: save it for this mode. In English it stays off and dimmed."""
        if self.language == "english":
            self.update_property(self._digits_property())
            return
        self.saved_digits[self.language] = bool(on)
        settings.save_nepali_digits(self.language, on)
        if self.policy: self.policy.set_nepali_digits(bool(on))
        self.update_property(self._digits_property())

    def set_purnabiram_space(self, on):
        """The person flipped "Space before ।": save it. Text already written stays as it is."""
        self.purnabiram_space = bool(on)
        settings.save_purnabiram_space(self.purnabiram_space)
        if self.policy: self.policy.set_purnabiram_space(self.purnabiram_space)
        self.update_property(self._purnabiram_property())

    def _reload_settings(self):
        """Read the saved choices again, so a change made in the typing pad applies here."""
        self.saved_digits = settings.load_nepali_digits()
        self.purnabiram_space = settings.load_purnabiram_space()

    def do_enable(self):
        # Asking once tells the host that this engine uses the text at the caret.
        if hasattr(self, "get_surrounding_text"): self.get_surrounding_text()
        self._register_mode()

    def _forget_policy(self):
        self.took_word = False
        if self.policy:
            self.policy.abandon_unverified_owner()
            self.policy = None
            # The lookup panel can contain a previous client's text. Hiding
            # it is a UI operation only; never edit the unverified recipient.
            self.hide_lookup_table()

    def do_focus_in(self):
        # Upstream IBus can deliver focus-in before the old focus-out. Without
        # verified context IDs we cannot send the old token to this client.
        self.active_context_id = None
        self._forget_policy()
        self._reload_settings()
        self._register_mode()

    def do_focus_in_id(self, object_path, client):
        # Never retain the client name: it is often a generic toolkit name,
        # and is not needed to associate an out-of-order focus-out event.
        self._forget_policy()
        self.active_context_id = object_path if isinstance(object_path, str) and object_path.startswith("/") else None
        self._reload_settings()
        self._register_mode()

    def do_focus_out_id(self, object_path):
        # A delayed focus-out for a different context must not abandon the
        # currently focused client's composition or candidate worker.
        if self.active_context_id is None or object_path != self.active_context_id:
            return
        self.active_context_id = None
        self._forget_policy()

    def do_property_activate(self, name, state):
        if name == DIGITS_PROPERTY:
            # IBus sends the toggle's new state. Only the lookup of a token being
            # typed changes; nothing is committed to the host here.
            self.set_nepali_digits(state == IBus.PropState.CHECKED)
            return
        if name == PURNABIRAM_PROPERTY:
            self.set_purnabiram_space(state == IBus.PropState.CHECKED)
            return
        if name != "neptype-language":
            return
        # Property callbacks carry no input-context ID. They may be delivered
        # after focus moved, so do not commit a possibly old token to the
        # current host to accomplish a mode switch. User can finish the token
        # and switch afterward; no raw text is discarded or logged here.
        if self.policy and self.policy.raw:
            self.update_property(self._mode_property())
            return
        target = {"nepali": "english", "english": "allNepali", "allNepali": "nepali"}[self.language]
        if self.policy:
            self.policy.set_language(target)
            self.policy.set_nepali_digits(self.saved_digits.get(target))
        self.language = target
        self.update_property(self._mode_property())
        # Without a saved choice the switch follows the mode's default; nothing is saved.
        self.update_property(self._digits_property())

    def preedit(self, text, visible, cursor=None):
        cursor = len(text) if cursor is None else cursor
        rendered = IBus.Text.new_from_string(text)
        # Experimental: ask IBus to commit its original Roman preedit on
        # focus loss. This is off by default until real hosts are tested.
        # We never call commit_text from a focus callback with unknown owner.
        # A word taken out of the host's text always uses it.
        if (os.environ.get("NEPTYPE_IBUS_FOCUS_COMMIT") == "1" or self.took_word) and self._commits_on_focus_loss():
            self.update_preedit_text_with_mode(rendered, cursor, visible, IBus.PreeditFocusMode.COMMIT)
        else:
            self.update_preedit_text(rendered, cursor, visible)
        if not visible: self.took_word = False

    def commit(self, text):
        self.commit_text(IBus.Text.new_from_string(text))

    def lookup(self, options, selection):
        if not options:
            self.hide_lookup_table()
            return
        # Bound the list to a single page so callback indices are unambiguous.
        options = options[:9]
        table = IBus.LookupTable.new(9, min(selection, len(options) - 1), True, True)
        for index, value in enumerate(options):
            # A purnabiram that brings its space is shown without it.
            table.append_candidate(IBus.Text.new_from_string(value.strip()))
            # These are descriptive labels, not numeric key shortcuts.
            label = "Original" if index == 0 and options[0].strip() not in ("।", ".") else "Choice"
            table.append_label(IBus.Text.new_from_string(label))
        self.update_lookup_table(table, True)

    def do_candidate_clicked(self, index, button, state):
        # IBus supplies no generation identifier with a click. A queued click
        # could refer to a replaced table, so never apply it to current text.
        # Tab remains the explicit, generation-local selection mechanism.
        pass

    def _ensure_policy(self):
        if self.policy is None:
            executable = os.environ.get("NEPTYPE_IBUS_CORE_EXECUTABLE")
            policy = CompositionPolicy(None, self, language=self.language)
            # Launching, IPC and teardown happen only in the worker thread.
            if executable and os.path.isabs(executable):
                worker = CandidateWorker(executable, GLib.idle_add, policy.candidates_ready, deliver_word=policy.word_ready,
                                         deliver_defaults=self._defaults_ready)
                policy.worker, policy.disabled = worker, False
                if not self.digit_defaults: worker.request_defaults()
            policy.nepali_digits = self.saved_digits.get(self.language)
            policy.purnabiram_space = self.purnabiram_space
            policy.secure = self.secure
            self.policy = policy
        return self.policy

    def do_process_key_event(self, keyval, keycode, state):
        if self.secure or (self.focus_id_mode and self.active_context_id is None): return False
        return self._ensure_policy().process(keyval, state)

    def do_reset(self):
        self._forget_policy()

    def do_focus_out(self):
        self.active_context_id = None
        self._forget_policy()

    def do_disable(self): self.do_focus_out()

    def do_set_content_type(self, purpose, hints):
        # Structured fields such as URLs and terminals should receive literal
        # input too. Host declarations are hints, never proof of safety.
        self.secure = literal_purpose(purpose, IBus.InputPurpose)
        if self.policy and self.secure:
            self._forget_policy()

GObject.type_register(NepTypeEngine)
