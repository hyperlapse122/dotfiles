"""Drive t3code-speech-catalog against a tiny fixture shaped like the bundle.

The real app.asar is a 200 MB binary whose tables are minified, so the fixture
reproduces each table's shape at readable size: a recognizer row that carries
its own repository, a text-to-speech row whose repository and revision are
names bound above the table, a standalone record with no catalog row around
it, and the runtime table with the descriptor that names the release tag.
"""

import base64
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/t3code-speech-catalog"

VAD_HEX = "0d871a800c420fdd5d1b17a3aea4296d1c39608f0ff4a9295eb76457eb1c88e6"
ASR_HEX = "9a0d81792dfea2d5f278b8a63deb3ea6e02139ce42c2301f32ea19c4f77526b7"
TTS_HEX = "c8ac3f94b6e73f137c0e7ecc9270bc8faec7a476ff799b87e48844d1d0987ac3"
RUNTIME_HEX = "0951913d94916b74bae1d192bfd1a5abf88cff6bf28eec00fd20116c1e26ae08"


def sri(digest):
    """The SRI form of a hexadecimal sha256, which is what the catalog prints."""
    return "sha256-" + base64.b64encode(bytes.fromhex(digest)).decode("ascii")

FIXTURE = (
    "const fY={id:`handy-computer/silero-vad-v6.2-gguf`,revision:`97bbd75179f535e4708bccdf61e9278b8b60dfc7`,"
    f"filename:`silero-vad-v6.2-F32.gguf`,size:1241056,sha256:`{VAD_HEX}`}};"
    "const YJ=`audio-cpp/audio.cpp-gguf`,XJ=`dac3915042a8ddfbb79f87b108214fda57e4b753`;"
    "const catalog=["
    "{id:`handy-computer/Qwen3-ASR-1.7B-gguf`,revision:`92282af1610a2db19d66f2bef1e260f5deca782d`,"
    "name:`Qwen3-ASR 1.7B`,description:`Top accuracy across languages.`,"
    f"filename:`Qwen3-ASR-1.7B-Q8_0.gguf`,size:0x823cebe0,sha256:`{ASR_HEX}`,"
    "license:`apache-2.0`,languages:[`ko`]},"
    "{id:`qwen3-tts-1.7b`,name:`Qwen3-TTS 1.7B`,description:`The most natural voices.`,"
    "file:{id:YJ,revision:XJ,filename:`Qwen3-TTS-12Hz-1.7B-CustomVoice-GGUF/qwen3-tts-12hz-1.7b-customvoice-q8_0.gguf`,"
    f"size:0xa7e8d9e0,sha256:`{TTS_HEX}`}},"
    "];"
    "const o=`t3-2026.11.30`,runtime=(e,t,n,r,i)=>({asset:e,sha256:n,library:r}),"
    's={"darwin-arm64":runtime(`macos-arm64-metal.tar.gz`,16899419,'
    f"`{RUNTIME_HEX}`,`libs/libaudiocpp.0.1.0.dylib`),"
    '"linux-x64":runtime(`linux-x64-vulkan.tar.gz`,49079881,'
    f"`{RUNTIME_HEX}`,`libs/libaudiocpp.so.0.1.0`)}};"
    "const d=l&&{id:`pingdotgg/audio.cpp`,revision:`t3-2026.11.30`,filename:l.filename};"
)


class CatalogTest(unittest.TestCase):
    def catalog(self, body):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "app.asar"
            path.write_bytes(body.encode("utf-8"))
            result = subprocess.run(
                [sys.executable, str(SCRIPT), str(path)],
                capture_output=True,
                text=True,
            )
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_reads_every_table(self):
        catalog = self.catalog(FIXTURE)
        self.assertEqual(catalog["runtimeVersion"], "t3-2026.11.30")

    def test_recognizer_carries_its_own_repository(self):
        models = self.catalog(FIXTURE)["models"]
        self.assertEqual(
            models["handy-computer/Qwen3-ASR-1.7B-gguf"],
            {
                "repository": "handy-computer/Qwen3-ASR-1.7B-gguf",
                "revision": "92282af1610a2db19d66f2bef1e260f5deca782d",
                "filename": "Qwen3-ASR-1.7B-Q8_0.gguf",
                "hash": sri(ASR_HEX),
            },
        )

    def test_nested_file_takes_the_enclosing_catalog_id(self):
        models = self.catalog(FIXTURE)["models"]
        # The repository and revision are names bound above the table, and the
        # catalog id is the row's, not the file object's.
        self.assertEqual(
            models["qwen3-tts-1.7b"],
            {
                "repository": "audio-cpp/audio.cpp-gguf",
                "revision": "dac3915042a8ddfbb79f87b108214fda57e4b753",
                "filename": "Qwen3-TTS-12Hz-1.7B-CustomVoice-GGUF/qwen3-tts-12hz-1.7b-customvoice-q8_0.gguf",
                "hash": sri(TTS_HEX),
            },
        )

    def test_standalone_record_is_its_own_name(self):
        models = self.catalog(FIXTURE)["models"]
        self.assertEqual(models["handy-computer/silero-vad-v6.2-gguf"]["filename"], "silero-vad-v6.2-F32.gguf")

    def test_runtime_table(self):
        runtimes = self.catalog(FIXTURE)["runtimes"]
        self.assertEqual(
            runtimes["darwin-arm64"],
            {
                "asset": "macos-arm64-metal.tar.gz",
                "hash": sri(RUNTIME_HEX),
                "library": "libs/libaudiocpp.0.1.0.dylib",
            },
        )
        self.assertEqual(runtimes["linux-x64"]["library"], "libs/libaudiocpp.so.0.1.0")

    def test_a_reshaped_table_prints_nothing_rather_than_a_wrong_digest(self):
        catalog = self.catalog("const catalog=[{id:`x/y`,model:{name:`z`}}];")
        self.assertIsNone(catalog["runtimeVersion"])
        self.assertEqual(catalog["models"], {})
        self.assertEqual(catalog["runtimes"], {})

    def test_refuses_no_argument(self):
        result = subprocess.run([sys.executable, str(SCRIPT)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        self.assertIn("usage:", result.stderr)


if __name__ == "__main__":
    unittest.main()
