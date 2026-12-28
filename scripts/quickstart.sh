#!/usr/bin/env bash
#
# Sets up and starts HealthExpert: the Python server and the React client.
#
#   ./scripts/quickstart.sh
#
# Needs Python 3.11+ and Node 20+. Then open http://127.0.0.1:8080.
# Set PORT to use another port. Run it again at any time; it picks up changes.
#
# With no DEEPSEEK_API_KEY, the app runs in scripted mode (paste nothing and
# pick "脚本模式" in the key form): the whole agent loop runs on a canned model,
# no key and no network.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

port="${PORT:-8080}"

step() { printf '\n\033[1;36m→ %s\033[0m\n' "$1"; }
fail() {
  echo "$1" >&2
  exit 1
}

step "Checking what is installed"
if command -v python >/dev/null; then
  python_cmd=python
elif command -v python3 >/dev/null; then
  python_cmd=python3
else
  fail "Python 3.11 or newer is required: https://www.python.org/downloads/"
fi
# On Windows, `python3` is often the Store stub: only count it when it runs.
"$python_cmd" -c 'import sys; sys.exit(sys.version_info < (3, 11))' 2>/dev/null ||
  fail "Python 3.11 or newer is required; this is $("$python_cmd" --version 2>/dev/null || echo unknown)."
echo "  $("$python_cmd" --version)"
command -v node >/dev/null || fail "Node 20 or newer is required: https://nodejs.org"
node -e 'process.exit(Number(process.versions.node.split(".")[0]) < 20 ? 1 : 0)' ||
  fail "Node 20 or newer is required; this is $(node --version)."
echo "  node $(node --version)"

step "The Python server"
if [[ -n "${VIRTUAL_ENV:-}" ]]; then
  py="$VIRTUAL_ENV/bin/python"
else
  [[ -x .venv/Scripts/python.exe ]] || "$python_cmd" -m venv .venv
  py="$PWD/.venv/Scripts/python.exe"
fi
"$py" -m pip install --quiet --upgrade pip
"$py" -m pip install --quiet -e apps/server
echo "  installed into ${VIRTUAL_ENV:-.venv}"

step "The React client"
npm install --no-fund --no-audit --loglevel=error
npm run --silent build

step "Starting on port $port"
echo "  React:   http://127.0.0.1:$port"
if [[ -z "${DEEPSEEK_API_KEY:-}" ]]; then
  echo "  No DEEPSEEK_API_KEY set: pick 脚本模式 in the app, or paste a key."
else
  echo "  Using the deployment's DEEPSEEK_API_KEY."
fi
echo "  Stop with Ctrl+C."
echo
exec "$py" -m uvicorn health_expert.doors.http:app --host 127.0.0.1 --port "$port" --app-dir apps/server/src
