"""Talks to `Glow --mcp` the way an AI's app does. Run by test.sh, with GLOW_EFFECTS set to a throwaway folder."""
import base64, datetime, json, os, subprocess, sys, tempfile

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
check(all(t["description"] and t["inputSchema"]["type"] == "object" for t in tools.values()) and len(tools) == 16, "the list of tools")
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
ok, text, _ = call("get_settings")
check(all(s in text for s in ["battery_low: 20%", "battery_very_low: 10%", "battery_full: 100%", "on  mouse-keyboard: "]), f"the battery's levels: {text}")
ok, text, _ = call("change_settings", battery_low=15, battery_very_low=5, battery_full=80, cards={"mouse-keyboard": False})
check(ok and all(s in text for s in ["battery_low: 15%", "battery_very_low: 5%", "battery_full: 80%", "off mouse-keyboard: "]), f"changing the battery's levels: {text}")
refused("a level Glow doesn't have", "one of", "change_settings", battery_low=17)
refused("half a percent", "one of", "change_settings", battery_low=20.5)
refused("a level that isn't a number", "a number", "change_settings", battery_full="80")
refused("low under very low", "above", "change_settings", battery_very_low=15)
refused("both, the wrong way round", "above", "change_settings", battery_low=10, battery_very_low=20)
check("battery_low: 15%" in call("get_settings")[1], "levels that were refused were kept")
call("change_settings", battery_low=20, battery_very_low=10, battery_full=100, cards={"mouse-keyboard": True})
check("colours" in call("customise", card="mouse-keyboard", colours=["#FF8800"])[1] and call("customise", card="mouse-keyboard", reset=True)[0], "customising the mouse and keyboard")
text = call("get_settings")[1]
check("quiet_during_calls: false" in text and "quiet_hours: false" in text, f"quiet before anyone asked for it: {text}")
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
check("palette: original" in call("get_settings")[1], "Glow comes with a palette on")
check("palette: ocean" in call("change_settings", palette="ocean")[1], "choosing a palette")
refused("an unknown palette", "sunset", "change_settings", palette="mud")
check("palette: ocean" in call("get_settings")[1], "a refused palette changes something")
check("with any palette" in call("customise", card="ethernet", follow_palette=False)[1], "a card that keeps the effect's colours")
refused("colours and the palette", "not both", "customise", card="ethernet", colours=["#FF8800"], follow_palette=True)
check("its own effect" in call("customise", card="ethernet", follow_palette=True)[1] and "any palette" not in call("get_settings")[1], "a card that takes the palette again")
check("palette: original" in call("change_settings", palette="original")[1], "putting the colours back")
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
ok, text, _ = call("rule_options")
check("Keyboard languages turned on:\n- " in text and "GB are available now" in text, f"the languages and the free space: {text}")
language, name = text.split("Keyboard languages turned on:\n- ")[1].split("\n")[0].split(": ", 1)
ok, text, _ = call("set_rule", id=rule, kind="language", value=language, name="")
check(ok and f"language {language};" in text, f"a language: {text}")
check(f"changes to {name}" in call("remove_rule", id=call("set_rule", kind="language", value=language)[1].split("rule:")[1].split()[0])[1], "a language goes by its name")
ok, text, _ = call("set_rule", id=rule, value="")
check(ok and "language;" in text, f"any language: {text}")
refused("a language has no end", "ends", "set_rule", id=rule, ends=True)
ok, text, _ = call("set_rule", id=rule, kind="diskspace", value="25")
check(ok and "diskspace 25;" in text, f"free space: {text}")
refused("too little space", "From 5", "set_rule", id=rule, value="1")
refused("free space without an amount", "From 5", "set_rule", kind="diskspace")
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
refused("an answer to a camera", "signals only", "set_rule", kind="camera", until_answered=True)
check("until" not in call("set_rule", id=rule, kind="camera")[1].split("\n")[0], "a camera that waits for an answer")
call("set_rule", id=rule, kind="signal", value="build-done")
check("(off)" in call("set_rule", id=rule, on=False)[1], "turning a rule off")
check(call("remove_rule", id=rule)[0] and "Rules:" not in call("get_settings")[1], "removing a rule")
r = subprocess.run([glow, "--signal", "nothing"], capture_output=True, text=True)
check(r.returncode == 1 and r.stderr and not r.stdout, "a signal nobody waits for, from the command line")
for arguments, wanted in ((["--clear", "nothing"], 0), (["--clear", "a b"], 1), (["--clear"], 1), (["--signal", "nothing", "--clear", "nothing", "--project", "/tmp"], 1)):
    r = subprocess.run([glow, *arguments], capture_output=True, text=True)
    check(r.returncode == wanted and bool(r.stderr) == bool(wanted) and not r.stdout, f"{arguments} from the command line: {r}")
