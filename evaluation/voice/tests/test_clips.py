"""Fetching recordings, with made-up ones: no network."""
import io
import os
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(HERE))
import clips  # noqa: E402


def archive(files, cut=0):
    data = io.BytesIO()
    with tarfile.open(fileobj=data, mode="w:gz") as tar:
        for name, content in files:
            info = tarfile.TarInfo("test/" + name)
            info.size = len(content)
            tar.addfile(info, io.BytesIO(content))
    return data.getvalue()[:-cut or None]


class Fleurs(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name) / "clips"
        self.sound = [os.urandom(3000), os.urandom(3000)]
        self.entry = {"clips": [{"id": str(i), "sha256": clips.sha256(sound)} for i, sound in enumerate(self.sound)]}
        self.files = [("0.wav", self.sound[0]), ("1.wav", self.sound[1])]

    def fetch(self, data):
        return clips.fetch_fleurs(self.entry, self.folder, lambda entry: data)

    def test_only_the_start_of_the_archive_is_needed_and_only_once(self):
        paths = self.fetch(archive(self.files + [("later.wav", os.urandom(90000))], cut=40000))
        self.assertEqual([path.read_bytes() for path in paths.values()], self.sound)
        never = mock.Mock(side_effect=AssertionError("downloaded again"))
        self.assertEqual(clips.fetch_fleurs(self.entry, self.folder, never), paths)
        # A changed copy is replaced.
        paths["1"].write_bytes(b"changed")
        self.assertEqual(self.fetch(archive(self.files))["1"].read_bytes(), self.sound[1])

    def test_a_wrong_clip_stops(self):
        with self.assertRaises(clips.Wrong):
            self.fetch(archive([("0.wav", b"another sound"), self.files[1]]))
        self.assertFalse((self.folder / "0.wav").exists())

    def test_a_missing_clip_stops(self):
        with self.assertRaises(clips.Wrong):
            self.fetch(archive(self.files[:1]))


class Private(unittest.TestCase):
    def setUp(self):
        self.places = []
        for _ in range(2):
            folder = tempfile.TemporaryDirectory()
            self.addCleanup(folder.cleanup)
            self.places.append(Path(folder.name))
        (self.places[0] / "r1.wav").write_bytes(b"sound")
        self.clips = [{"id": "r1", "sha256": clips.sha256(b"sound")}]

    def test_without_a_location_there_is_no_access(self):
        with mock.patch.dict(os.environ, {}, clear=True):
            self.assertIsNone(clips.fetch_private(self.clips, self.places[1]))
        # What a pull request from a fork gets: the secret's name with nothing in it.
        with mock.patch.dict(os.environ, {"NEPTYPE_VOICE_CLIPS": "", "NEPTYPE_VOICE_CLIPS_TOKEN": ""}):
            self.assertIsNone(clips.fetch_private(self.clips, self.places[1]))

    def test_from_a_folder(self):
        paths = clips.fetch_private(self.clips, self.places[1], str(self.places[0]))
        self.assertEqual(paths["r1"].read_bytes(), b"sound")
        self.assertEqual(paths["r1"].parent, self.places[1])

    def test_a_wrong_hash_or_a_missing_file_stops_without_naming_the_place(self):
        for bad in ([dict(self.clips[0], sha256="0" * 64)], [dict(self.clips[0], id="r2")]):
            with self.assertRaises(clips.Wrong) as raised:
                clips.fetch_private(bad, self.places[1], str(self.places[0]))
            self.assertNotIn(str(self.places[0]), str(raised.exception))
        self.assertEqual(list(self.places[1].iterdir()), [])

    def test_from_an_address_with_a_token(self):
        answer = mock.MagicMock()
        answer.__enter__.return_value.read.return_value = b"sound"
        with mock.patch.object(clips.urllib.request, "urlopen", return_value=answer) as opened:
            clips.fetch_private(self.clips, self.places[1], "https://example.com/clips/", "made-up")
        request = opened.call_args[0][0]
        self.assertEqual(request.full_url, "https://example.com/clips/r1.wav")
        self.assertEqual(request.get_header("Authorization"), "Bearer made-up")
        redirected = clips.urllib.request.HTTPRedirectHandler().redirect_request(request, None, 302, "Found", {}, "https://example.org/r1.wav")
        self.assertEqual(redirected.get_header("Accept"), "application/vnd.github.raw")
        self.assertIsNone(redirected.get_header("Authorization"))
        with mock.patch.object(clips.urllib.request, "urlopen", side_effect=OSError("https://example.com/clips refused")):
            with self.assertRaises(clips.Wrong) as raised:
                clips.fetch_private(self.clips, self.places[1], "https://example.com/clips", "made-up")
        self.assertNotIn("example.com", str(raised.exception))
        # Anything else is a folder's name, so a token never goes over an open connection.
        with mock.patch.object(clips.urllib.request, "urlopen", side_effect=AssertionError):
            with self.assertRaises(clips.Wrong):
                clips.fetch_private(self.clips, self.places[1], "http://example.com/clips", "made-up")


class Fixtures(unittest.TestCase):
    def test_they_are_the_same_every_time(self):
        with tempfile.TemporaryDirectory() as folder:
            first = {name: path.read_bytes() for name, path in clips.make_fixtures(Path(folder) / "a").items()}
            second = {name: path.read_bytes() for name, path in clips.make_fixtures(Path(folder) / "b").items()}
        self.assertEqual(first, second)
        for needed in ("digital-silence", "quiet-room", "near-silent-0.8s", "click", "zeros-then-room"):
            self.assertIn(needed, first)


if __name__ == "__main__":
    unittest.main()
