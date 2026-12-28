#!/usr/bin/env bash
#
# One command to go from a fresh clone to a running app.
#
#   ./scripts/setup.sh
#
# Installs, regenerates everything that is generated, builds, tests, and then
# tells you what to run. It is idempotent — running it again after editing the
# catalog is the normal way to pick up the change.
#
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

step() { printf '\n\033[1;36m→ %s\033[0m\n' "$1"; }

step "Checking prerequisites"
node_version="$(node --version 2>/dev/null || true)"
if [[ -z "$node_version" ]]; then
  echo "Node is required (20 or newer). https://nodejs.org" >&2
  exit 1
fi
major="${node_version#v}"
major="${major%%.*}"
if (( major < 20 )); then
  echo "Node $node_version is too old; 20 or newer is required." >&2
  exit 1
fi
echo "  node $node_version"

if [[ -n "${VIRTUAL_ENV:-}" ]]; then
  py="$VIRTUAL_ENV/bin/python"
  echo "  using the active virtualenv: $VIRTUAL_ENV"
else
  if [[ ! -x .venv/Scripts/python.exe ]]; then
    python -m venv .venv
  fi
  py="$PWD/.venv/Scripts/python.exe"
  echo "  using .venv (activate it with: source .venv/Scripts/activate)"
fi

step "Installing dependencies"
npm install --no-fund --no-audit
"$py" -m pip install --quiet --upgrade pip
"$py" -m pip install --quiet -e ./apps/server pytest httpx

step "Generating the skills"
"$py" scripts/build_skills.py

step "Building"
npm run --silent build

step "Testing"
npm test --silent
"$py" -m pytest apps/server/tests -q

cat <<'DONE'

Ready.

  .venv/Scripts/python.exe -m uvicorn health_expert.doors.http:app \
      --port 8080 --app-dir apps/server/src

Open http://127.0.0.1:8080 and paste a DeepSeek API key when asked, or skip
the form entirely with the 脚本模式 button — the whole agent runs on a canned
model, no key and no cost.

The Catalog tab needs no key at all — it renders every worked example with the
A2UI SDK and no model in the path, so it is the fastest way to see A2UI render.

Other things you can do:

  npm run dev:web    Vite with hot reload on :5173, using the server on :8080
  npm run check      the generated skills are current
DONE