check("No timer" in call("timer")[1] and "timer_line: true" in call("get_settings")[1], "a timer that isn't there")
hidden, back = [call("change_settings", timer_line=on)[1] for on in (False, True)]
check("timer_line: false" in hidden and "timer_line: true" in back, "hiding the timer's line")
check("colours #FF8800" in call("customise", card="timer", colours=["#FF8800"])[1] and call("customise", card="timer", reset=True)[0], "the timer's card")
refused("a length that means nothing", "25m", "timer", set="soon")
refused("a timer of two days", "24 hours", "timer", set="48h")
refused("a timer with Glow closed", "running", "timer", set="25m")
refused("rounds with Glow closed", "running", "timer", set="rounds")
ok, text, _ = call("change_settings", round_work=50, round_break=10, round_long_break=30, round_count=2, rounds_go_on=True)
check(ok and all(s in text for s in ("round_work: 50", "round_break: 10", "round_long_break: 30", "round_count: 2", "rounds_go_on: true")), f"the lengths of rounds: {text}")
refused("a round of no minutes", "from 5", "change_settings", round_work=0)
refused("half a round", "whole", "change_settings", round_count=2.5)
check(call("change_settings", round_work=25, round_break=5, round_long_break=15, round_count=4, rounds_go_on=False)[0], "the lengths of rounds, as they were")
check(call("customise", card="round-break", effect="timer")[0] and call("customise", card="round-break", reset=True)[0], "the card of a break")
for asked, why in (("25m", "running"), ("rounds", "running"), ("skip", "running"), ("5 apples", "25m"), (None, "25m")):
    r = subprocess.run([glow, "-AppleLanguages", "(en)", "--timer"] + ([asked] if asked else []), capture_output=True, text=True)
    check(r.returncode == 1 and not r.stdout and why in r.stderr, f"--timer {asked}: {r.stderr}")
check("progress_line: true" in call("get_settings")[1] and "progress_line: false" in call("change_settings", progress_line=False)[1] and call("change_settings", progress_line=True)[0], "the line of a job")
check("colours #FF8800" in call("customise", card="progress", colours=["#FF8800"])[1] and call("customise", card="progress", reset=True)[0], "the card for the end of a job")
for given, why in (({}, "either"), ({"percent": 5, "state": "done"}, "either"), ({"percent": 101}, "from 0"), ({"percent": -1}, "from 0"), ({"percent": "40"}, "number"), ({"state": "finished"}, "busy"), ({"percent": 40, "name": "a\nb"}, "letters"),
                   ({"percent": 40, "name": "x" * 41}, "40 characters"), ({"percent": 40, "name": "build"}, "running"), ({"state": "done"}, "running")):
    refused(f"progress {given}", why, "progress", **given)
for arguments, why in ((["40"], "running"), (["40%", "--name", "build"], "running"), (["done", "--name", "Ταινία 2"], "running"), (["fast"], "busy"), (["101"], "100"), (["-5"], "busy"), ([], "busy"), (["40", "--name"], "40 characters"), (["40", "--name", "$(ls)"], "letters")):
    r = subprocess.run([glow, "-AppleLanguages", "(en)", "--progress", *arguments], capture_output=True, text=True)
    check(r.returncode == 1 and not r.stdout and why in r.stderr, f"--progress {arguments}: {r.stderr}")
# The examples in docs/progress.md as a shell runs them, with a stand-in for Glow and for the slow programs: what they send has to be what Glow reads.
with tempfile.TemporaryDirectory() as folder:
    def program(name, text):
        with open(os.path.join(folder, name), "w") as f: f.write("#!/bin/sh\n" + text + "\n")
        os.chmod(f.name, 0o755)
    program("Glow", f'echo "$*" >> {folder}/sent; exit 1'); program("sips", "exit 0"); program("ffprobe", "echo 20.000000")
    program("ffmpeg", "for t in N/A 0 5000000 19000000 20040000; do printf 'frame=1\\nout_time_us=%s\\nprogress=continue\\n' $t; done; [ ! -e broken ]")
    program("make", "[ ! -e broken ]")
    for f in ("a 1.png", "b.png", "c.png"): open(os.path.join(folder, f), "w").close()
    blocks = [b.split("```")[0] for b in open(os.path.join(os.path.dirname(__file__), "../docs/progress.md")).read().split("```sh\n")[1:]]
    wanted = [(["40", "done"],) * 2, (["33", "66", "100", "done"],) * 2, (["busy", "done"], ["busy", "fail"]), (["0.0", "25.0", "95.0", "100.0", "done"], ["0.0", "25.0", "95.0", "100.0", "fail"])]
    check(len(blocks) == len(wanted), "the examples in docs/progress.md")
    for block, both in zip(blocks, wanted):
        for shell in ("/bin/bash", "/bin/zsh"):
            for broken, words in enumerate(both):
                sent, mark = os.path.join(folder, "sent"), os.path.join(folder, "broken")
                for f in (sent, mark): os.path.exists(f) and os.remove(f)
                if broken: open(mark, "w").close()
                r = subprocess.run([shell, "-c", block.replace(home, os.path.join(folder, "Glow"))], cwd=folder, capture_output=True, text=True, timeout=20, env={"PATH": f"{folder}:/usr/bin:/bin"})
                got = open(sent).read().splitlines() if os.path.exists(sent) else []
                check([l.split()[1] for l in got] == words and not r.stderr, f"an example in docs/progress.md, in {shell}: {got} {r.stderr}")
                for l in set(got): check("running" in subprocess.run([glow, "-AppleLanguages", "(en)", *l.split(" ")], capture_output=True, text=True).stderr, f"Glow doesn't read “{l}”")
server.stdin.close(); check(server.wait(5) == 0, "it closes when the other side does")

# The same from the command line.
r = subprocess.run([glow, "--tool", "check_effect", "-AppleLanguages", "(en)"], input=json.dumps({"json": about, "metal": code}), capture_output=True, text=True)
path = r.stdout.strip().split("Picture: ")[-1]
check(r.returncode == 0 and os.path.isfile(path), "from the command line"); os.path.isfile(path) and os.remove(path)
check(subprocess.run([glow, "--tool", "read_effect"], input='{"id":"nobody"}', capture_output=True, text=True).returncode == 1, "a failure from the command line")
print(f"{count - bad} passed, {bad} failed"); sys.exit(bad > 0)
