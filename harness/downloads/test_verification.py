"""Package checks use synthetic Mach-O metadata; real patch checks run on the built IPA."""
import plistlib
import struct
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "extension/Downloads/tools"))
import verify_downloads as verifier
from patch_key_request_mode import key_header
from patch_native_restrictions import PROFILE_190, PROFILE_924, guard_header, native_profile_header, profile_fingerprint


def executable(load=True):
    command = b""
    if load:
        name = b"@rpath/SpotifyAudioProbe.dylib\0"
        size = (24 + len(name) + 7) & ~7
        command = (struct.pack("<IIIIII", 0xc, size, 24, 0, 0, 0) + name).ljust(size, b"\0")
    return struct.pack("<8I", 0xfeedfacf, 0x100000c, 0, 2, int(load), len(command), 0, 0) + command


class VerificationTests(unittest.TestCase):
    def fixture(self, directory, load=True, companion=True, bridge=True):
        path = Path(directory) / "fixture.ipa"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("Payload/Spotify.app/Info.plist", plistlib.dumps({
                "CFBundleShortVersionString": "9.1.90", "CFBundleExecutable": "Spotify"}))
            archive.writestr("Payload/Spotify.app/Spotify", executable(load))
            if companion:
                archive.writestr("Payload/Spotify.app/Frameworks/SpotifyAudioProbe.dylib",
                                 b"\xcf\xfa\xed\xfe" + (b"SAPPwEeveeBridge\0" if bridge else b"other library")
                                 + PROFILE_190.uuid + profile_fingerprint(PROFILE_190).encode())
        return path

    def test_load_command_paths_and_invalid_offsets(self):
        self.assertEqual(verifier.load_paths(executable()), ["@rpath/SpotifyAudioProbe.dylib"])
        bad = bytearray(executable())
        struct.pack_into("<I", bad, 40, len(bad))
        with self.assertRaisesRegex(ValueError, "Invalid dylib load path"):
            verifier.load_paths(bad)

    def test_companion_must_be_loaded_and_have_the_bridge(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(verifier, "verify_native", return_value=PROFILE_190):
            self.assertEqual(verifier.verify(self.fixture(directory))["verification"], "passed")
            for options, error in (({"load": False}, "load the Downloads companion"),
                                   ({"companion": False}, "companion is missing"),
                                   ({"bridge": False}, "PwEevee bridge library")):
                with self.assertRaisesRegex(ValueError, error):
                    verifier.verify(self.fixture(directory, **options))

    def test_unrecognized_native_uuid_rejected(self):
        binary = struct.pack("<8I", 0xfeedfacf, 0x100000c, 0, 2, 1, 24, 0, 0)
        binary += struct.pack("<II", 0x1b, 24) + b"\0" * 16
        with self.assertRaisesRegex(ValueError, "UUID"):
            verifier.verify_native(binary)

    def test_924_constants_follow_the_profile(self):
        self.assertIn("0x4dc5bec", native_profile_header(PROFILE_924))
        self.assertIn("0x643c460", native_profile_header(PROFILE_924))
        self.assertIn("0x340", native_profile_header(PROFILE_924))
        self.assertIn("0x23f00", guard_header(PROFILE_924))
        self.assertIn("SAPKeyModeCaveOffset=0", key_header(PROFILE_924))
        self.assertIn("d7a6a3ae", PROFILE_924.uuid.hex())
        fingerprint = profile_fingerprint(PROFILE_924)
        for constant in ("0x104dc5bec", "0x100023f00", "0x10643c460", "0x340", "0x0", "no-trace"):
            self.assertIn(constant, fingerprint)


if __name__ == "__main__":
    unittest.main()
