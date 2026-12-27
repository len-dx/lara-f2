import json
import re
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

    def test_offsets_service_declares_all_fields_and_no_legacy_macros(self):
        offsets_dir = ROOT / "lara" / "kexploit" / "postexploit"
        header_path = offsets_dir / "po_offsets.h"
        implementation_path = offsets_dir / "po_offsets.m"
        self.assertTrue(header_path.exists(), f"missing offsets header: {header_path}")
        self.assertTrue(
            implementation_path.exists(),
            f"missing offsets implementation: {implementation_path}",
        )

        header = header_path.read_text(encoding="utf-8")
        implementation = implementation_path.read_text(encoding="utf-8")
        fields = (
            "proc_proc_ro", "proc_pid", "proc_name", "proc_list_next", "proc_fd",
            "proc_flag", "proc_ro_task", "proc_ro_ucred", "ucred_label",
            "label_sandbox", "sandbox_ext_set", "sandbox_ext_data",
            "sandbox_ext_datalen", "vnode_type", "vnode_name", "vnode_parent",
            "vnode_mount", "vnode_data", "vnode_ncchildren", "vnode_nclinks",
            "vnode_ubc", "namecache_next", "namecache_prev", "namecache_dvp",
            "namecache_vp", "namecache_name", "vm_map_hdr", "vm_header_first",
            "vm_header_nentries", "vm_entry_next", "vm_entry_start",
            "vm_entry_end", "vm_entry_flags", "task_itk_space", "task_map",
            "task_threads_next", "task_exc_guard", "ipc_space_table",
            "ipc_entry_object", "ipc_entry_size",
        )
        self.assertIn("LaraStructureOffsets", header)
        for field in fields:
            with self.subTest(field=field):
                self.assertIn(field, header)
        self.assertIn("po_offsets_init_from_profile", header)
        self.assertIn("po_offsets_validate", header)

        self.assertTrue(
            "lara_profile_is_kptr" in implementation
            or "off_proc_p_proc_ro" in implementation,
            "offset implementation must consume signed profile state",
        )
        for prefix in ("OV_", "ONC_", "OP_", "OFF_"):
            self.assertNotIn(f"#define {prefix}", implementation)
        self.assertIn("const uint32_t values[]", implementation)
        self.assertNotIn("(const uint32_t *)&gStructureOffsets", implementation)
        for field in fields:
            with self.subTest(validated_field=field):
                self.assertIn(f"gStructureOffsets.{field}", implementation)

    def test_process_service_is_profile_driven_and_removes_socket_recovery(self):
        process_dir = ROOT / "lara" / "kexploit" / "postexploit"
        header_path = process_dir / "po_process.h"
        implementation_path = process_dir / "po_process.m"
        self.assertTrue(header_path.exists(), f"missing process header: {header_path}")
        self.assertTrue(
            implementation_path.exists(),
            f"missing process implementation: {implementation_path}",
        )

        header = header_path.read_text(encoding="utf-8")
        implementation = implementation_path.read_text(encoding="utf-8")
        symbols = (
            "po_self_proc", "po_self_task", "po_proc_by_pid", "po_proc_by_name",
            "po_task_for_proc", "po_vm_map_for_task", "po_ipc_space_for_task",
            "po_proc_entry_t", "po_list_processes", "po_free_processes",
            "po_process_last_error",
        )
        for symbol in symbols:
            with self.subTest(symbol=symbol):
                self.assertIn(symbol, header)

        for forbidden in ("ds_get_rw_socket_pcb", "procbyidsock", "hardcoded"):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden, implementation.lower())
        self.assertIn("po_offsets()", implementation)
        self.assertIn("ksym(", implementation)
        self.assertTrue(
            "1024" in implementation or "4096" in implementation,
            "process walks must have a finite bound",
        )

    def test_vfs_service_fails_closed_and_has_no_xpf_or_legacy_macro(self):
        vfs_dir = ROOT / "lara" / "kexploit" / "postexploit"
        header_path = vfs_dir / "po_vfs.h"
        implementation_path = vfs_dir / "po_vfs.m"
        self.assertTrue(header_path.exists(), f"missing VFS header: {header_path}")
        self.assertTrue(
            implementation_path.exists(),
            f"missing VFS implementation: {implementation_path}",
        )

        header = header_path.read_text(encoding="utf-8")
        implementation = implementation_path.read_text(encoding="utf-8")
        symbols = (
            "po_vfs_entry_t", "po_vfs_log_callback_t",
            "po_vfs_progress_callback_t", "po_vfs_set_log_callback",
            "po_vfs_set_progress_callback", "po_vfs_init", "po_vfs_is_ready",
            "po_vfs_listdir", "po_vfs_freelisting", "po_vfs_read",
            "po_vfs_write", "po_vfs_filesize", "po_vfs_overwrite_file",
            "po_vfs_overwrite_bytes", "po_vfs_zero_file", "po_vfs_zero_page",
            "po_vfs_last_error",
        )
        for symbol in symbols:
            with self.subTest(symbol=symbol):
                self.assertIn(symbol, header)

        for forbidden in (
            "xpf.h", "#define OV_", "#define ONC_", "#define OP_",
            "#define OFF_", "resolvekernoffsets", "dlkcache",
        ):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden, implementation)

        self.assertIn('ksym("rootvnode")', implementation)
        self.assertIn("po_offsets()", implementation)
        self.assertIn("po_offsets_validate", implementation)
        self.assertIn("krw_", implementation)
        self.assertIn("lara_profile_is_kernel_va", implementation)
        self.assertNotIn("0xfffffe0000000000", implementation)
        self.assertNotIn("0xffff800000000000", implementation)
        for function in (
            "po_vfs_listdir", "po_vfs_read", "po_vfs_write",
            "po_vfs_filesize", "po_vfs_overwrite_file",
            "po_vfs_overwrite_bytes", "po_vfs_zero_file", "po_vfs_zero_page",
        ):
            with self.subTest(guarded_function=function):
                match = re.search(
                    r"\n(?:int64_t|int|bool|void)\s+" + re.escape(function) + r"\(",
                    implementation,
                )
                self.assertIsNotNone(match, f"missing definition for {function}")
                body = implementation[match.end():].split("\n}", 1)[0]
                self.assertIn("operation_ready(", body)
        self.assertIn("po_vfs_is_ready()", implementation)
        self.assertIn("po_offsets_validate", implementation)
        init_body = implementation.split("po_vfs_init(", 1)[1].split("\n}", 1)[0]
        self.assertIn('ksym("rootvnode")', init_body)
        self.assertIn("offsets_ready()", init_body)

    def test_sbx_service_removes_elevate_and_remote_call(self):
        sbx_dir = ROOT / "lara" / "kexploit" / "postexploit"
        header_path = sbx_dir / "po_sbx.h"
        implementation_path = sbx_dir / "po_sbx.m"
        self.assertTrue(header_path.exists(), f"missing sandbox header: {header_path}")
        self.assertTrue(
            implementation_path.exists(),
            f"missing sandbox implementation: {implementation_path}",
        )

        header = header_path.read_text(encoding="utf-8")
        implementation = implementation_path.read_text(encoding="utf-8")
        for symbol in (
            "po_sbx_escape", "po_sbx_set_log_callback", "po_sbx_get_token",
            "po_sbx_copy_token", "po_sbx_issue_token", "po_sbx_free_string",
            "po_sbx_last_error",
        ):
            with self.subTest(symbol=symbol):
                self.assertIn(symbol, header)

        for forbidden in (
            "sbx_elevate", "RemoteCall", "#define OFF_PROC_",
            "#define OFF_UCRED_", "#define OFF_LABEL_", "#define OFF_SANDBOX_",
            "#define OFF_EXT_",
        ):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden, implementation)
        self.assertIn("po_offsets()->", implementation)
        self.assertIn("po_self_proc()", implementation)

    def test_sbx_node_offsets_live_in_audited_layout_and_allow_zero_next(self):
        offsets_dir = ROOT / "lara" / "kexploit" / "postexploit"
        header = (offsets_dir / "po_offsets.h").read_text(encoding="utf-8")
        offsets = (offsets_dir / "po_offsets.m").read_text(encoding="utf-8")
        sbx = (offsets_dir / "po_sbx.m").read_text(encoding="utf-8")

        for field in ("sbx_node_next", "sbx_node_extension", "sbx_node_class"):
            with self.subTest(field=field):
                self.assertIn(field, header)
                self.assertIn(f".{field} =", offsets)
                self.assertIn(f"po_offsets()->{field}", sbx)
        self.assertIn(".sbx_node_next = 0", offsets)
        self.assertIn("sbx_node_next != 0", offsets)
        self.assertIn("known zero", offsets.lower())
        for hardcoded in (
            "PO_SBX_NODE_NEXT", "PO_SBX_NODE_EXTENSION", "PO_SBX_NODE_CLASS",
        ):
            with self.subTest(hardcoded=hardcoded):
                self.assertNotIn(hardcoded, sbx)
        self.assertIn("po_sbx_escape_state_is_valid", sbx)
        self.assertNotIn("gEscaped", sbx)


if __name__ == "__main__":
    unittest.main()
