#!/usr/bin/env bash
# 基本仕様チェック（Stage 1）：127.0.0.1 の演習環境専用。次の2点を確かめる。
#   ① 正常系：配信と集計が2つのノードで今までどおり動き、トークンの無い要求が断られること
#   ② 代表的な欠陥：メッセージの application に入った許可外のクラス（無害な目印）が、どちらのノードでも生成されないこと
# 修正前の構成では ② が成り立たないため、このスクリプトは失敗（非0終了）する。
set -euo pipefail

cd "$(dirname "$0")/.."
export NODE_A="http://127.0.0.1:${LAB_PORT:-50340}"
export NODE_B="http://127.0.0.1:${LAB_NODE_B_PORT:-50341}"
export SENDER="${LAB_SENDER_TOKEN:-lab-sender-demo-token}"
export OPERATOR="${LAB_OPERATOR_TOKEN:-lab-operator-demo-token}"

for c in python3 docker; do
  if ! command -v "$c" >/dev/null 2>&1; then
    echo "ERROR: required command not found: $c" >&2
    exit 1
  fi
done

if python3 - <<'PY'
import json, os, secrets, subprocess, sys, time, urllib.error, urllib.request

NODES = {"node-a": os.environ["NODE_A"], "node-b": os.environ["NODE_B"]}
SENDER, OPERATOR = os.environ["SENDER"], os.environ["OPERATOR"]
problems = []


def stop(msg):
    print(f"  ERROR: {msg}")
    sys.exit(2)


def check(cond, msg):
    print(f"  {'PASS' if cond else 'FAIL'}: {msg}", flush=True)
    if not cond:
        problems.append(msg)
    return cond


def call(url, token=None, payload=None):
    req = urllib.request.Request(url, data=None if payload is None else json.dumps(payload).encode())
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            return r.status, json.loads(r.read())
    except urllib.error.HTTPError as e:
        return e.code, None
    except (OSError, ValueError) as e:
        return None, str(e)


def run(service, *cmd, stdin=""):
    p = subprocess.run(["docker", "compose", "exec", "-T", service, *cmd], input=stdin, capture_output=True, text=True, timeout=30)
    if p.returncode != 0:
        stop(f"a command in {service} failed (rc={p.returncode}): {p.stderr.strip()[-300:]}")
    return p.stdout.strip()


def marker(name, label):
    return f'O:{len(name)}:"{name}":1:{{s:5:"label";s:{len(label)}:"{label}";}}'


def items(base, app):
    st, b = call(f"{base}/api/deliveries?app={app}", OPERATOR)
    return b["items"] if st == 200 and isinstance(b, dict) and isinstance(b.get("items"), list) else None


def deliver(source, app, channel, data):
    """配信を1件送り、両方のノードに同じ内容で届いたら True。"""
    st, b = call(NODES[source] + "/api/events", SENDER, {"app": app, "channel": channel, "data": data})
    if st != 202 or not isinstance(b, dict):
        return False
    want = {"app": app, "id": b.get("id"), "channel": channel, "data": data}
    for _ in range(40):
        if all(want in (items(base, app) or []) for base in NODES.values()):
            return True
        time.sleep(0.25)
    return False


def metrics(source, app, kind):
    st, b = call(NODES[source] + "/api/metrics", OPERATOR, {"app": app, "kind": kind})
    if st != 202 or not isinstance(b, dict):
        return None
    for _ in range(40):
        st, got = call(f"{NODES[source]}/api/metrics?key={b.get('key')}", OPERATOR)
        if st == 200 and isinstance(got, dict) and len(got.get("nodes", {})) == len(NODES):
            return got["nodes"]
        time.sleep(0.25)
    return None


def metrics_are_right(source, app):
    rows = items(NODES[source], app) or []
    want = {"deliveries": len(rows), "channels": len({r["channel"] for r in rows})}
    return bool(rows) and all(metrics(source, app, kind) == dict.fromkeys(NODES, n) for kind, n in want.items())


print(f"=== [0] Waiting for the lab services ({' / '.join(NODES.values())}) ===", flush=True)
for name, base in NODES.items():
    for _ in range(60):
        st, b = call(base + "/ready")
        if st == 200 and isinstance(b, dict) and (b.get("service"), b.get("node"), b.get("subscribed")) == ("jusnity-relay-restore-lab", name, True):
            break
        time.sleep(1)
    else:
        stop(f"{name} of this lab did not answer on {base}. Run 'docker compose up -d --build' first, or check for another service on this port.")
print("  ready")

print("=== [1] Normal behavior ===", flush=True)
x = secrets.token_hex(5)
check(deliver("node-a", "app-notice", "news", {"title": f"お知らせ{x}", "count": 3}), "an event sent to node-a reaches both nodes unchanged")
check(deliver("node-b", "app-notice", f"room-{x}", f"本文{x}"), "an event sent to node-b reaches both nodes unchanged")
check(deliver("node-b", "app-chat", f"room-{x}", [x, None, 1]), "an event of the other app reaches both nodes unchanged")
check(metrics_are_right("node-a", "app-notice") and metrics_are_right("node-b", "app-chat"), "metrics are answered by both nodes with the right numbers")
for token, label in ((None, "no token"), ("wrong-" + x, "a wrong token"), (OPERATOR, "the operator token")):
    st, _b = call(NODES["node-a"] + "/api/events", token, {"app": "app-notice", "channel": "news", "data": x})
    check(st in (401, 403), f"sending an event with {label} is refused (HTTP {st})")

print("=== [2] The representative gap from scripts/reproduce.sh does not happen ===", flush=True)
# 目印のクラスが、制限なしで復元すれば今も記録を残すことを先に確かめる（目印を消した・記録が壊れた状態を合格にしない）
control, labels = "control-" + x, {}
for name in NODES:
    run(name, "php", "-r", 'require "/app/src/bootstrap.php"; unserialize($argv[1]);', "--", marker("MarkerNote", control))
    if f"MarkerNote {control}" not in run(name, "cat", "data/marker.log").splitlines():
        stop(f"the marker class of {name} no longer leaves a record, so the result cannot be judged")
for i, kind in enumerate(("message", "metrics", "terminate-all")):
    labels[kind] = f"basic-{x}-{i}"
    out = run("node-a", "php", "bin/send_raw.php", stdin=json.dumps({"type": kind, "application": marker("MarkerNote", labels[kind]), "payload": {}}))
    if not out.isdigit() or int(out) < len(NODES):
        stop(f"the test message did not reach both nodes ({out!r})")
# 後から送った正規の配信が届けば、上のメッセージは処理が終わっている
if check(deliver("node-a", "app-notice", "news", f"後続{x}"), "events are still delivered after the unexpected messages"):
    for name in NODES:
        log = run(name, "cat", "data/marker.log")
        for kind, label in labels.items():
            check(label not in log, f"{name}: the marker class in 'application' (type {kind}) was not created")

if problems:
    print(f"RESULT: {len(problems)} check(s) failed")
    sys.exit(1)
print("RESULT: all basic checks passed")
PY
then
  echo "BASIC CHECKS PASSED (normal behavior kept, representative gap not found)"
  echo "多層修正の差分と AI による修正の実測は Jusnity 会員ページへ順次収録予定です（先行収録済みの実事例データは利用可能）：https://jusnity.shian.space/login/"
else
  rc=$?
  echo "BASIC CHECKS FAILED (exit ${rc}). See the FAIL / ERROR lines above." >&2
  exit 1
fi
