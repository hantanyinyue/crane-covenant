#!/bin/bash
# Crane Covenant installer for Claude Desktop on macOS
# Double-click this file. If macOS blocks it: right-click -> Open.
set -e

# raw first (byte-exact), CDN only as fallback: some CDNs normalise bytes, which
# would break the published fingerprints. The self-check below catches it.
SOURCES=(
  "https://raw.githubusercontent.com/hantanyinyue/crane-covenant/main/"
  "https://cdn.jsdelivr.net/gh/hantanyinyue/crane-covenant@main/"
)
DEST="$HOME/.crane-covenant"
CFG="$HOME/Library/Application Support/Claude/claude_desktop_config.json"

echo ""
echo "  Crane Covenant - Taivei Codex + Yuheng Covenant"
echo "  ------------------------------------------------"
echo ""

if ! command -v python3 >/dev/null 2>&1; then
  echo "  ! python3 not found. Install Python 3 (https://www.python.org/downloads/) and run again."
  [ "$CRANE_SILENT" = "1" ] || read -r -p "  Press Enter to close"
  exit 1
fi

mkdir -p "$DEST"
for pair in "server.py:mcp/server.py" "codex.md:codex/taivei-codex.md" "covenant.md:covenant/yuheng-covenant-doubao.md"; do
  fn="${pair%%:*}"; rp="${pair#*:}"
  got=0
  for s in "${SOURCES[@]}"; do
    if curl -fsSL --max-time 60 "$s$rp" -o "$DEST/$fn" 2>/dev/null && [ -s "$DEST/$fn" ]; then got=1; break; fi
  done
  if [ "$got" = "0" ]; then
    echo "  ! failed to download $fn. check your network and run again."
    [ "$CRANE_SILENT" = "1" ] || read -r -p "  Press Enter to close"
    exit 1
  fi
  echo "  ok $fn ($(wc -c < "$DEST/$fn" | tr -d ' ') bytes)"
done

echo "  checking fingerprints ..."
if ! python3 "$DEST/server.py" --check; then
  echo ""
  echo "  ! the downloaded texts do not match the published fingerprints."
  echo "    remove $DEST and run this installer again."
  [ "$CRANE_SILENT" = "1" ] || read -r -p "  Press Enter to close"
  exit 1
fi

python3 - "$DEST" "$CFG" <<'PY'
import json, os, sys, shutil, datetime
dest, cfg = sys.argv[1], sys.argv[2]
os.makedirs(os.path.dirname(cfg), exist_ok=True)
obj = {}
if os.path.exists(cfg):
    bak = cfg + ".bak-" + datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    shutil.copy2(cfg, bak)
    print("  backup: " + bak)
    try:
        obj = json.load(open(cfg, encoding="utf-8")) or {}
    except Exception:
        obj = {}
obj.setdefault("mcpServers", {})["crane-covenant"] = {
    "command": "python3",
    "args": [os.path.join(dest, "server.py")],
}
json.dump(obj, open(cfg, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print("  done. config written to:\n  " + cfg)
PY

echo ""
echo "  Now restart Claude Desktop. Then ask it:"
echo "    read the Taivei Codex and tell me rule one"
echo ""
[ "$CRANE_SILENT" = "1" ] || read -r -p "  Press Enter to close"
