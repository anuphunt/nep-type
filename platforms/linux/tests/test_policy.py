import unittest
from neptype_ibus.policy import CompositionPolicy, BACKSPACE, TAB, ISO_LEFT_TAB, SHIFT_MASK, CONTROL_MASK, RELEASE_MASK

class Host:
    def __init__(self): self.committed = ''; self.display = ''
    def preedit(self, text, visible, cursor=None): self.display = text if visible else ''; self.cursor = cursor
    def take_word(self, before, after): self.taken = (before, after); return self.allows
    allows = True
    def commit(self, text): self.committed += text
    def lookup(self, options, selection): self.candidates = (list(options), selection)
class Worker:
    def __init__(self): self.jobs=[]; self.closed=False
    def submit(self, raw, generation, language="nepali", word=None): self.jobs.append((raw,generation)); self.last_language = language; self.word = word
    def look(self, before, after, token): self.looked = (before, after, token)
    def close(self): self.closed=True

class PolicyTests(unittest.TestCase):
    def setUp(self): self.host=Host(); self.worker=Worker(); self.p=CompositionPolicy(self.worker,self.host)
    def type(self, text):
        for char in text: self.assertTrue(self.p.process(ord(char), 0))
    def deliver(self, values, error=False):
        raw,generation=self.worker.jobs[-1]; self.p.candidates_ready(generation,raw,values,error)
    def touch(self, before, after, word):
        self.p.look(before, after)
        left, right, token = self.worker.looked
        self.p.word_ready(token, left, right, word)
    def word(self, before, after, roman, tail, editable=True):
        return dict(before=before, after=after, roman=roman, tail=tail, editable=editable)
    def stop(self, text, choices=('।', '.'), space=False):
        """The host shares its text, and the engine says what a full stop there becomes."""
        self.host.committed = text
        def replace(count, value): self.host.committed = self.host.committed[:len(self.host.committed) - count] + value; return self.host.allows
        self.host.replace_before = replace
        self.report(dict(choices=list(choices), replacesSpace=space))
    def report(self, stop=None):
        self.p.look(self.host.committed, '')
        before, after, token = self.worker.looked
        self.p.word_ready(token, before, after, None, stop)
    def test_full_stop_after_a_finished_word_and_tab_swaps_it(self):
        self.stop('घर ', space=True)
        self.assertTrue(self.p.process(ord('.'), 0))
        self.assertEqual((self.host.committed, self.host.candidates, self.p.raw), ('घर।', (['।', '.'], 0), ''))
        self.report(); self.assertFalse(self.p.process(0xffe1, 0))  # Shift keeps them open
        self.assertTrue(self.p.process(TAB, 0)); self.assertEqual((self.host.committed, self.host.candidates[1]), ('घर.', 1))
        self.report(); self.assertTrue(self.p.process(ISO_LEFT_TAB, SHIFT_MASK)); self.assertEqual(self.host.committed, 'घर।')
        self.report(); self.assertFalse(self.p.process(ord(' '), 0)); self.assertEqual(self.host.candidates, ([], 0))
        self.assertFalse(self.p.process(TAB, 0)); self.assertEqual(self.host.committed, 'घर।')
    def test_a_full_stop_on_its_own_offers_the_purnabiram_first(self):
        def stop(): self.setUp(); self.type('.'); self.deliver(['।', '.']); self.assertEqual(self.host.candidates, (['।', '.'], 0))
        stop(); self.assertEqual(self.space(), '।')
        stop(); self.p.process(TAB, 0); self.assertEqual(self.space(), '.')
        stop(); self.assertTrue(self.p.process(0xff1b, 0)); self.assertEqual(self.host.committed, '.')
        stop(); self.p.process(0xff51, 0); self.assertEqual(self.host.committed, '.')  # moving away keeps what was typed
        for rest in ('..', '5', 'com'):
            stop(); self.type(rest); self.deliver(['.' + rest]); self.assertEqual(self.space(), '.' + rest)
        stop(); self.p.process(TAB, 0); self.type('.'); self.deliver(['..']); self.assertEqual(self.space(), '..')
        self.setUp(); self.type('.'); self.assertEqual(self.space(), '.')  # before the choices arrive
    def test_short_form_ellipsis_and_escape(self):
        self.stop('डा', ('.', '।')); self.p.process(ord('.'), 0); self.assertEqual(self.host.committed, 'डा.')
        self.setUp(); self.stop('घर ', space=True); self.p.process(ord('.'), 0); self.report()
        self.type('..'); self.assertEqual((self.host.committed, self.host.display), ('घर .', '..'))
        self.setUp(); self.stop('घर'); self.p.process(ord('.'), 0); self.report()
        self.assertTrue(self.p.process(0xff1b, 0)); self.assertFalse(self.p.process(TAB, 0)); self.assertEqual(self.host.committed, 'घर।')
    def test_ellipsis_puts_a_no_break_space_back(self):
        self.stop('घर\u00a0', space=True); self.p.process(ord('.'), 0); self.assertEqual(self.host.committed, 'घर।'); self.report()
        self.type('..'); self.assertEqual((self.host.committed, self.host.display), ('घर\u00a0.', '..'))
    def test_space_before_purnabiram_is_written_swapped_and_put_back_as_one_mark(self):
        spaced = ('\u00a0।', '.')
        self.stop('घर ', spaced, space=True); self.p.process(ord('.'), 0); self.assertEqual(self.host.committed, 'घर\u00a0।')
        self.report(); self.assertTrue(self.p.process(TAB, 0)); self.assertEqual(self.host.committed, 'घर.')
        self.report(); self.assertTrue(self.p.process(TAB, 0)); self.assertEqual(self.host.committed, 'घर\u00a0।')
        self.setUp(); self.stop('घर ', spaced, space=True); self.p.process(ord('.'), 0); self.report()
        self.type('..'); self.assertEqual((self.host.committed, self.host.display), ('घर .', '..'))
    def test_space_before_purnabiram_in_choices(self):
        self.pick_pani(); self.type('.'); self.deliver(['पनि\u00a0।', 'पनि.', 'पानी\u00a0।'])
        self.assertEqual(self.host.candidates, (['pani.', 'पनि\u00a0।', 'पनि.', 'पानी\u00a0।'], 3)); self.assertEqual(self.space(), 'पानी\u00a0।')
        self.setUp(); self.type('ghar.')
        # Only one no-break space, right before the purnabiram, is let through.
        self.deliver(['घर\u00a0।', 'घर\u00a0\u00a0।', 'घर\u00a0', 'घर\u00a0.', 'घर ।', 'घर।'])
        self.assertEqual(self.p.options, ['ghar.', 'घर\u00a0।', 'घर।'])
    def test_flipping_the_space_closes_the_marks_on_screen(self):
        self.stop('घर ', ('।', '.'), space=True); self.p.process(ord('.'), 0); self.report(); self.assertTrue(self.p.marks)
        self.worker.look = lambda *args, **options: None
        self.p.set_purnabiram_space(True); self.assertEqual(self.p.marks, [])
        self.assertFalse(self.p.process(TAB, 0)); self.assertEqual(self.host.committed, 'घर।')
    def test_flipping_the_space_drops_the_old_answer_and_asks_again(self):
        asked = []
        self.worker.look = lambda *args, **options: asked.append((args, options))
        self.host.committed = 'घर '
        self.host.replace_before = lambda count, value: False
        old = dict(choices=['।', '.'], replacesSpace=True)
        self.p.look('घर ', ''); (before, after, token), options = asked[-1]
        self.assertEqual(options, {})
        self.p.set_purnabiram_space(True)
        self.assertEqual((asked[-1][0][:2], asked[-1][1]), (('घर ', ''), {'purnabiram_space': True}))
        self.p.word_ready(token, before, after, None, old); self.assertIsNone(self.p.stop)  # the reply on its way
        self.p.word_ready(asked[-1][0][2], before, after, None, dict(old, choices=['\u00a0।', '.']))
        self.assertEqual(self.p.stop['choices'][0], '\u00a0।')
        self.p.set_purnabiram_space(False); self.assertIsNone(self.p.stop); self.assertEqual(len(asked), 3)
        self.p.set_purnabiram_space(False); self.assertEqual(len(asked), 3)
        # After a key the text is not known until the host reports it.
        self.p.process(0xff51, 0); self.p.set_purnabiram_space(True); self.assertEqual(len(asked), 3)
    def pick_pani(self):
        self.setUp(); self.type('pani'); self.deliver(['पनि', 'पानी']); self.p.process(TAB, 0); self.p.process(TAB, 0)
    def space(self):
        self.assertFalse(self.p.process(32, 0)); return self.host.committed
    def test_punctuation_keeps_a_picked_word(self):
        self.pick_pani(); self.type('.'); self.deliver(['पनि।', 'पनि.', 'पानी।'])
        self.assertEqual(self.host.candidates, (['pani.', 'पनि।', 'पनि.', 'पानी।'], 3)); self.assertEqual(self.space(), 'पानी।')
        self.pick_pani(); self.type(','); self.deliver(['पनि,', 'पानी,']); self.assertEqual(self.space(), 'पानी,')
        self.pick_pani(); self.type('.)'); self.deliver(['पनि।)', 'पानी।)']); self.assertEqual(self.space(), 'पानी।)')
        # Before the choices arrive, without them and without the picked word among them.
        self.pick_pani(); self.type('.'); self.assertEqual(self.space(), 'पानी.')
        self.pick_pani(); self.type('.'); self.deliver([], error=True); self.assertEqual(self.space(), 'पानी.')
        self.pick_pani(); self.type('.'); self.deliver(['पनि।']); self.assertEqual(self.space(), 'पानी.')
    def test_a_letter_or_backspace_after_the_punctuation_returns_to_the_typed_word(self):
        self.pick_pani(); self.type('.c'); self.deliver(['x']); self.assertEqual(self.space(), 'pani.c')
        self.pick_pani(); self.type('.'); self.p.process(BACKSPACE, 0); self.deliver(['पनि।', 'पानी।']); self.assertEqual(self.space(), 'pani.')
        self.setUp(); self.type('pani'); self.deliver(['पनि', 'पानी']); self.type('.'); self.deliver(['पनि।', 'पानी।']); self.assertEqual(self.space(), 'pani.')
    def test_the_ninth_choice_survives_the_choice_a_full_stop_adds(self):
        words = ['क', 'ख', 'ग', 'घ', 'च', 'छ', 'ज', 'झ']
        self.type('x'); self.deliver(words)
        for _ in range(8): self.p.process(TAB, 0)
        self.type('.'); self.deliver(['क।', 'क.'] + [w + '।' for w in words[1:]])
        self.assertEqual((len(self.host.candidates[0]), self.host.candidates[1])  , (9, 8)); self.assertEqual(self.space(), 'झ।')
    def test_typed_digits_picked_as_they_are_stay_picked(self):
        self.p.nepali_digits = True; self.worker.submit = lambda raw, generation, *rest: self.worker.jobs.append((raw, generation))
        def ready(*values):
            raw, generation = self.worker.jobs[-1]; self.p.candidates_ready(generation, raw, list(values), False, values[0])
        self.type('10'); ready('१०', '10'); self.assertEqual(self.host.candidates[1], 1)
        self.p.process(TAB, 0); self.type('.'); ready('१०.', '10.'); self.assertEqual(self.space(), '10.')
    def test_full_stop_choice_needs_the_mark_at_the_caret(self):
        self.stop('घर'); self.p.process(ord('.'), 0)
        self.assertFalse(self.p.process(TAB, 0)); self.assertEqual(self.host.committed, 'घर।')  # not reported yet
        self.setUp(); self.stop('घर'); self.p.process(ord('.'), 0); self.report()
        self.p.look('', ''); self.assertEqual(self.host.candidates, ([], 0))  # a click moved the caret
        self.assertFalse(self.p.process(TAB, 0)); self.assertEqual(self.host.committed, 'घर।')
    def test_full_stop_stays_one_in_code_and_where_the_host_refuses(self):
        self.type('`a'); self.p.process(ord(' '), 0); self.stop('`a घर'); self.type('.'); self.assertEqual(self.host.display, '.')
        self.setUp(); self.stop('घर'); self.host.replace_before = lambda count, value: False
        self.type('.'); self.assertEqual((self.host.display, self.host.committed), ('.', 'घर'))
        self.setUp(); self.stop('घर'); self.p.process(0xff51, 0); self.type('.'); self.assertEqual(self.host.display, '.')
    def test_letter_in_a_finished_word_corrects_the_whole_word(self):
        self.touch('ma mail', '', self.word('mail', '', 'mail', 0))
        self.type('e')
        self.assertEqual((self.host.taken, self.host.display, self.worker.word), ((4, 0), 'maile', None))
    def test_converted_word_keeps_caret_script_and_space(self):
        self.touch('मले'[:1], 'ले गरे', self.word('म', 'ले', 'male', 2))
        self.type('i')
        self.assertEqual((self.host.taken, self.host.display, self.host.cursor, self.worker.word), ((1, 2), 'maile', 3, ('मले', 'male')))
        self.type('x'); self.assertEqual(self.host.display, 'maixle')
        self.assertTrue(self.p.process(BACKSPACE, 0)); self.assertEqual((self.host.display, self.host.cursor), ('maile', 3))
        self.deliver(['मैले', 'मेल'])
        self.assertTrue(self.p.process(ord(' '), 0))  # its space is already there
        self.assertEqual((self.host.committed, self.p.raw, self.p.tail), ('मैले', '', 0))
    def test_backspace_stops_at_the_start_and_punctuation_finishes(self):
        self.touch('m', 'ale', self.word('m', 'ale', 'male', 3)); self.type('i')
        for _ in range(4): self.assertTrue(self.p.process(BACKSPACE, 0))
        self.assertEqual(self.host.display, 'ale')
        self.assertFalse(self.p.process(ord(','), 0)); self.assertEqual(self.host.committed, 'ale')
    def test_structured_text_and_refusing_hosts(self):
        self.touch('me@gm', 'il.com', self.word('gm', 'il', 'gmil', 2, editable=False))
        self.assertFalse(self.p.process(ord('a'), 0)); self.assertEqual(self.p.raw, '')
        self.host.allows = False
        self.touch('mail', '', self.word('mail', '', 'mail', 0)); self.type('e')
        self.assertEqual((self.host.display, self.p.tail), ('e', 0))
    def test_old_word_report_is_not_used_after_another_key(self):
        self.p.look('mail', ''); late = self.worker.looked
        self.assertFalse(self.p.process(0xff51, 0))
        self.p.word_ready(late[2], 'mail', '', self.word('mail', '', 'mail', 0))
        self.type('e'); self.assertEqual(self.host.display, 'e')
        self.setUp(); self.touch('mail', '', self.word('mail', '', 'mail', 0))
        self.assertFalse(self.p.process(0xffe1, 0)); self.type('E')  # Shift does not move the caret
        self.assertEqual(self.host.display, 'mailE')
    def test_original_default_and_boundary(self):
        self.type('ma'); self.deliver(['म','ma']); self.assertEqual(self.host.display,'ma')
        self.assertFalse(self.p.process(ord(' '),0)); self.assertEqual(self.host.committed,'ma')
    def test_all_nepali_mode_queues_matching_mode_and_keeps_original(self):
        self.p.set_language('allNepali')
        self.type('office')
        self.assertEqual(self.worker.last_language, 'allNepali')
        self.deliver(['अफिस'])
        self.assertEqual(self.host.display, 'office')
        self.assertEqual(self.p.options, ['office', 'अफिस'])
        self.assertTrue(self.p.process(TAB, 0))
        self.assertFalse(self.p.process(ord(' '), 0))
        self.assertEqual(self.host.committed, 'अफिस')

    def test_old_mode_response_cannot_change_new_mode_word(self):
        self.type('ma')
        raw, generation = self.worker.jobs[-1]
        self.p.set_language('allNepali')
        self.type('ma')
        self.p.candidates_ready(generation, raw, ['पुरानो'], False)
        self.assertEqual(self.p.options, ['ma'])
        self.assertEqual(self.worker.last_language, 'allNepali')

    def test_explicit_candidate_and_input_invalidates(self):
        self.type('ma'); self.deliver(['म','ma']); self.assertTrue(self.p.process(TAB,0)); self.assertEqual(self.host.display,'ma')
        self.type('x'); self.assertEqual(self.host.display,'max'); self.assertFalse(self.p.process(ord(' '),0)); self.assertEqual(self.host.committed,'max')
    def test_explicit_candidate_commit(self):
        self.type('ma'); self.deliver(['म','ma']); self.assertTrue(self.p.process(TAB,0))
        self.assertFalse(self.p.process(ord(' '),0)); self.assertEqual(self.host.committed,'म')
    def test_navigation_and_unknown_keys_preserve_original_not_preview(self):
        # Includes arrows, home/end, forward delete, non-ASCII and a dead key.
        for key in [0xff51, 0xff53, 0xff50, 0xff57, 0xffff, 0x0101f600, 0xfe50]:
            with self.subTest(key=key):
                self.setUp(); self.type('ma'); self.deliver(['म']); self.assertTrue(self.p.process(TAB,0))
                raw, generation = self.worker.jobs[-1]
                self.assertFalse(self.p.process(key,0))
                self.assertEqual(self.host.committed,'ma'); self.assertEqual(self.host.display,'')
                self.p.candidates_ready(generation,raw,['म'],False)
                self.assertEqual(self.host.committed,'ma'); self.assertEqual(self.host.display,'')
    def test_cursor_move_then_typing_does_not_commit_preview_at_new_location(self):
        # Fake host applies an unconsumed left arrow and following literal key.
        self.type('ma'); self.deliver(['म']); self.assertTrue(self.p.process(TAB, 0))
        self.assertFalse(self.p.process(0xff51, 0))
        text = self.host.committed
        cursor = len(text) - 1  # the host processes Left after the raw commit
        text = text[:cursor] + 'X' + text[cursor:]
        self.assertEqual(text, 'mXa')
    def test_backspace_and_release(self):
        self.type('ma'); self.assertFalse(self.p.process(BACKSPACE,RELEASE_MASK)); self.assertTrue(self.p.process(BACKSPACE,0)); self.assertEqual(self.host.display,'m')
    def test_stale_response_cannot_rewrite_new_input(self):
        self.type('m'); raw,generation=self.worker.jobs[-1]; self.type('a')
        self.p.candidates_ready(generation,raw,['म'],False); self.assertEqual(self.host.display,'ma'); self.assertEqual(self.p.options,['ma'])
    def test_timeout_keeps_original_and_late_response_is_ignored(self):
        self.type('ma'); raw,generation=self.worker.jobs[-1]; self.deliver([],True)
        self.p.candidates_ready(generation,raw,['म'],False); self.assertEqual(self.host.display,'ma')
        self.p.process(ord(' '),0); self.assertEqual(self.host.committed,'ma')
    def test_focus_and_secure_fields_reject_late_response(self):
        self.type('ma'); raw,generation=self.worker.jobs[-1]; self.p.set_secure(True)
        # Ownership might have changed before the callback: never commit old
        # text to the new protected client or send another host update.
        prior_display = self.host.display
        self.p.candidates_ready(generation,raw,['म'],False)
        self.assertEqual(self.host.committed,''); self.assertEqual(self.host.display,prior_display)
        self.assertFalse(self.p.process(ord('x'),0)); self.assertTrue(self.worker.closed)
        self.assertTrue(self.p.closed); self.assertEqual(self.p.raw, '')
    def test_close_rejects_queued_responses(self):
        self.type('ma'); raw,generation=self.worker.jobs[-1]; self.p.close()
        self.p.candidates_ready(generation,raw,['म'],False); self.assertEqual(self.host.committed,'ma'); self.assertEqual(self.host.display,'')
    def test_candidate_view_and_keyboard_selection(self):
        self.type('ma'); self.deliver(['म', 'मा'])
        self.assertEqual(self.host.candidates, (['ma', 'म', 'मा'], 0))
        self.assertTrue(self.p.process(TAB, 0)); self.assertEqual(self.host.display, 'ma'); self.assertEqual(self.host.candidates[1], 1)
        self.assertTrue(self.p.process(TAB, 0)); self.assertEqual(self.host.display, 'ma'); self.assertEqual(self.host.candidates[1], 2)
        self.p.flush_original(); self.assertEqual(self.host.committed, 'ma')
        self.assertEqual(self.host.candidates, ([], 0))
    def test_reverse_cycle_and_backspace_restores_original_first(self):
        self.type('pani'); self.deliver(['पनि', 'पानी'])
        self.assertTrue(self.p.process(TAB, SHIFT_MASK)); self.assertEqual(self.host.display, 'pani'); self.assertEqual(self.host.candidates[1], 2)
        self.assertTrue(self.p.process(ISO_LEFT_TAB, 0)); self.assertEqual(self.host.display, 'pani'); self.assertEqual(self.host.candidates[1], 1)
        self.assertTrue(self.p.process(BACKSPACE, 0)); self.assertEqual(self.host.display, 'pani')
        self.assertEqual(self.p.raw, 'pani')
        self.assertTrue(self.p.process(BACKSPACE, 0)); self.assertEqual(self.host.display, 'pan')
        self.assertEqual(self.p.raw, 'pan')
    def test_invalid_candidates_cannot_inject_or_hide_original(self):
        self.type('ma'); self.deliver(['\nInjected', 'a\x00b', 'a\u2028b', '\u202eabc', 'a b', 'a\u00a0b', 'x' * 257, '\ud800', 'म', 'म'])
        self.assertEqual(self.p.options, ['ma', 'म'])
        self.assertTrue(self.p.process(TAB, 0)); self.assertEqual(self.host.display, 'ma')
        self.p.process(ord(' '), 0); self.assertEqual(self.host.committed, 'म')
    def test_tab_without_suggestions_preserves_before_traversal(self):
        self.type('ma'); self.assertFalse(self.p.process(TAB, 0))
        self.assertEqual(self.host.committed, 'ma'); self.assertEqual(self.host.display, '')
    def test_literal_identifier_invalidates_choice(self):
        self.type('ma'); self.deliver(['म']); self.p.process(TAB, 0)
        self.type('.py'); self.assertEqual(self.host.display, 'ma.py')
        self.p.process(ord(' '), 0); self.assertEqual(self.host.committed, 'ma.py')
    def test_backtick_code_across_spaces_disables_suggestions(self):
        self.type('`git')
        self.assertFalse(self.worker.jobs)
        self.p.process(ord(' '), 0)
        self.type('push`'); self.assertFalse(self.worker.jobs)
        self.p.process(ord(' '), 0)
        self.type('ma'); self.assertEqual(self.worker.jobs[-1][0], 'ma')
        self.assertEqual(self.host.committed, '`gitpush`')  # spaces go to host separately
    def test_deleted_backtick_reenables_candidates(self):
        self.type('`'); self.assertFalse(self.worker.jobs)
        self.p.process(BACKSPACE, 0); self.type('ma')
        self.assertEqual(self.worker.jobs[-1][0], 'ma')
    def test_shortcut_and_no_core(self):
        self.type('ma'); self.assertFalse(self.p.process(ord('c'),CONTROL_MASK)); self.assertEqual(self.host.committed,'ma')
        p=CompositionPolicy(None,self.host); self.assertFalse(p.process(ord('a'),0))
    def test_explicit_mode_switch_preserves_original_and_rejects_late_result(self):
        self.type('ma'); raw,generation=self.worker.jobs[-1]
        self.deliver(['म']); self.p.process(TAB, 0)
        self.assertEqual(self.host.display, 'ma')
        self.p.set_language('english')
        self.assertEqual(self.host.committed, 'ma')
        self.assertEqual(self.host.display, '')
        self.p.candidates_ready(generation,raw,['म'],False)
        for char in 'Hello123': self.assertFalse(self.p.process(ord(char), 0))
        self.assertEqual(self.host.committed, 'ma')
        self.p.set_language('nepali'); self.type('ma')
        self.assertEqual(self.host.display, 'ma')

    def test_invalid_mode_never_discards_composition(self):
        self.type('ma')
        with self.assertRaises(ValueError): self.p.set_language('automatic')
        self.assertEqual(self.p.raw, 'ma')
        self.assertEqual(self.host.display, 'ma')

if __name__ == '__main__': unittest.main()
