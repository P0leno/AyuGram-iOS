import json
import sys
import tempfile
import unittest
from pathlib import Path

SDK_DIR = Path(__file__).resolve().parents[2] / "Swiftgram" / "SGPlugins" / "PythonSDK"
sys.path.insert(0, str(SDK_DIR))

import _ayu_runtime_host  # noqa: E402
from markdown_utils import parse_markdown  # noqa: E402


class TestExteraCompatSDK(unittest.TestCase):
    def setUp(self) -> None:
        self.backend = _ayu_runtime_host._DefaultFallbackNativeBackend()
        _ayu_runtime_host.set_native_backend(self.backend)
        _ayu_runtime_host.reset_host_state()

    def tearDown(self) -> None:
        _ayu_runtime_host.reset_host_state()
        _ayu_runtime_host.set_native_backend(None)

    def _write_plugin(self, tmp_dir: Path, filename: str, source: str) -> Path:
        path = tmp_dir / filename
        path.write_text(source, encoding="utf-8")
        return path

    def test_markdown_utf16_offsets_with_emoji(self) -> None:
        parsed = parse_markdown("👋 **hi** __you__ `c` [tap](https://example.com) ||secret||")
        self.assertEqual(parsed.text, "👋 hi you c tap secret")
        # 👋 is 2 UTF-16 code units + space = offset 3
        self.assertEqual(parsed.raw_entities[0], {"type": "bold", "offset": 3, "length": 2})
        self.assertEqual(parsed.raw_entities[1], {"type": "italic", "offset": 6, "length": 3})
        self.assertEqual(parsed.raw_entities[2], {"type": "code", "offset": 10, "length": 1})
        self.assertEqual(
            parsed.raw_entities[3],
            {"type": "text_url", "offset": 12, "length": 3, "url": "https://example.com"},
        )
        self.assertEqual(parsed.raw_entities[4], {"type": "spoiler", "offset": 16, "length": 6})

    def test_pure_python_plugin_lifecycle_settings_and_hooks(self) -> None:
        plugin_src = """
from base_plugin import BasePlugin, HookResult, HookStrategy
from ui.settings import Header, Switch, Input, Selector, Text, Divider
from ui.bulletin import BulletinHelper
from ui.alert import AlertDialogBuilder
import client_utils

__id__ = "echo_ext"
__name__ = "Echo Ex"
__author__ = "Tester"
__version__ = "2.1"
__description__ = "Rewrites .ping and uppercases with setting"

class EchoExPlugin(BasePlugin):
    def on_plugin_load(self):
        self.add_on_send_message_hook(priority=10)
        self.add_hook("receive_message")
        self.unloaded = False
        self.changed = []

    def on_plugin_unload(self):
        self.unloaded = True

    def _on_prefix_change(self, val):
        self.changed.append(("prefix", val))

    def _on_test_click(self, _view=None):
        BulletinHelper.show_success("Clicked!")
        AlertDialogBuilder().set_title("Info").set_message("Done").set_positive_button("OK", lambda: self.set_setting("acked", True)).show()

    def create_settings(self):
        return [
            Header("General"),
            Switch(key="enabled", text="Enable rewrite", default=True, subtext="Active in chats"),
            Input(key="prefix", text="Prefix", default="[bot] ", on_change=self._on_prefix_change),
            Selector(key="mode", text="Mode", items=["Normal", "Loud"], default=0),
            Text(text="Run Action", accent=True, on_click=self._on_test_click),
            Divider("Footer"),
        ]

    def on_setting_changed(self, key, value):
        self.changed.append((key, value))

    def on_send_message_hook(self, account, params):
        if not self.get_setting("enabled", True):
            return HookResult(strategy=HookStrategy.DEFAULT)
        msg = params.message or ""
        if msg == ".cancel":
            return HookResult(strategy=HookStrategy.CANCEL)
        if msg.startswith(".ping"):
            res = client_utils.send_request("help.getAppConfig", {"x": 1})
            self.log(f"ping config={res.get('ok')}")
            params.message = self.get_setting("prefix", "[bot] ") + "PONG!"
            return HookResult(strategy=HookStrategy.MODIFY_FINAL, params=params)
        return HookResult(strategy=HookStrategy.DEFAULT)

    def on_update_hook(self, update_name, account, update):
        if update.text == "auto":
            client_utils.send_message({"peer_id": update.peer_id, "message": "auto-reply"})
        return HookResult(strategy=HookStrategy.DEFAULT)
"""
        with tempfile.TemporaryDirectory() as tmp:
            p = self._write_plugin(Path(tmp), "echo_ext.plugin", plugin_src)
            load_res = _ayu_runtime_host.load_plugin("echo_ext", str(p))
            self.assertTrue(load_res["ok"], load_res)
            self.assertFalse(load_res["incompatible"])
            self.assertTrue(load_res["has_settings"])
            self.assertEqual(load_res["metadata"]["name"], "Echo Ex")

            schema_resp = json.loads(
                _ayu_runtime_host.dispatch_json("export_settings_schema", json.dumps({"plugin_id": "echo_ext"}))
            )
            self.assertTrue(schema_resp["ok"])
            items = schema_resp["items"]
            self.assertEqual([i["type"] for i in items], ["header", "switch", "input", "selector", "text", "divider"])
            action_id = items[4]["action_id"]

            _ayu_runtime_host.apply_setting_change("echo_ext", "prefix", ">> ")
            self.assertEqual(
                _ayu_runtime_host.get_setting("echo_ext", "prefix"),
                ">> ",
            )

            _ayu_runtime_host.trigger_setting_action("echo_ext", action_id)
            self.assertEqual(self.backend.bulletins[-1], ("", "Clicked!", "success"))
            buttons = json.loads(self.backend.alerts[-1][2])
            self.assertTrue(_ayu_runtime_host.trigger_alert_callback(buttons[0]["id"]))
            self.assertTrue(_ayu_runtime_host.get_setting("echo_ext", "acked", False))

            hook_res = _ayu_runtime_host.dispatch_send_message_hook(
                0, {"message": ".ping", "peer_id": 12345}
            )
            self.assertEqual(hook_res["action"], "modify")
            self.assertEqual(hook_res["params"]["message"], ">> PONG!")
            self.assertEqual(self.backend.requests[-1], ("help.getAppConfig", {"x": 1}))

            cancel_res = _ayu_runtime_host.dispatch_send_message_hook(
                0, {"message": ".cancel", "peer_id": 12345}
            )
            self.assertEqual(cancel_res["action"], "cancel")

            _ayu_runtime_host.dispatch_update_hook("receive_message", 0, {"peer_id": 77, "text": "auto"})
            self.assertEqual(self.backend.sent_messages[-1], {"peer_id": 77, "message": "auto-reply"})

            unload_res = _ayu_runtime_host.unload_plugin("echo_ext")
            self.assertTrue(unload_res["ok"])
            self.assertTrue(unload_res["was_loaded"])

    def test_java_xposed_plugin_fails_cleanly_with_diagnostic(self) -> None:
        android_plugin = """
from base_plugin import BasePlugin
from hook_utils import find_class, hook_method

__id__ = "android_only"
__name__ = "Android Only Plugin"
__version__ = "1.0"

class AndroidOnlyPlugin(BasePlugin):
    def on_plugin_load(self):
        cls = find_class("org.telegram.ui.ChatActivity")
        hook_method(cls, "onResume", None)
"""
        jclass_plugin = """
from base_plugin import BasePlugin
from java import jclass

__id__ = "jclass_only"

class JClassPlugin(BasePlugin):
    def on_plugin_load(self):
        jclass("android.media.AudioRecord")
"""
        with tempfile.TemporaryDirectory() as tmp:
            p1 = self._write_plugin(Path(tmp), "android_only.plugin", android_plugin)
            res1 = _ayu_runtime_host.load_plugin("android_only", str(p1))
            self.assertFalse(res1["ok"])
            self.assertTrue(res1["incompatible"])
            self.assertIn("unavailable on iOS", res1["error"])
            self.assertEqual(len(_ayu_runtime_host.list_loaded_plugins()), 0)

            p2 = self._write_plugin(Path(tmp), "jclass_only.plugin", jclass_plugin)
            res2 = _ayu_runtime_host.load_plugin("jclass_only", str(p2))
            self.assertFalse(res2["ok"])
            self.assertTrue(res2["incompatible"])
            self.assertIn("Android", res2["error"])

    def test_hook_utils_and_client_utils_extera_imports(self) -> None:
        plugin_src = """
from base_plugin import BasePlugin
from hook_utils import find_class, get_private_field, set_private_field, call_private_method, XposedHelpers
from client_utils import get_last_fragment, get_account_instance, get_messages_storage, get_notification_center

__id__ = "import_compat"
__name__ = "Import Compat"
__version__ = "1.0"

class ImportCompatPlugin(BasePlugin):
    def on_plugin_load(self):
        self.frag = get_last_fragment()
        self.acct = get_account_instance()
        self.storage = get_messages_storage()
        get_notification_center().addObserver(None, 0)
        self.saw_java_error = False
        try:
            get_private_field(object(), "mField")
        except Exception:
            self.saw_java_error = True
"""
        with tempfile.TemporaryDirectory() as tmp:
            p = self._write_plugin(Path(tmp), "import_compat.plugin", plugin_src)
            res = _ayu_runtime_host.load_plugin("import_compat", str(p))
            self.assertTrue(res["ok"], res)
            self.assertFalse(res["incompatible"])

    def test_smart_java_bridge_and_message_menu_items(self) -> None:
        self.backend.account["id"] = 4242
        self.backend.active_chat = {"peer_id": -1009988, "account": 4242}
        plugin_src = """
from base_plugin import BasePlugin, MenuItemData, MenuItemType
from java import jclass
from client_utils import get_last_fragment

__id__ = "smart_bridge"
__name__ = "Smart Bridge Test"
__version__ = "1.0"

class SmartBridgePlugin(BasePlugin):
    def on_plugin_load(self):
        self.AndroidUtilities = jclass("org.telegram.messenger.AndroidUtilities")
        self.BulletinFactory = jclass("org.telegram.ui.Components.BulletinFactory")
        self.ApplicationLoader = jclass("org.telegram.messenger.ApplicationLoader")
        self.UserConfig = jclass("org.telegram.messenger.UserConfig")
        self.TLRPC = jclass("org.telegram.tgnet.TLRPC")
        self.Toast = jclass("android.widget.Toast")

        prefs = self.ApplicationLoader.applicationContext.getSharedPreferences("cfg", 0)
        prefs.edit().putString("prefix", "OK:").putBoolean("flag", True).apply()
        self.saved_prefix = prefs.getString("prefix", "")
        self.user_id = self.UserConfig.getInstance(0).getClientUserId()

        frag = get_last_fragment()
        self.active_dialog = frag.getDialogId() if frag else 0

        self.add_menu_item(MenuItemData(
            menu_type=MenuItemType.MESSAGE_CONTEXT_MENU,
            text="Copy With Prefix",
            on_click=self.on_menu_click,
        ))

    def on_menu_click(self, context):
        out = f"{self.saved_prefix}{context.text}:{context.peer_id}"
        self.AndroidUtilities.addToClipboard(out)
        self.BulletinFactory.global_().createSuccessBulletin(out).show()
"""
        with tempfile.TemporaryDirectory() as tmp:
            p = self._write_plugin(Path(tmp), "smart_bridge.plugin", plugin_src)
            load_res = _ayu_runtime_host.load_plugin("smart_bridge", str(p))
            self.assertTrue(load_res["ok"], load_res)
            self.assertFalse(load_res["incompatible"])

            entry = _ayu_runtime_host._PLUGINS["smart_bridge"]["instance"]
            self.assertEqual(entry.saved_prefix, "OK:")
            self.assertEqual(entry.user_id, 4242)
            self.assertEqual(entry.active_dialog, -1009988)

            menu_resp = json.loads(
                _ayu_runtime_host.dispatch_json("list_menu_items", json.dumps({"menu_type": "message_context_menu"}))
            )
            self.assertTrue(menu_resp["ok"])
            self.assertEqual(len(menu_resp["items"]), 1)
            item_id = menu_resp["items"][0]["item_id"]

            trig_resp = json.loads(
                _ayu_runtime_host.dispatch_json(
                    "trigger_menu_item",
                    json.dumps({
                        "plugin_id": "smart_bridge",
                        "item_id": item_id,
                        "context": {"peer_id": 777, "message_id": 12, "text": "hello"},
                    }),
                )
            )
            self.assertTrue(trig_resp["ok"], trig_resp)
            self.assertEqual(self.backend.clipboard[-1], "OK:hello:777")
            self.assertEqual(self.backend.bulletins[-1], ("", "OK:hello:777", "success"))

    def test_java_package_imports_and_send_message_method_hook(self) -> None:
        self.backend.account["id"] = 99
        plugin_src = """
from base_plugin import BasePlugin, MethodHook
from hook_utils import find_class, hook_method
from org.telegram.messenger import AndroidUtilities, FileLog, UserConfig
from android.graphics import Color
from org.json import JSONObject

__id__ = "pkg_hook"
__name__ = "Package Import & MethodHook"
__version__ = "1.0"

class PrefixMethodHook(MethodHook):
    def before_hooked_method(self, param):
        args = param.args
        if args and hasattr(args[0], "message"):
            args[0].message = "[HOOK] " + str(args[0].message)

class PkgHookPlugin(BasePlugin):
    def on_plugin_load(self):
        FileLog.d("Loaded pkg_hook")
        self.color_red = Color.RED
        obj = JSONObject('{"k": "v"}')
        self.json_val = obj.getString("k")
        self.uid = UserConfig.getInstance(0).getClientUserId()
        smh = find_class("org.telegram.messenger.SendMessagesHelper")
        hook_method(smh, "sendMessage", PrefixMethodHook())
"""
        with tempfile.TemporaryDirectory() as tmp:
            p = self._write_plugin(Path(tmp), "pkg_hook.plugin", plugin_src)
            load_res = _ayu_runtime_host.load_plugin("pkg_hook", str(p))
            self.assertTrue(load_res["ok"], load_res)
            self.assertFalse(load_res["incompatible"])

            inst = _ayu_runtime_host._PLUGINS["pkg_hook"]["instance"]
            self.assertEqual(inst.color_red, 0xFFFF0000)
            self.assertEqual(inst.json_val, "v")
            self.assertEqual(inst.uid, 99)

            hook_res = _ayu_runtime_host.dispatch_send_message_hook(
                99, {"message": "ping", "peer_id": 123}
            )
            self.assertEqual(hook_res["action"], "modify")
            self.assertEqual(hook_res["params"]["message"], "[HOOK] ping")

    def test_textutils_join_uri_and_elyx_package_support(self) -> None:
        import json
        import zipfile

        bp_src = """
from base_plugin import BasePlugin, MethodHook, hook_filters, HookFilter
from hook_utils import find_class
from java.lang import CharSequence, Thread, Integer
from java.util import ArrayList
from android.net import Uri
from org.telegram.messenger import AndroidUtilities

__id__ = "bp_test"
__name__ = "BP Test"
__version__ = "1.0"

class JoinHook(MethodHook):
    @hook_filters(HookFilter.ArgumentEqual(0, " "))
    def before_hooked_method(self, param):
        ok_stack = any(e.getClassName().startswith("org.telegram.messenger.DispatchQueue") and e.getMethodName() == "run" for e in Thread.currentThread().getStackTrace())
        if not ok_stack:
            return
        out = ArrayList()
        for seq in param.args[1].toArray():
            if isinstance(seq, CharSequence):
                u = Uri.parse(str(seq))
                if AndroidUtilities.getHostAuthority(str(u)) == "x.com":
                    out.add(u.buildUpon().authority("fixupx.com").build())
                    continue
            out.add(seq)
        param.args[1] = out

class BPPlugin(BasePlugin):
    def on_plugin_load(self):
        tu = find_class("android.text.TextUtils")
        m = tu.getClass().getDeclaredMethod("join", CharSequence.getClass(), find_class("java.lang.Iterable").getClass())
        self.hook_method(m, JoinHook())
"""
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            orig_exec = self.backend.execute_request
            self.backend.execute_request = lambda m, p: (
                json.dumps({"ok": True, "result": {"path": str(tmp_path / "data")}})
                if m == "__ayu_native.get_plugin_data_dir"
                else orig_exec(m, p)
            )
            try:
                bp_file = self._write_plugin(tmp_path, "bp_test.plugin", bp_src)
                bp_res = _ayu_runtime_host.load_plugin("bp_test", str(bp_file))
                self.assertTrue(bp_res["ok"], bp_res)

                hook_res = _ayu_runtime_host.dispatch_send_message_hook(
                    0, {"message": "check https://x.com/test/status/1", "peer_id": 1}
                )
                self.assertEqual(hook_res["action"], "modify")
                self.assertEqual(hook_res["params"]["message"], "check https://fixupx.com/test/status/1")

                elyx_path = tmp_path / "sample_lib.elyx"
                with zipfile.ZipFile(elyx_path, "w") as zf:
                    zf.writestr("metainfo.yml", 'id: sample_lib\nname: Sample Lib\nauthor: "@dev"\nversion: "1.2.0"\n')
                    zf.writestr("refmap.yml", "metainfo: metainfo.yml\nmain: src/main.py\n")
                    zf.writestr("__init__.py", "from .src.api import helper\n")
                    zf.writestr("src/__init__.py", "")
                    zf.writestr("src/api.py", "def helper():\n    return 42\n")
                    zf.writestr(
                        "src/main.py",
                        "from base_plugin import BasePlugin\n"
                        "from packaging.version import Version\n"
                        "from typing_extensions import deprecated\n"
                        "from extera_utils.classes import Base, joverride\n"
                        "class SamplePlugin(BasePlugin):\n"
                        "    def on_plugin_load(self):\n"
                        "        self.ver_ok = Version('3.1.0') >= Version('3.0.0')\n",
                    )
                el_res = _ayu_runtime_host.load_plugin("sample_lib", str(elyx_path))
                self.assertTrue(el_res["ok"], el_res)
                self.assertEqual(el_res["metadata"]["name"], "Sample Lib")
                self.assertTrue(_ayu_runtime_host._PLUGINS["sample_lib"]["instance"].ver_ok)
                import sample_lib  # noqa: PLC0415

                self.assertEqual(sample_lib.helper(), 42)

                # Unloading must clean up submodules so a fresh load works cleanly.
                _ayu_runtime_host.unload_plugin("sample_lib")
                self.assertNotIn("sample_lib", sys.modules)
                self.assertNotIn("sample_lib.src.main", sys.modules)
            finally:
                self.backend.execute_request = orig_exec

    def test_batch_update_hook_and_resolved_id_settings_and_receive_method_hook(self) -> None:
        plugin_src = """
from base_plugin import BasePlugin, MethodHook
from hook_utils import find_class, hook_method
import android_utils

__id__ = "custom_resolved_id"
__name__ = "Resolved ID Test"
__version__ = "1.0"

class RecvHook(MethodHook):
    def __init__(self, seen):
        self.seen = seen
    def before_hooked_method(self, param):
        self.seen.append(param.args[0].text)

class ResolvedPlugin(BasePlugin):
    def on_plugin_load(self):
        self.seen = []
        self.ctx_ok = android_utils.ApplicationLoader.applicationContext is not None
        mc = find_class("org.telegram.messenger.MessagesController")
        hook_method(mc, "processUpdates", RecvHook(self.seen))
"""
        with tempfile.TemporaryDirectory() as tmp:
            p = self._write_plugin(Path(tmp), "file_stem_name.plugin", plugin_src)
            load_res = _ayu_runtime_host.load_plugin("file_stem_name", str(p))
            self.assertTrue(load_res["ok"], load_res)
            inst = _ayu_runtime_host._PLUGINS["file_stem_name"]["instance"]
            self.assertTrue(inst.ctx_ok)

            # apply_setting_change with manifest id should be readable via instance.get_setting (resolved_id)
            _ayu_runtime_host.apply_setting_change("file_stem_name", "speed", "fast")
            self.assertEqual(inst.get_setting("speed"), "fast")

            # Batch incoming dispatch should deliver to receive_message MethodHooks too
            batch_resp = json.loads(
                _ayu_runtime_host.dispatch_json(
                    "dispatch_update_hooks_batch",
                    json.dumps({
                        "events": [
                            {"update_name": "receive_message", "account": 0, "update": {"peer_id": 1, "text": "one"}},
                            {"update_name": "receive_message", "account": 0, "update": {"peer_id": 2, "text": "two"}},
                        ]
                    }),
                )
            )
            self.assertTrue(batch_resp["ok"])
            self.assertEqual(batch_resp["processed"], 2)
            self.assertEqual(inst.seen, ["one", "two"])

            # Unload cleans up resolved_id method hooks too
            _ayu_runtime_host.unload_plugin("file_stem_name")
            self.assertNotIn("custom_resolved_id", _ayu_runtime_host._METHOD_HOOKS)


if __name__ == "__main__":
    unittest.main()
