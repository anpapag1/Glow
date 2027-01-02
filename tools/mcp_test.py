"""Talks to `Glow --mcp` the way an AI's app does. Run by test.sh, with GLOW_EFFECTS set to a throwaway folder."""
import base64, datetime, json, os, subprocess, sys, tempfile, time

if not os.environ.get("GLOW_EFFECTS"): sys.exit("Set GLOW_EFFECTS to a throwaway folder, or this writes among your own effects.")
glow = sys.argv[1]
server = subprocess.Popen([glow, "--mcp", "-AppleLanguages", "(en)"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
count, bad = 0, 0

def check(ok, what):
    global count, bad
    count += 1
    if not ok: bad += 1; print("FAILED: mcp,", what)

def ask(method, params=None):
    ask.id += 1
    server.stdin.write(json.dumps({"jsonrpc": "2.0", "id": ask.id, "method": method, "params": params or {}}) + "\n"); server.stdin.flush()
    answer = json.loads(server.stdout.readline())
    assert answer["id"] == ask.id, answer
    return answer
ask.id = 0

def call(tool, **arguments):
    r = ask("tools/call", {"name": tool, "arguments": arguments})["result"]
    pictures = [base64.b64decode(c["data"]) for c in r["content"] if c["type"] == "image"]
    return not r["isError"], r["content"][0]["text"], pictures

def refused(what, why, tool, **arguments):
    ok, text, _ = call(tool, **arguments)
    check(not ok and why in text, f"{what}: {'accepted' if ok else text}")

check(ask("initialize", {"protocolVersion": "2025-06-18"})["result"]["protocolVersion"] == "2025-06-18", "agreeing on a version")
check(ask("initialize", {"protocolVersion": "1999"})["result"]["protocolVersion"] == "2025-11-25", "an unknown version")
check(ask("nonsense")["error"]["code"] == -32601, "an unknown method")
check(ask("tools/call", {"name": "nonsense"})["error"]["code"] == -32602, "an unknown tool")
for huge in ('{"jsonrpc":"2.0","id":-1e400,"method":"ping"}', '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"check_effect","arguments":{"json":{"duration":-1e400},"metal":""}}}'):
    server.stdin.write(huge + "\n"); server.stdin.flush()
    check(json.loads(server.stdout.readline() or "{}").get("error", {}).get("code") == -32700, "a number that is too large")
server.stdin.write('[{"jsonrpc":"2.0","id":1,"method":"ping"},{"jsonrpc":"2.0","method":"notifications/x"},{"jsonrpc":"2.0","id":2,"method":"ping"}]\n'); server.stdin.flush()
check([m["id"] for m in json.loads(server.stdout.readline())] == [1, 2], "several messages at once")
refused("an argument that doesn't exist", "colours", "customise", card="usb-stick", colors=["#FF0000"])
server.stdin.write("not json\n"); server.stdin.flush()
check(json.loads(server.stdout.readline())["error"]["code"] == -32700, "a broken message")
tools = {t["name"]: t for t in ask("tools/list")["result"]["tools"]}
check(all(t["description"] and t["inputSchema"]["type"] == "object" for t in tools.values()) and len(tools) == 20, "the list of tools")
check(not [n for n in tools if "allow" in n or "approve" in n], "a tool that allows a script")
check("float4 effect(" in call("effect_guide")[1], "the guide")

about = {"format": 1, "id": "test.rain", "name": "Rain", "kind": "edge", "duration": 1.8, "controls": [{"id": "hue", "name": "Colour", "color": "#5A7BFF"}, {"id": "width", "name": "Width", "min": 4, "max": 40, "value": 14}]}
code = "float4 effect(float2 p, Glow glow, Controls my) {\n  return float4(my.hue * kit::line(glow.size.y - p.y, my.width) * kit::fade(glow, 0.2, 0.6), 0);\n}\n"
refused("a mistake", "line 2", "check_effect", json=about, metal=code.replace("my.hue", "my.hew"))
refused("no metal", "metal", "check_effect", json=about)
refused("a path for an id", "id", "save_effect", json={**about, "id": "../../x"}, metal=code)
ok, _, pictures = call("check_effect", json=about, metal=code)
check(ok and pictures and pictures[0][:4] == b"\x89PNG", "a picture of the effect")
check("test.rain" not in call("list_effects")[1], "checking an effect doesn't add it")
check(call("save_effect", json=about, metal=code)[0], "adding an effect")
check("test.rain" in call("list_effects")[1] and "my.hue" in call("read_effect", id="test.rain")[1], "reading it back")
refused("the same id again", "already", "save_effect", json=about, metal=code)

ok, text, _ = call("customise", card="usb-stick", effect="test.rain", colours=["#FF8800"], strength=1.2, controls={"width": 20, "hue": "#00FF00"})
check(ok and all(s in text for s in ["plays test.rain", "#FF8800", "1.2", "width = 20", "hue = #00FF00"]), f"customising a card: {text}")
refused("a control out of range", "from 4", "customise", card="usb-stick", controls={"width": 99})
refused("an unknown control", "no control", "customise", card="usb-stick", controls={"x": 1})
refused("an unknown card", "no card", "customise", card="toaster")
refused("an unknown effect", "no added effect", "customise", card="usb-stick", effect="nobody.home")
check("plays test.rain" in call("get_settings")[1], "a refused change changes something")
check("its own effect" in call("customise", card="usb-stick", reset=True)[1], "putting a card back")
ok, text, _ = call("change_settings", cards={"bluetooth": False}, wake_effect="aurora")
check(ok and "off bluetooth" in text and "wake_effect: aurora" in text, f"changing settings: {text}")
check("show_on: own" in text, "the screen it plays on, before anyone chooses")
ok, text, _ = call("change_settings", show_on="all")
check(ok and "show_on: all" in text and "show_on: all" in call("get_settings")[1], f"choosing the screens: {text}")
refused("a screen there isn't", "own, pointer, all", "change_settings", show_on="left")
check(tools["change_settings"]["inputSchema"]["properties"]["show_on"]["enum"] == ["own", "pointer", "all"], "the screens to choose from")
call("change_settings", show_on="own")
refused("a wrong switch", "true or false", "change_settings", wake="yes")
refused("half a change", "no card", "change_settings", wake_effect="neon", cards={"toaster": True})
check("wake_effect: aurora" in call("get_settings")[1], "a change that was refused was made in part")
refused("too strong", "from 0.4", "change_settings", strength=50)
refused("nothing", "Nothing", "change_settings")
refused("an edge effect for waking", "waking", "change_settings", wake_effect="test.rain")
call("change_settings", cards={"bluetooth": True}, wake_effect="rotate")
text = call("get_settings")[1]
check("quiet_during_calls: false" in text and "quiet_hours: false" in text, f"quiet before anyone asked for it: {text}")
check("check_for_updates: false" in text, f"goes online before anyone asked for it: {text}")
check("check_for_updates: true" in call("change_settings", check_for_updates=True)[1] and "check_for_updates: false" in call("change_settings", check_for_updates=False)[1], "the switch for new versions")
ok, text, _ = call("change_settings", quiet_during_calls=True, quiet_hours=True, quiet_from="9:05", quiet_to="17:30")
check(ok and all(s in text for s in ["quiet_during_calls: true", "quiet_hours: true", "quiet_from: 09:05", "quiet_to: 17:30"]), f"quiet hours: {text}")
refused("an hour that doesn't exist", "22:00", "change_settings", quiet_from="25:00")
refused("quiet hours with nothing in them", "same", "change_settings", quiet_to="09:05")
check("quiet_to: 17:30" in call("get_settings")[1], "quiet hours that were refused are kept")
now = datetime.datetime.now(); hour = datetime.timedelta(hours=1)
call("change_settings", quiet_from=f"{now - hour:%H:%M}", quiet_to=f"{now + hour:%H:%M}")
refused("playing in the quiet hours", "quiet_hours", "play", card="bluetooth")
check("quiet now, until" in call("get_settings")[1], "it doesn't say that it's quiet")
call("change_settings", quiet_during_calls=False, quiet_hours=False, quiet_from="22:00", quiet_to="07:00")
ok, text, _ = call("rule_options")
check(ok and "Open apps:" in text and "--signal" in text, "what rules can wait for")
ok, text, _ = call("set_rule", kind="signal", value="build-done", name="Build")
check(ok and "rule:" in text and "--signal build-done" in text, f"adding a rule: {text}")
rule = text.split("rule:")[1].split()[0]
check("test.rain" in call("customise", card="rule:" + rule, effect="test.rain")[1] and "build-done; plays test.rain" in call("get_settings")[1], "giving a rule an effect")
ok, text, _ = call("set_rule", id=rule, kind="shortcut", value="Alt+Space")
check(ok and "shortcut option+space" in text, f"a shortcut: {text}")
refused("a shortcut other apps need", "⌃", "set_rule", id=rule, value="cmd+c")
ok, text, _ = call("set_rule", id=rule, kind="window", value="com.apple.finder", ends=True)
check(ok and "window com.apple.finder, when it ends" in text, f"an app's window: {text}")
ok, text, _ = call("set_rule", id=rule, kind="internet", ends=True)
check(ok and "internet, when it ends" in text, f"the internet: {text}")
ok, text, _ = call("set_rule", id=rule, kind="every", value="50")
check(ok and "every 50, starts again after being away" in text, f"a break: {text}")
ok, text, _ = call("set_rule", id=rule, start_again_after_away=False)
check(ok and "every 50;" in text, f"a break that only counts: {text}")
refused("a signal that starts again", "every", "set_rule", kind="signal", value="x", start_again_after_away=True)
refused("sound has no end", "ends", "set_rule", id=rule, kind="sound", ends=True)
call("set_rule", id=rule, kind="signal", value="build-done")
refused("a bad signal", "lowercase", "set_rule", kind="signal", value="a; rm -rf")
refused("a bad time", "18:00", "set_rule", kind="time", value="late")
refused("an end that makes no sense", "ends", "set_rule", id=rule, ends=True)
refused("an unknown rule", "no rule", "set_rule", id="nobody", on=False)
refused("a signal nobody waits for", "No rule", "send_signal", name="nothing")
refused("a signal with Glow closed", "running", "send_signal", name="build-done")
ok, text, _ = call("set_rule", id=rule, value="claude-waiting", until_answered=True, by_project=True)
check(ok and "claude-waiting, until answered, by project;" in text and "--clear claude-waiting" in text, f"a signal that waits for an answer: {text}")
ok, text, _ = call("clear_signal", name="claude-waiting", project="/tmp/a")
check(ok and text == "Cleared.", f"clearing with Glow closed: {text}")
check(call("clear_signal", name="nothing")[0], "clearing what nobody waits for")
refused("clearing a bad signal", "lowercase", "clear_signal", name="a; rm -rf")
refused("a signal for a project with Glow closed", "running", "send_signal", name="claude-waiting", project="/tmp/a")
# The hooks as the agents run them: whatever happens, they end well and say nothing that would reach the conversation.
text = call("set_rule", id=rule)[1]
hook = json.loads(text[text.index("{"):text.rindex("}") + 1])
home = "/Applications/Glow.app/Contents/MacOS/Glow"
written = [json.loads(b.split("```")[0]) for b in open(os.path.join(os.path.dirname(__file__), "../docs/rules.md")).read().split("```json\n")[1:]]
check(len(written) == 3 and json.dumps(hook).replace(f"'{os.path.realpath(glow)}'", home) == json.dumps(written[0]), f"docs/rules.md has another hook for Claude Code: {text}")
for hooks in written:
    for c in [h["command"] for groups in hooks["hooks"].values() for g in groups for h in g["hooks"]]:
        check(home in c and ("|| true" in c or c.endswith("& echo '{}'")), f"a hook that could fail: {c}")
        for program in (os.path.abspath(glow), "/gone"):
            for folder in ("/tmp/it's a \"project\" $(exit 3)", ""):
                r = subprocess.run(["/bin/sh", "-c", c.replace(home, f"'{program}'")], capture_output=True, text=True, timeout=10, env={"CLAUDE_PROJECT_DIR": folder, "GEMINI_PROJECT_DIR": folder})
                check(r.returncode == 0 and r.stdout.strip() in ("", "{}"), f"a hook that fails or talks: {c}: {r}")
# Tabs, and the states of a card.
text = call("get_settings")[1]
check("- connections" in text and "1 left, 1 left-out, 2 right, 2 right-out" in text and "rule:" + rule in text.split("Tabs")[1], f"the tabs: {text}")
ok, text, _ = call("set_tab", name="Work", symbol="briefcase.fill")
check(ok and "“Work”" in text, f"a new tab: {text}")
work = text.split("(")[1].split(")")[0]
check("usb-stick" in call("place_card", card="usb-stick", tab="Work")[1].split(work + " “")[1], "putting a card in a tab")
ok, text, _ = call("customise", card="usb-stick", state="2", effect="test.rain")
check(ok and "plays test.rain" in text and "2 right (plays test.rain)" in call("get_settings")[1], f"a state with an effect of its own: {text}")
check("1 left-out (no light)" in (call("customise", card="usb-stick", state="left-out", effect="none"), call("get_settings"))[1][1], "a state with no light")
check("like the other states" in call("customise", card="usb-stick", state="right", reset=True)[1], "a state that follows the others again")
call("customise", card="usb-stick", state="left-out", reset=True)
refused("a form for a card with sides", "state", "customise", card="usb-stick", form="left")
refused("a form for an effect that has one", "only one form", "customise", card="bluetooth", form="left")
check("form right" in call("customise", card="bluetooth", effect="usb-stick", form="right")[1], "picking a state of an effect")
refused("a form there isn't", "left-out", "customise", card="bluetooth", form="up")
check("form both" in call("customise", card="bluetooth", effect="test.rain", form="both")[1], "picking a state of an added effect")
check("form" not in call("customise", card="bluetooth", effect="charging")[1], "another effect keeps the old form")
call("customise", card="bluetooth", reset=True)
refused("a state there isn't", "1 left", "customise", card="usb-stick", state="upside")
refused("no light without a state", "state", "customise", card="usb-stick", effect="none")
ok, text, _ = call("set_rule", kind="app", value="com.apple.finder", both=True, tab="Work")
check(ok and "when it starts and when it ends" in text, f"a rule with two states: {text}")
two = text.split("rule:")[1].split()[0]
check("1 in, 1 in-out" in call("get_settings")[1].split(work + " “")[1], "the states of a rule")
call("remove_rule", id=two)
check(call("set_tab", id=work, remove=True)[0] and "usb-stick" in call("get_settings")[1].split("- custom ")[1].split("Rules:")[0], "the cards of a tab that is gone")
call("place_card", card="usb-stick", tab="connections")
refused("removing the last tab", "always stays", "set_tab", id="custom", remove=True)
refused("a card nobody knows", "no card", "place_card", card="toaster", tab="custom")
check("wake_effect: silk,neon" in call("change_settings", wake_effect="silk, neon")[1], "two ways to wake up, in turn")
call("change_settings", wake_effect="rotate")
refused("an answer to a camera", "signals only", "set_rule", kind="camera", until_answered=True)
refused("a sound that waits for its end after the end", "signals only", "set_rule", kind="plays", value="com.apple.finder", ends=True, until_answered=True)
refused("a colour for each project from a sound", "signals only", "set_rule", kind="plays", value="com.apple.finder", by_project=True)
text = call("set_rule", kind="plays", value="com.apple.finder", until_answered=True)[1]; rings = text.split("rule:")[1].split()[0]
check("until answered" in text.split("\n")[0], f"a sound until it stops: {text}")
check("until" not in call("set_rule", id=rings, ends=True)[1].split("\n")[0], "the end of a sound can't wait for its end")
check("com.apple.finder" in call("set_rule", id=rings, kind="awake", value="com.apple.finder")[1], "an app that keeps the Mac awake")
call("remove_rule", id=rings)
check("until" not in call("set_rule", id=rule, kind="camera")[1].split("\n")[0], "a camera that waits for an answer")
call("set_rule", id=rule, kind="signal", value="build-done")
check("(off)" in call("set_rule", id=rule, on=False)[1], "turning a rule off")
# A rule written as text.
written_rule = """{
  "name": "Nightly",
  "only_if": { "days": "mon-fri", "power": "charger" },
  "states": {
    "start": { "when": { "signal": "nightly-start" } },
    "failed": { "when": [ { "signal": "nightly-failed" }, { "app": "Finder", "ends": true } ], "repeat": true }
  }
}"""
check("only_if" in call("rule_options")[1], "the format isn't explained")
refused("a rule as text with a mistake", "Line 4", "set_rule", text=written_rule.replace('"states"', '"state"').replace('"only_if": {', '"only_if": {', 1))
refused("a text and a kind", "whole rule", "set_rule", text=written_rule, kind="signal")
ok, text, _ = call("set_rule", text=written_rule, tab="custom")
check(ok and "states: start, failed" in text and "--signal nightly-start" in text and "--clear nightly-failed" in text, f"a rule as text: {text}")
if ok:
    steps = text.split("rule:")[1].split()[0]
    check(call("read_rule", id=steps)[1].startswith(written_rule), "reading it back")
    refused("changing a part of it", "read_rule", "set_rule", id=steps, kind="signal")
    check("(off)" in call("set_rule", id=steps, on=False)[1] and "(off)" in call("set_rule", id=steps, text=written_rule.replace("Nightly", "Night"))[1], "turning it off")
    ok, text, _ = call("customise", card="rule:" + steps, state="failed", effect="charging")
    check(ok and "charging" in text and "2 failed (plays charging)" in call("get_settings")[1], f"an effect for one of its states: {text}")
    check(call("remove_rule", id=steps)[0], "removing it")
refused("the text of a simple rule", "simple", "read_rule", id=rule)
check(call("remove_rule", id=rule)[0] and "Rules:" not in call("get_settings")[1], "removing a rule")
# Scripts: an AI writes and reads them, and nothing it can do makes one run.
bundle = subprocess.check_output(["plutil", "-extract", "CFBundleIdentifier", "raw", os.path.join(os.path.dirname(glow), "..", "Info.plist")], text=True).strip()
def forget():
    # Only ever of a copy built for checking, never of the Glow someone uses.
    if bundle.startswith("local.glow."):
        for key in ("scripts", "scriptsAllowed", "scriptStatus"): subprocess.run(["defaults", "delete", bundle, key], capture_output=True)
forget()
marker = os.path.join(tempfile.gettempdir(), f"glow-mcp-ran-{os.getpid()}")
source = f"#!/bin/zsh\ntouch '{marker}'\necho on\nsleep 60\n"
check("on" in call("script_guide")[1] and "Allow" in call("script_guide")[1], "the guide to scripts")
refused("a script with something unseen", "seen", "save_script", id="t", name="T", about="a", code="echo \u202e")
refused("a script with a bad id", "id", "save_script", id="../t", name="T", about="a", code=source)
refused("a rule for a script that isn't there", "save_script", "set_rule", kind="script", value="nobody")
ok, text, _ = call("save_script", id="t", name="Test drive", about="a test", code=source)
check(ok and "does not run yet" in text and "Allow" in text, f"saving a script: {text}")
refused("the same script id again", "already", "save_script", id="t", name="T", about="a", code=source)
ok, text, _ = call("set_rule", kind="script", value="t", until_answered=True)
check(ok and "hasn't been allowed" in text and "until answered" in text, f"a rule for a script: {text}")
scripted = text.split("rule:")[1].split()[0] if ok else ""
ok, text, _ = call("read_script", id="t")
check(ok and "waiting for the person to allow it" in text and "touch" in text, f"reading a script: {text}")
check("Test drive" in call("get_settings")[1] and "waiting for the person" in call("get_settings")[1], "scripts in the settings")
refused("allowing through the settings", "doesn't take", "change_settings", scriptsAllowed={"t": "x"})
as_text = '{ "name": "D", "states": { "a": { "when": { "script": "Test drive" } } } }'
ok, text, _ = call("set_rule", text=as_text)
check(ok and "hasn't been allowed" in text, f"a script in a rule written as text: {text}")
if ok: call("remove_rule", id=text.split("rule:")[1].split()[0])
time.sleep(1)
check(not os.path.exists(marker), "an AI's tools ran a script")
if scripted: call("remove_rule", id=scripted)
forget()

r = subprocess.run([glow, "--signal", "nothing"], capture_output=True, text=True)
check(r.returncode == 1 and r.stderr and not r.stdout, "a signal nobody waits for, from the command line")
for arguments, wanted in ((["--clear", "nothing"], 0), (["--clear", "a b"], 1), (["--clear"], 1), (["--signal", "nothing", "--clear", "nothing", "--project", "/tmp"], 1)):
    r = subprocess.run([glow, *arguments], capture_output=True, text=True)
    check(r.returncode == wanted and bool(r.stderr) == bool(wanted) and not r.stdout, f"{arguments} from the command line: {r}")
server.stdin.close(); check(server.wait(5) == 0, "it closes when the other side does")

# The same from the command line.
r = subprocess.run([glow, "--tool", "check_effect", "-AppleLanguages", "(en)"], input=json.dumps({"json": about, "metal": code}), capture_output=True, text=True)
path = r.stdout.strip().split("Picture: ")[-1]
check(r.returncode == 0 and os.path.isfile(path), "from the command line"); os.path.isfile(path) and os.remove(path)
check(subprocess.run([glow, "--tool", "read_effect"], input='{"id":"nobody"}', capture_output=True, text=True).returncode == 1, "a failure from the command line")
print(f"{count - bad} passed, {bad} failed"); sys.exit(bad > 0)
