import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
KEPT_FEATURE_IDS = [
    "core.kernel", "core.vfs", "core.sbx", "core.system_init", "core.respring",
    "tool.process_info", "tool.sandbox_tokens", "tool.pocket_poster", "tool.kernelcache",
    "files.namecache_manager", "files.apfs", "files.decrypt",
    "tweak.springboard_customizer", "tweak.liquid_glass", "tweak.passcode_theme",
    "tweak.card_overwrite", "tweak.app_bypass", "tweak.unblacklist",
    "tweak.show_hidden_icons", "tweak.mobilegestalt", "tweak.font_overwrite",
    "tweak.systemcolor", "tweak.dirtyzero", "tweak.varclean",
    "tweak.custom_overwrite", "tweak.ota_updates", "tweak.screen_time",
]
DROPPED_FEATURE_IDS = ["remote.remotecall", "tweak.jit", "tweak.darkboard",
    "tool.panic", "tool.aslr_toggle", "tool.crasher", "tool.stash_krw", "tool.manual_offsets"]


class RebuildContractTests(unittest.TestCase):
    def test_manifest_has_exact_kept_features_and_no_dropped_features(self):
        manifest_path = ROOT / "docs" / "verification" / "features.json"
        self.assertTrue(manifest_path.exists(), f"missing manifest: {manifest_path}")

        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        self.assertEqual(manifest.get("schema"), 1)

        features = manifest.get("features")
        self.assertIsInstance(features, list)

        ids = [entry["id"] for entry in features]
        self.assertEqual(len(ids), len(set(ids)), "duplicate feature ids")
        self.assertEqual(sorted(ids), sorted(KEPT_FEATURE_IDS))

        for entry in features:
            for key in ("id", "title", "category", "requirements", "verifiedProfiles"):
                self.assertIn(key, entry, f"feature {entry.get('id')} missing {key}")
            self.assertIsInstance(entry["title"], str)
            self.assertTrue(entry["title"])
            self.assertIn(entry["category"], ("core", "files", "tweaks", "tools"))
            self.assertIsInstance(entry["requirements"], list)
            self.assertIsInstance(entry["verifiedProfiles"], list)

        for dropped_id in DROPPED_FEATURE_IDS:
            self.assertNotIn(dropped_id, ids)


if __name__ == "__main__":
    unittest.main()
