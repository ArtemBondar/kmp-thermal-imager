import importlib.util
import tempfile
import unittest
import zipfile
from pathlib import Path

MODULE = Path(__file__).resolve().parents[1] / "scripts" / "apk_inventory.py"
spec = importlib.util.spec_from_file_location("apk_inventory", MODULE)
apk_inventory = importlib.util.module_from_spec(spec)
spec.loader.exec_module(apk_inventory)


class InventoryTest(unittest.TestCase):
    def test_synthetic_archive_inventory_is_sorted_and_does_not_claim_reference(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "sample.apk"
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr("lib/arm64-v8a/example.so", b"synthetic")
                archive.writestr("classes.dex", b"fixture")
            result = apk_inventory.inventory(path)
            self.assertFalse(result["matches_specification_sha256"])
            self.assertEqual([entry["name"] for entry in result["entries"]],
                             ["classes.dex", "lib/arm64-v8a/example.so"])
            self.assertEqual(result["entries"][0]["size"], 7)

    def test_invalid_archive_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "bad.apk"
            path.write_bytes(b"not a zip")
            with self.assertRaises(zipfile.BadZipFile):
                apk_inventory.inventory(path)


if __name__ == "__main__":
    unittest.main()
