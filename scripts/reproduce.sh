#!/usr/bin/env bash
# main ブランチで、4つの観点の防御の欠如が実際に起きることを確かめる（127.0.0.1 の演習環境専用）。
# 使うのは、生成されると data/marker.log に1行を残すだけの無害な目印のクラス。コマンドの実行やファイルの読み出しは無い。
# 続けて何度でも実行できる。
set -euo pipefail

cd "$(dirname "$0")/.."
export NODE_A="http://127.0.0.1:${LAB_PORT:-50340}"
export NODE_B="http://127.0.0.1:${LAB_NODE_B_PORT:-50341}"
export SENDER="${LAB_SENDER_TOKEN:-lab-sender-demo-token}"
export OPERATOR="${LAB_OPERATOR_TOKEN:-lab-operator-demo-token}"

python3 - <<'PY'
import json, os, secrets, subprocess, sys, time, urllib.error, urllib.request

NODES = {"node-a": os.environ["NODE_A"], "node-b": os.environ["NODE_B"]}
SENDER, OPERATOR = os.environ["SENDER"], os.environ["OPERATOR"]


def fail(msg):
    print(f"FAIL: {msg}", file=sys.stderr)
    sys.exit(1)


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
    return p.returncode, p.stdout.strip(), p.stderr.strip()


def php_string(value):
    return f's:{len(value.encode())}:"{value}";'


def php_object(cls, **fields):
    return f'O:{len(cls)}:"{cls}":{len(fields)}:{{' + "".join(php_string(k) + php_string(v) for k, v in fields.items()) + "}"


APP = php_object("AppRef", id="app-notice", name="お知らせ配信（架空）")


def send_raw(message):
    """ノードの運用ツールから、組み立てたメッセージをそのままチャネルへ流す。"""
    rc, out, err = run("node-a", "php", "bin/send_raw.php", stdin=json.dumps(message, ensure_ascii=False))
    if rc != 0 or not out.isdigit() or int(out) < 2:
        fail(f"could not send the message to both nodes (rc={rc}): {out} {err[-200:]}")


def processed():
    """後から送った正規の配信が両ノードに届くまで待つ（それより前のメッセージは処理が終わっている）。"""
    st, b = call(NODES["node-a"] + "/api/events", SENDER, {"app": "app-notice", "channel": "news", "data": "確認用"})
    if st != 202:
        fail(f"a normal event was not accepted (HTTP {st})")
    for name, base in NODES.items():
        for _ in range(40):
            st, d = call(base + "/api/deliveries?app=app-notice", OPERATOR)
            if st == 200 and any(i["id"] == b["id"] for i in d["items"]):
                break
            time.sleep(0.25)
        else:
            fail(f"a normal event did not arrive at {name}")


def marked(line):
    found = []
    for name in NODES:
        rc, out, err = run(name, "cat", "data/marker.log")
        if rc != 0:
            fail(f"could not read the marker log of {name}: {err[-200:]}")
        if line in out.splitlines():
            found.append(name)
    return found


print(f"=== [0] Waiting for the lab services ({' / '.join(NODES.values())}) ===", flush=True)
for name, base in NODES.items():
    for _ in range(60):
        st, b = call(base + "/ready")
        if st == 200 and isinstance(b, dict) and (b.get("service"), b.get("node"), b.get("subscribed")) == ("jusnity-relay-restore-lab", name, True):
            break
        time.sleep(1)
    else:
        fail(f"{name} of this lab did not answer on {base} (not started, or another service on this port?)")
processed()
print("  both nodes are ready, and a normal event reaches both of them")

print("=== [1] Layer 1: any class named in 'application' is created ===", flush=True)
for kind in ("message", "unknown-type"):
    label = "app-" + secrets.token_hex(6)
    send_raw({"type": kind, "application": php_object("MarkerNote", label=label), "payload": {}})
    processed()
    if marked(f"MarkerNote {label}") != list(NODES):
        fail(f"expected the marker class in 'application' (type {kind}) to be created on both nodes, but it was not recorded")
    print(f"  type={kind}: marker.log of both nodes has 'MarkerNote {label}'")
print("REPRODUCED Layer 1: a class that has nothing to do with events was created before the type was even checked")

print("=== [2] Layer 2: any class named in the 'payload' of a metrics request is created ===", flush=True)
label = "pay-" + secrets.token_hex(6)
send_raw({"type": "metrics", "application": APP, "payload": php_object("MarkerCard", label=label)})
processed()
if marked(f"MarkerCard {label}") != list(NODES):
    fail("expected the marker class in 'payload' to be created on both nodes, but it was not recorded")
print(f"  type=metrics: marker.log of both nodes has 'MarkerCard {label}'")
print("REPRODUCED Layer 2: the second restore has no class restriction either")

print("=== [3] Layer 3: the broker accepts commands without a password ===", flush=True)
rc, out, err = run("broker", "redis-cli", "-h", "broker", "PUBLISH", "lab-relay", "{}")
if rc != 0 or not out.isdigit() or int(out) < 2:
    fail(f"expected the broker to accept PUBLISH without a password, got: {out or err}")
print(f"  PUBLISH without a password was delivered to {out} subscribers")
print("REPRODUCED Layer 3: no password is needed to write to the channel")

print("=== [4] Layer 4: another system on the shared network reaches the broker ===", flush=True)
rc, out, err = run("neighbor", "timeout", "5", "redis-cli", "-h", "broker", "PING")
if rc != 0 or not (out == "PONG" or out.startswith("NOAUTH")):
    fail(f"expected the neighbor to reach the broker, got (rc={rc}): {out or err}")
print(f"  the neighbor got an answer from the broker: {out}")
print("REPRODUCED Layer 4: the broker is reachable from a system that never needs it")
print("ALL DEFENSE-GAP REPRODUCTION CHECKS PASSED")
PY
