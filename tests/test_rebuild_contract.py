import json
import re
import unittest
from collections import Counter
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
    def test_new_swift_models_are_wired_to_post_exploit_headers_and_settings(self):
        bridging = (ROOT / "lara/lara-Bridging-Header.h").read_text(encoding="utf-8")
        environment = (ROOT / "lara/app/AppEnvironment.swift").read_text(encoding="utf-8")
        callbacks = (ROOT / "lara/app/models/CFunctionCallbackRegistry.swift").read_text(encoding="utf-8")
        for header in ("po_offsets.h", "po_vfs.h", "po_sbx.h", "po_process.h", "po_apfs.h",
                       "po_decrypt.h", "po_launchd.h", "po_selftest.h"):
            with self.subTest(header=header):
                self.assertIn(header, bridging)
        # RemoteCall.h already declares struct vmshmem. po_vm.h redeclares it and is
        # only needed by Objective-C post-exploit sources, so keep it out of the PCH.
        self.assertNotIn("postexploit/po_vm.h", bridging)
        self.assertIn("@Published var settings: SettingsStore", environment)
        for trampoline in ("kernelLogTrampoline", "kernelProgressTrampoline", "kernelStatusTrampoline",
                           "decryptLogTrampoline", "decryptProgressTrampoline"):
            with self.subTest(trampoline=trampoline):
                self.assertRegex(callbacks, rf"nonisolated func {trampoline}\b")

    def test_migrated_view_calls_match_current_types(self):
        apps = (ROOT / "lara/views/tweaks/AppsView.swift").read_text(encoding="utf-8")
        passcode = (ROOT / "lara/views/tweaks/passcode/PasscodeView.swift").read_text(encoding="utf-8")
        varclean = (ROOT / "lara/views/tweaks/VarCleanView.swift").read_text(encoding="utf-8")
        system_color = (ROOT / "lara/views/tweaks/SystemColor.swift").read_text(encoding="utf-8")
        tweaks = (ROOT / "lara/views/tweaks/TweaksView.swift").read_text(encoding="utf-8")

        self.assertIn("for appName in apps", apps)
        self.assertIn("PasscodeView.matchingPasscodeImages(", passcode)
        self.assertNotIn("PasscodeThemeManager.matchingPasscodeImages(", passcode)
        self.assertNotIn("isdeleting", varclean)
        self.assertIn("return FeatureScaffold(", system_color)
        self.assertIn('destination: OTAView()', tweaks)
        self.assertIn("destination: ScreenTimeView()", tweaks)
        self.assertNotIn("ScreenTimeView(mgr:", tweaks)

    def test_async_encryption_result_uses_c_int32_and_darkboard_fails_closed(self):
        post_model = (ROOT / "lara/app/models/PostExploitModel.swift").read_text(encoding="utf-8")
        icon_manager = (ROOT / "lara/classes/tweaks/darkboard/IconThemeManager.swift").read_text(encoding="utf-8")
        self.assertIn("CheckedContinuation<Int32, Never>", post_model)
        self.assertNotIn("SantanderChown", icon_manager)
        self.assertIn("Icon theme writes are unavailable in the data-only backend.", icon_manager)

    def test_observableobject_files_import_combine(self):
        for relative_path in (
            "lara/app/models/SettingsStore.swift",
            "lara/views/fm/SantanderView.swift",
        ):
            source = (ROOT / relative_path).read_text(encoding="utf-8")
            with self.subTest(file=relative_path):
                self.assertIn("import Combine", source)

    def test_swift_source_basenames_are_unique_for_xcode_localization_outputs(self):
        names = [path.name for path in (ROOT / "lara").rglob("*.swift")]
        duplicates = sorted(name for name, count in Counter(names).items() if count > 1)
        self.assertEqual(duplicates, [], f"duplicate Swift source basenames produce duplicate Xcode outputs: {duplicates}")

    def test_system_tools_and_file_manager_use_models_and_drop_broken_sections(self):
        relative_paths = (
            "lara/views/tweaks/DecryptView.swift",
            "lara/views/tweaks/OTAView.swift",
            "lara/views/tweaks/ScreenTimeView.swift",
            "lara/views/tweaks/ToolsView.swift",
            "lara/views/fm/SantanderView.swift",
            "lara/views/fm/DirectoryView.swift",
            "lara/views/fm/FileView.swift",
            "lara/views/fm/FileInfoSheet.swift",
            "lara/views/fm/FileSystemHelpers.swift",
        )
        raw_call = re.compile(
            r"\b(?:ds_|sbx_|vfs_|apfs_|ota_|screentime_|decrypt_)\w*\s*\("
        )
        sources = {}
        for relative_path in relative_paths:
            path = ROOT / relative_path
            self.assertTrue(path.exists(), f"missing scoped source: {path}")
            source = path.read_text(encoding="utf-8")
            sources[relative_path] = source
            with self.subTest(file=relative_path):
                self.assertNotIn("laramgr", source)
                self.assertIsNone(raw_call.search(source), "raw C service call remains")

        tools = sources["lara/views/tweaks/ToolsView.swift"]
        self.assertIn("Pocket Poster", tools)
        self.assertIn("Issue Token", tools)
        for forbidden in ("Toggle ASLR", "Crash", "crashproc", "toggleaslr"):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden, tools)
        self.assertIn("Process Info", tools)
        self.assertIn("Respring", tools)

        for relative_path in (
            "lara/views/fm/SantanderView.swift",
            "lara/views/fm/FileView.swift",
        ):
            source = sources[relative_path]
            with self.subTest(file=relative_path):
                self.assertIn("FileBrowserModel", source)
                self.assertIn("app.post", source)
        directory = sources["lara/views/fm/DirectoryView.swift"]
        self.assertIn("FileBrowserModel", directory)
        self.assertIn("PostExploitModel", directory)
        helper = sources["lara/views/fm/FileSystemHelpers.swift"]
        self.assertIn("FileBrowserModel", helper)
        self.assertIn("PostExploitModel", helper)
        self.assertIn("entry.isDirectory", helper)
        self.assertNotRegex(helper, r"\.isDir\b")
        info_sheet = sources["lara/views/fm/FileInfoSheet.swift"]
        self.assertIn("AppEnvironment", info_sheet)
        self.assertIn("app.post.isVFSReady", info_sheet)
        self.assertIn("app.post.isSBXReady", info_sheet)

        decrypt = sources["lara/views/tweaks/DecryptView.swift"]
        self.assertIn("FeatureScaffold", decrypt)
        self.assertIn("isEncryptedAsync(", decrypt)
        self.assertIn("decryptAppAsync(", decrypt)
        self.assertIn("case .unknown:", decrypt)
        self.assertIn('return "Not eligible"', decrypt)
        self.assertNotRegex(decrypt, r"\bpo_is_encrypted\s*\(")
        self.assertNotRegex(decrypt, r"\bdecrypt_\w+\s*\(")

    def test_decrypt_flow_is_async_preserves_status_and_packages_an_ipa(self):
        model = (ROOT / "lara/app/models/PostExploitModel.swift").read_text(encoding="utf-8")
        decrypt = (ROOT / "lara/views/tweaks/DecryptView.swift").read_text(encoding="utf-8")

        self.assertIn("func isEncryptedAsync(", model)
        self.assertIn("func decryptAppAsync(", model)
        self.assertIn("guard token == operationGeneration, isVFSReady else { return nil }", model)
        self.assertIn("guard token == operationGeneration, isVFSReady else", model)
        self.assertIn("await app.post.isEncryptedAsync(", decrypt)
        self.assertIn("await app.post.decryptAppAsync(", decrypt)
        self.assertIn("isEncryptedAsync", decrypt)
        self.assertIn("isEncryptedAsync", model)
        self.assertRegex(decrypt, r"case 0\?:\s*status = \.unencrypted")
        self.assertIn("createZipArchive(", decrypt)
        self.assertIn('appendingPathComponent("Payload"', decrypt)
        self.assertNotIn('".ipa"', model)

    def test_file_manager_passes_browser_model_and_uses_directory_entry_contract(self):
        root_view = (ROOT / "lara/views/fm/SantanderView.swift").read_text(encoding="utf-8")
        directory = (ROOT / "lara/views/fm/DirectoryView.swift").read_text(encoding="utf-8")
        self.assertIn("app.files", root_view)
        root = root_view.split("private struct santanderroot:", 1)[1]
        self.assertIn("browser: app.files", root)
        self.assertNotIn("browser: browser", root)
        self.assertNotIn(".isDir", directory)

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

    def test_apfs_vm_decrypt_have_no_remote_call_and_use_profile_offsets(self):
        service_dir = ROOT / "lara" / "kexploit" / "postexploit"
        files = {
            name: service_dir / name
            for name in (
                "po_apfs.h", "po_apfs.m", "po_vm.h", "po_vm.m",
                "po_decrypt.h", "po_decrypt.m",
            )
        }
        for path in files.values():
            self.assertTrue(path.exists(), f"missing service file: {path}")

        apfs_header = files["po_apfs.h"].read_text(encoding="utf-8")
        apfs = files["po_apfs.m"].read_text(encoding="utf-8")
        vm_header = files["po_vm.h"].read_text(encoding="utf-8")
        vm = files["po_vm.m"].read_text(encoding="utf-8")
        decrypt_header = files["po_decrypt.h"].read_text(encoding="utf-8")
        decrypt = files["po_decrypt.m"].read_text(encoding="utf-8")

        for symbol in (
            "po_get_vnode_for_path", "po_apfs_own", "po_apfs_mod",
            "po_apfs_last_error",
        ):
            self.assertIn(symbol, apfs_header)
        self.assertIn("struct vmshmem", vm_header)
        self.assertIn("struct vmobj", vm_header)
        for symbol in (
            "vmgetobject", "vmmapremotepage", "vmmapiterateentries",
            "vmmapfindentry",
        ):
            self.assertIn(symbol, vm_header)
        for symbol in (
            "po_decrypt_log_callback_t", "po_decrypt_progress_callback_t",
            "po_decrypt_set_log_callback", "po_decrypt_set_progress_callback",
            "po_decrypt_progress", "po_is_encrypted", "po_decrypt_binary_pid",
            "po_decrypt_app", "po_decrypt_last_error",
        ):
            self.assertIn(symbol, decrypt_header)

        for name, implementation in (
            ("po_apfs.m", apfs), ("po_vm.m", vm), ("po_decrypt.m", decrypt),
        ):
            for forbidden in ("RemoteCall", "remote_", "findcachedataoff", "ThreadRop"):
                with self.subTest(file=name, forbidden=forbidden):
                    self.assertNotIn(forbidden, implementation)
        self.assertIn("po_offsets()->", apfs)
        self.assertIn("po_process", apfs)
        self.assertIn("po_offsets()->", vm)
        self.assertIn("po_offsets()->", decrypt)
        self.assertIn("po_proc_by_pid", decrypt)
        self.assertIn("po_task_for_proc", decrypt)
        self.assertIn("po_vm_map_for_task", decrypt)

    def test_decrypt_vm_and_output_failure_paths_release_and_rollback(self):
        service_dir = ROOT / "lara" / "kexploit" / "postexploit"
        decrypt = (service_dir / "po_decrypt.m").read_text(encoding="utf-8")
        vm = (service_dir / "po_vm.m").read_text(encoding="utf-8")

        self.assertIn("context->ncmds = commandCount", decrypt)
        self.assertIn("mach_port_deallocate", decrypt)
        self.assertIn("mach_port_deallocate", vm)
        for field in ("oldRaw", "oldAlias"):
            self.assertIn(field, vm)
        self.assertIn("rollback", vm.lower())
        self.assertIn("rename(", decrypt)
        self.assertIn("mkstemp(", decrypt)
        self.assertIn("fsync(", decrypt)
        self.assertIn("close(", decrypt)
        self.assertNotIn("O_TRUNC", decrypt)

    def test_launchd_and_selftest_are_vfs_only_and_receipt_contract(self):
        service_dir = ROOT / "lara" / "kexploit" / "postexploit"
        launchd_header = service_dir / "po_launchd.h"
        launchd_impl = service_dir / "po_launchd.m"
        selftest_header = service_dir / "po_selftest.h"
        selftest_impl = service_dir / "po_selftest.m"
        for path in (launchd_header, launchd_impl, selftest_header, selftest_impl):
            self.assertTrue(path.exists(), f"missing Task 7 service file: {path}")

        launchd_api = launchd_header.read_text(encoding="utf-8")
        launchd = launchd_impl.read_text(encoding="utf-8")
        selftest_api = selftest_header.read_text(encoding="utf-8")
        selftest = selftest_impl.read_text(encoding="utf-8")

        for symbol in (
            "po_ota_set_disabled", "po_screentime_disable",
            "po_screentime_enable", "po_launchd_last_error",
        ):
            self.assertIn(symbol, launchd_api)
        self.assertIn("po_run_selftest", selftest_api)
        for forbidden in ("RemoteCall", "RemoteArbCall", "kill(", "SIGKILL"):
            with self.subTest(file="po_launchd.m", forbidden=forbidden):
                self.assertNotIn(forbidden, launchd)
        self.assertIn("po_vfs_overwrite_file", launchd)
        self.assertIn("po_vfs_read", launchd)
        self.assertIn("disabled.plist", launchd)
        self.assertIn("NSTemporaryDirectory", launchd)
        for token in ("verify", "restore"):
            self.assertIn(token, launchd.lower())

        self.assertIn("receipt_path", selftest)
        for key in ("schema", "profile", "machine", "build", "timestamp",
                    "checks", "passed"):
            with self.subTest(receipt_key=key):
                self.assertIn(f'"{key}"', selftest)
        for name in ("kernel", "process", "vfs", "apfs", "decrypt", "sbx",
                     "launchd"):
            with self.subTest(check=name):
                self.assertIn(f'"{name}"', selftest)
        self.assertIn("NSJSONSerialization", selftest)
        self.assertTrue(
            "atomically:YES" in selftest or "NSDataWritingAtomic" in selftest,
            "receipt and temporary fixture writes must be atomic",
        )
        self.assertIn("NSTemporaryDirectory", selftest)
        self.assertNotIn("po_vfs_overwrite_file", selftest)
        self.assertNotIn("po_ota_set_disabled", selftest)
        self.assertIn("receipt_path", selftest)
        self.assertNotIn("po_decrypt_app", selftest)
        self.assertIn("po_decrypt_binary_pid", selftest)
        self.assertIn("getpid()", selftest)
        self.assertIn("mmap(", selftest)
        self.assertIn("munmap(", selftest)
        self.assertIn("cryptid", selftest)
        self.assertIn("unlink(", selftest)
        self.assertIn("close(", selftest)
        self.assertNotIn('run_check(@"decrypt", false', selftest)


    def test_swift_models_define_required_types_and_avoid_laramgr(self):
        model_dir = ROOT / "lara" / "app" / "models"
        expected = {
            "KernelSessionModel.swift": ("KernelStage", "KernelSessionModel", "onTeardown", "po_offsets_init_from_profile", "ds_request_cancel", "ds_fini"),
            "PostExploitModel.swift": ("SystemInitMode", "StageState", "PostExploitCapability", "OperationResult", "DirectoryEntry", "PostExploitModel", "setDecryptCallbacks", "decryptProgress", "po_vfs_", "po_sbx_", "po_apfs_", "po_decrypt_", "po_launchd_"),
            "FileBrowserModel.swift": ("FileBrowserModel", "listDirectory", "readFile", "writeFile", "overwriteFile", "zeroFile"),
            "FeatureCatalog.swift": ("FeatureDescriptor", "FeatureScreen", "FeatureCatalog", "visibleFeatures", "verification:"),
            "FeatureVerificationStore.swift": ("FeatureVerificationStore", "verifiedProfileIDs", "isVerified", "features.json"),
            "LogStore.swift": ("LogStore", "func log(", "func clear(", "var logs:"),
            "SettingsStore.swift": ("SettingsStore", "selectedMethod", "logsdisplaymode", "loggerNoBS", "keepAlive", "appLanguage"),
        }
        for name, tokens in expected.items():
            path = model_dir / name
            self.assertTrue(path.exists(), f"missing Swift model: {path}")
            source = path.read_text(encoding="utf-8")
            self.assertNotIn("laramgr.shared", source)
            for token in tokens:
                with self.subTest(file=name, token=token):
                    self.assertIn(token, source)

        environment_path = ROOT / "lara" / "app" / "AppEnvironment.swift"
        self.assertTrue(environment_path.exists(), f"missing AppEnvironment: {environment_path}")
        environment = environment_path.read_text(encoding="utf-8")
        for token in ("AppEnvironment", "let kernel:", "let post:", "let files:", "let logs:", "@Published var settings:", "let catalog:", "onTeardown", "post?.reset()", "handleScenePhase"):
            with self.subTest(environment_token=token):
                self.assertIn(token, environment)
        self.assertNotIn("laramgr.shared", environment)


    def test_model_lifecycle_resets_readiness_and_gates_blocking_operations(self):
        models = ROOT / "lara" / "app" / "models"
        kernel = (models / "KernelSessionModel.swift").read_text(encoding="utf-8")
        post = (models / "PostExploitModel.swift").read_text(encoding="utf-8")
        environment = (ROOT / "lara" / "app" / "AppEnvironment.swift").read_text(encoding="utf-8")
        self.assertLess(kernel.index("offsets_init()"), kernel.index("po_offsets_init_from_profile()"))
        self.assertIn("workQueue.async", kernel)
        self.assertIn("ds_fini()", kernel)
        self.assertIn("kernelBase = 0", kernel)
        self.assertIn("kernelSlide = 0", kernel)
        self.assertIn("shouldReinitializeOnForeground", kernel)
        self.assertIn("capabilities = []", post)
        self.assertIn("vfsState = .notStarted", post)
        self.assertIn("sbxState = .notStarted", post)
        self.assertIn("isVFSReady else", post)
        self.assertIn("workQueue.sync", post)
        self.assertIn("operationGeneration", post)
        self.assertGreaterEqual(post.count("guard token == self.operationGeneration else { return }"), 2)
        for initializer, nextMethod in (("initializeVFS", "escapeSandbox"), ("escapeSandbox", "reset")):
            body = post.split(f"func {initializer}(", 1)[1].split(f"\n    func {nextMethod}(", 1)[0]
            self.assertIn("let token = operationGeneration", body)
            self.assertLess(body.index("guard token == self.operationGeneration else { return }"), body.index("completion?(ok)"))
        self.assertIn("clearDecryptHandlers()", post)
        self.assertIn("decryptLogHandler = nil", post)
        self.assertIn("decryptProgressHandler = nil", post)
        self.assertIn("kernel.onTeardown", environment)
        self.assertIn("post?.reset()", environment)


    def test_feature_visibility_requires_exact_profile_and_all_capabilities(self):
        store = (ROOT / "lara" / "app" / "models" / "FeatureVerificationStore.swift").read_text(encoding="utf-8")
        catalog = (ROOT / "lara" / "app" / "models" / "FeatureCatalog.swift").read_text(encoding="utf-8")
        self.assertIn("verifiedProfiles", store)
        self.assertIn("return []", store)
        self.assertIn("isVerified(featureID:", catalog)
        self.assertIn("requirements.isSubset(of: capabilities)", catalog)
        descriptor_ids = re.findall(r'\.init\(id: "([^"]+)"', catalog)
        self.assertEqual(sorted(descriptor_ids), sorted(KEPT_FEATURE_IDS))

        post = (ROOT / "lara" / "app" / "models" / "PostExploitModel.swift").read_text(encoding="utf-8")
        encrypted = post.split("func isEncrypted(", 1)[1].split("\n    func decryptBinary", 1)[0]
        self.assertIn("if result >= 0", encrypted)
        self.assertIn("return result > 0", encrypted)
        self.assertNotIn("return result != 0", encrypted)
        self.assertIn("func refreshLaunchdCapability()", post)
        self.assertIn("if isVFSReady && isSBXReady", post)
        self.assertGreaterEqual(post.count("refreshLaunchdCapability()"), 3)
        for method in ("setOTADisabled", "screenTimeDisable", "screenTimeEnable"):
            body = post.split(f"func {method}(", 1)[1].split("\n    }", 1)[0]
            self.assertIn("guard isVFSReady, isSBXReady", body, method)

    def test_model_messages_are_localized_in_all_supported_languages(self):
        keys = (
            "VFS prerequisite is not ready", "SBX prerequisite is not ready",
            "Unable to read property list", "Unable to serialize property list",
            "Written", "Overwritten", "Decrypted", "VFS initialization failed",
            "Sandbox initialization failed", "Pocket Poster container hashes updated",
            "Required Apple app container was not found",
            "Install Pocket Poster or LiveContainer first",
            "VFS is not ready or directory listing failed",
            "Unable to read material file.",
            "Failed to read MobileGestalt.",
            "Detection only. No deletion action is exposed.",
            "Failed to read original passcode image", "Process Info",
            "Sandbox Token Tools", "Token issued.", "Pocket Poster",
            "Updates the disabled.plist through VFS. A reboot is required for changes to take effect.",
            "Select optional daemons. ScreenTimeAgent and UsageTrackingAgent are the minimum required.",
        )
        for locale in ("en", "zh-Hans", "zh-Hant"):
            table = (ROOT / "lara" / f"{locale}.lproj" / "Localizable.strings").read_text(encoding="utf-8-sig")
            for key in keys:
                with self.subTest(locale=locale, key=key):
                    self.assertRegex(table, r'(?m)^"' + re.escape(key) + r'"\s*=\s*".+";', msg=f"missing {key} in {locale}")

    def test_c_callback_registrations_use_noncapturing_trampolines(self):
        models = ROOT / "lara" / "app" / "models"
        kernel = (models / "KernelSessionModel.swift").read_text(encoding="utf-8")
        post = (models / "PostExploitModel.swift").read_text(encoding="utf-8")
        trampolines = (models / "CFunctionCallbackRegistry.swift").read_text(encoding="utf-8")
        self.assertIn("func kernelLogTrampoline(", trampolines)
        self.assertIn("func kernelProgressTrampoline(", trampolines)
        self.assertIn("func kernelStatusTrampoline(", trampolines)
        self.assertIn("func decryptLogTrampoline(", trampolines)
        self.assertIn("func decryptProgressTrampoline(", trampolines)
        self.assertIn("ds_set_log_callback(kernelLogTrampoline)", kernel)
        self.assertIn("ds_set_progress_callback(kernelProgressTrampoline)", kernel)
        self.assertIn("ds_set_status_callback(kernelStatusTrampoline)", kernel)
        self.assertIn("po_decrypt_set_log_callback(decryptLogTrampoline)", post)
        self.assertIn("po_decrypt_set_progress_callback(decryptProgressTrampoline)", post)
        for source in (kernel, post):
            for forbidden in (
                "ds_set_log_callback {", "ds_set_progress_callback {",
                "ds_set_status_callback {", "po_decrypt_set_log_callback {",
                "po_decrypt_set_progress_callback {",
            ):
                self.assertNotIn(forbidden, source)
        self.assertIn("[weak self]", kernel)
        self.assertIn("[weak self]", post)
        self.assertIn("clearKernelHandlers", kernel)
        self.assertIn("func clearDecryptHandlers()", trampolines)
        self.assertIn("CFunctionCallbackRegistry.shared.clearDecryptHandlers()", post)

    def test_pbxproj_bundles_verification_manifest(self):
        project = (ROOT / "lara.xcodeproj" / "project.pbxproj").read_text(encoding="utf-8")
        self.assertIn("features.json", project)
        resources = project.split("/* Begin PBXResourcesBuildPhase section */", 1)[1].split("/* End PBXResourcesBuildPhase section */", 1)[0]
        self.assertIn("features.json", resources)

    def test_new_shell_has_four_tabs_settings_and_feature_scaffold(self):
        app_dir = ROOT / "lara" / "app"
        shell_files = (
            "AppShellView.swift", "DashboardView.swift", "FeatureCatalogView.swift",
            "FeatureScaffold.swift", "AppSettingsScreen.swift", "AppLogsScreen.swift",
        )
        sources = {}
        for name in shell_files:
            path = app_dir / name
            self.assertTrue(path.exists(), f"missing shell view: {path}")
            sources[name] = path.read_text(encoding="utf-8")

        shell = sources["AppShellView.swift"]
        self.assertIn("TabView", shell)
        for tab in ("Status", "Features", "Files", "Logs"):
            with self.subTest(tab=tab):
                self.assertIn(f'"{tab}"', shell)
        self.assertIn(".sheet(", shell)

        dashboard = sources["DashboardView.swift"]
        for action in ("Run Exploit", "Retry Exploit", "Initialize System", "Respring", "Settings"):
            with self.subTest(action=action):
                self.assertIn(action, dashboard)
        self.assertIn('app.settings.logsdisplaymode == "toolbar"', dashboard)
        self.assertIn('app.settings.logsdisplaymode == "content"', dashboard)
        self.assertIn("showingLogsSheet", dashboard)

        scaffold = sources["FeatureScaffold.swift"]
        for token in ("requirements", "Prerequisite", "capabilities", "StageState"):
            with self.subTest(scaffold_token=token):
                self.assertIn(token, scaffold)

        settings = sources["AppSettingsScreen.swift"]
        for forbidden in ("RemoteCall", "stashKRW", "OffsetManagement", "Modify Offsets"):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden, settings)
        for setting in ("selectedMethod", "appLanguage", "keepAlive", "loggerNoBS",
                        "showFMInTabs", "selectedFMAppsDisplayMode", "fmRecursiveSearch",
                        "importKernelcache", "clearKernelcache"):
            with self.subTest(setting=setting):
                self.assertIn(setting, settings)

        logs = sources["AppLogsScreen.swift"]
        for token in ("searchable", "UIPasteboard", "clear()", "ShareLink"):
            with self.subTest(logs_token=token):
                self.assertIn(token, logs)

        for name, source in sources.items():
            with self.subTest(shell_file=name):
                self.assertNotIn("laramgr", source)

        app_entry = (ROOT / "lara" / "lara.swift").read_text(encoding="utf-8")
        for token in ("lara_autorun.log", "freopen(", "gAutorunMode = isAutorun"):
            with self.subTest(app_entry_token=token):
                self.assertIn(token, app_entry)

    def test_kept_tweak_views_do_not_reference_laramgr_or_raw_c(self):
        relative_paths = (
            "lara/views/tweaks/sbcustomizer/SpringBoardView.swift",
            "lara/views/tweaks/sbcustomizer/SBCustomizerHandler.swift",
            "lara/views/tweaks/liquidglass/LiquidGlassView.swift",
            "lara/views/tweaks/passcode/PasscodeView.swift",
            "lara/views/tweaks/passcode/PasscodeRepoView.swift",
            "lara/views/tweaks/passcode/PasscodeExploreView.swift",
            "lara/views/tweaks/CardView.swift",
            "lara/views/tweaks/FontPicker.swift",
            "lara/views/tweaks/SystemColor.swift",
            "lara/views/tweaks/dirtyZero/dirtyZeroView.swift",
            "lara/views/tweaks/ShowHiddenIconsView.swift",
            "lara/views/tweaks/mobilegestalt/GestaltView.swift",
            "lara/views/tweaks/mobilegestalt/GestaltFileView.swift",
            "lara/views/tweaks/VarCleanView.swift",
            "lara/views/tweaks/AppsView.swift",
            "lara/views/tweaks/WhitelistView.swift",
        )
        raw_call = re.compile(
            r"\b(?:ds_|vfs_|sbx_|apfs_|ota_|screentime_|decrypt_)\w*\s*\("
        )
        for relative_path in relative_paths:
            path = ROOT / relative_path
            self.assertTrue(path.exists(), f"missing kept tweak source: {path}")
            source = path.read_text(encoding="utf-8")
            with self.subTest(file=relative_path):
                self.assertNotIn("laramgr", source)
                self.assertIsNone(raw_call.search(source), "raw C service call remains")
                self.assertTrue(
                    "FeatureScaffold(" in source
                    or "FeatureScreen." in source
                    or "app.post." in source
                    or "post." in source,
                    "view must use the feature scaffold or post-exploit model",
                )
        for helper_path in (
            "lara/views/tweaks/liquidglass/LiquidGlassPreview.swift",
            "lara/classes/tweaks/passcode/PasscodeGalleryManager.swift",
            "lara/views/tweaks/dirtyZero/dirtyZeroTweakArray.swift",
            "lara/classes/zipmgr.swift",
        ):
            source = (ROOT / helper_path).read_text(encoding="utf-8")
            with self.subTest(helper=helper_path):
                self.assertNotIn("laramgr", source)
                self.assertIsNone(raw_call.search(source), "raw C service call remains")

    def test_passcode_backup_failure_prevents_theme_overwrite(self):
        source = (ROOT / "lara" / "views" / "tweaks" / "passcode" / "PasscodeView.swift").read_text(encoding="utf-8")
        backup = source.split("func backupIfNeeded", 1)[1].split("\n    func restoreBackup(", 1)[0]
        apply = source.split("func applyImage", 1)[1].split("\n    private func backupURLFor(", 1)[0]

        self.assertIn("throws", backup.split("{", 1)[0])
        self.assertIn("await post.readFileAsync(", backup)
        self.assertIn("try data.write(to: backupURL, options: .atomic)", backup)
        self.assertIn("try await backupIfNeeded(", apply)
        self.assertLess(apply.index("try await backupIfNeeded("), apply.index("overwriteFileAsync("))
        self.assertNotIn("try? data.write", backup)

    def test_feature_scaffold_renders_ready_content_outside_list(self):
        source = (ROOT / "lara" / "app" / "FeatureScaffold.swift").read_text(encoding="utf-8")
        body = source.split("var body: some View {", 1)[1].split("\n    private var prerequisiteActionTitle", 1)[0]

        prerequisite_branch = body.split("if !missingRequirements.isEmpty", 1)[1].split("} else {", 1)[0]
        ready_branch = body.split("} else {", 1)[1]
        self.assertIn("List {", prerequisite_branch)
        self.assertIn("content()", ready_branch)
        self.assertNotIn("List {", ready_branch)

    def test_passcode_matching_scan_runs_on_worker_with_actor_safe_model_access(self):
        source = (ROOT / "lara" / "views" / "tweaks" / "passcode" / "PasscodeView.swift").read_text(encoding="utf-8")
        model = (ROOT / "lara" / "app" / "models" / "PostExploitModel.swift").read_text(encoding="utf-8")
        self.assertIn("Task.detached", source)
        self.assertIn("matchingPasscodeImages(basePath:", source)
        self.assertNotIn("MainActor.run", source)
        for operation in ("listDirectory", "readFile", "overwriteFile"):
            self.assertRegex(model, rf"func {operation}Async\(")
            method = model.split(f"func {operation}Async(", 1)[1].split("\n    func ", 1)[0]
            self.assertIn("guard isVFSReady", method)
            self.assertIn("workQueue.async", method)
            self.assertIn("withCheckedContinuation", method)
            self.assertIn("await post." + operation + "Async(", source)
        self.assertIn("await post.listDirectoryAsync(path:", source)
        self.assertIn("await post.readFileAsync(path:", source)
        self.assertIn("await post.overwriteFileAsync(target:", source)
        self.assertIn("try await passcodeThemeManager.applyImage(", source)
        self.assertIn("try await passcodeThemeManager.restoreAll(", source)
        self.assertIn("try await backupIfNeeded(", source)


if __name__ == "__main__":
    unittest.main()
