import io
import unittest
import zipfile

from Scripts.check_privacy import EXPECTED, archive, inspect


class PrivacyChecks(unittest.TestCase):
    def test_safe_samples(self):
        data = b"https://dev.example.com:8080/ http://[::1]/ reader@example.org"
        self.assertEqual(list(inspect("sample.md", data, set())), [])

    def test_unreviewed_urls_and_private_addresses(self):
        for data in [b"https:" + b"//internal.corp/path", b"name" + b"@mail.corp",
                     b"/" + b"Users" + b"/person/notes.txt"]:
            self.assertTrue(list(inspect("sample.md", data, set())))

    def test_generated_files_and_exports(self):
        for path in ("backup/bookmarks.json", ".env.local", "signing.p12", "dist/test.bin"):
            self.assertTrue(list(inspect(path, b"", set())))
        export = b"<!DOCTYPE NETSCAPE-Bookmark-file-1>"
        self.assertTrue(list(inspect("personal.html", export, set())))
        self.assertFalse(list(inspect("Examples/bookmarks.html", export, set())))

    def test_secrets_and_images(self):
        for data in (b"ghp_" + b"X" * 36, b"-----BEGIN " + b"PRIVATE KEY-----",
                     b"api_key = " + b"A" * 20):
            self.assertTrue(list(inspect("data.txt", data, set())))
        self.assertTrue(list(inspect("screenshot.png", b"eXIf", set())))

    def test_local_comparison_redacts_matches(self):
        marker = b"private bookmark title"
        self.assertEqual(list(inspect("example.txt", marker.upper(), {marker})),
                         ["local identity or library data"])

    def test_archive_requires_exact_content(self):
        for names, should_fail in ((EXPECTED, False), (EXPECTED | {"extra.json"}, True),
                                   (set(), True), (EXPECTED | {"../escape"}, True)):
            stream = io.BytesIO()
            with zipfile.ZipFile(stream, "w") as package:
                for name in names:
                    package.writestr(name, b"sample")
            self.assertEqual(bool(list(archive(stream, set()))), should_fail)


if __name__ == "__main__":
    unittest.main()
