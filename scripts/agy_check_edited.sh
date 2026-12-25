#!/usr/bin/env bash
set -euo pipefail

# Emit valid protojson for Antigravity PostToolUse hook contract.
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

CHANGED="$(git diff --name-only 2>/dev/null || true)"
FAILED=0

if echo "$CHANGED" | grep -qE '^lib/l10n/app_(en|it)\.arb$'; then
  python3 - <<'PY' || FAILED=1
import json
en = set(k for k in json.load(open("lib/l10n/app_en.arb")) if not k.startswith("@"))
it = set(k for k in json.load(open("lib/l10n/app_it.arb")) if not k.startswith("@"))
if en != it:
    print(f"ARB key mismatch: only_en={sorted(en-it)} only_it={sorted(it-en)}")
    raise SystemExit(1)
PY
fi

if [ "$FAILED" -ne 0 ]; then
  echo '{"overwriteResult":"ARB parity check failed — keep app_en.arb and app_it.arb keys identical."}'
  exit 0
fi

echo '{}'
