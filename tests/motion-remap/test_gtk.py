import unittest

from gtk_fixture import Gdk, Gtk, decoded, move


class GtkMotion(unittest.TestCase):
    def test_all_twenty_decoded_targets(self):
        sample = "aa bb\n\n  cc dd\n  \n\nlast"
        start = sample.index("dd")
        ctrl, shift = Gdk.ModifierType.CONTROL_MASK, Gdk.ModifierType.SHIFT_MASK
        cases = [
            (Gdk.KEY_Left, 0, start - 1), (Gdk.KEY_Right, 0, start + 1),
            (Gdk.KEY_Left, ctrl, sample.index("cc")), (Gdk.KEY_Right, ctrl, start + 2),
            (Gdk.KEY_Up, ctrl, sample.index("\n\n") + 1),
            (Gdk.KEY_Down, ctrl, sample.index("\nlast")),
            (Gdk.KEY_Home, 0, sample.index("  cc")), (Gdk.KEY_End, 0, start + 2),
            (Gdk.KEY_Home, ctrl, 0), (Gdk.KEY_End, ctrl, len(sample)),
        ]
        for key, modifiers, expected in cases:
            for selecting in (False, True):
                with self.subTest(key=key, modifiers=modifiers, selecting=selecting):
                    buffer = Gtk.TextBuffer()
                    buffer.set_text(sample)
                    buffer.place_cursor(buffer.get_iter_at_offset(start))
                    motion = decoded(key, modifiers | (shift if selecting else 0))
                    self.assertIsNotNone(motion)
                    self.assertTrue(move(buffer, *motion))
                    self.assertEqual(self.offsets(buffer), (expected, start if selecting else expected))

    def test_anchor_reversal_and_edges(self):
        buffer = Gtk.TextBuffer()
        buffer.set_text("é\n\n\nlong line\n ")
        for action, selecting, expected in [
            ("paragraph-forward", True, (2, 0)),
            ("paragraph-forward", False, (3, 0)),
            ("paragraph-forward", False, (15, 0)),
            ("paragraph-backward", False, (3, 0)),
            ("paragraph-backward", False, (2, 0)),
            ("paragraph-backward", False, (0, 0)),
        ]:
            if action == "paragraph-forward" and selecting:
                buffer.place_cursor(buffer.get_start_iter())
            move(buffer, action, selecting)
            self.assertEqual(self.offsets(buffer), expected)

    @staticmethod
    def offsets(buffer):
        return tuple(buffer.get_iter_at_mark(mark).get_offset() for mark in
                     (buffer.get_insert(), buffer.get_selection_bound()))


if __name__ == "__main__":
    unittest.main()
