#!/usr/bin/env bash
# Puts Rocket at one commit of the public repo on its Fly.io computer (a Sprite), then restarts it.
# Each commit gets its own folder under releases/, so a failed build never touches the running one.
set -euo pipefail
C="$1"; APP="${ROCKET_APP_DIR:-/home/sprite/rocket}"
[[ "$C" =~ ^[0-9a-f]{40}$ ]] || { echo "bad commit"; exit 1; }
R="$APP/releases/$C"
echo "$(date -u +%FT%TZ) updating to $C"
if [ ! -f "$R/COMMIT" ]; then
  rm -rf "$R.tmp"; mkdir -p "$R.tmp"; cd "$R.tmp"
  git init -q
  git remote add origin https://github.com/2c2bhdhw9z-cell/Rocket.git
  git fetch -q --depth 1 origin "$C"
  git checkout -q FETCH_HEAD
  cd worker
  # The service runs with NODE_ENV=production, which would leave out the compiler; the build needs it.
  NODE_ENV=development npm ci --include=dev --ignore-scripts --no-audit --no-fund --loglevel=error
  NODE_ENV=development npm run build --silent
  [ -f dist/main.js ] || { echo "build made no dist/main.js"; exit 1; }
  npm prune --omit=dev --loglevel=error
  echo "$C" > "$R.tmp/COMMIT"
  rm -rf "$R" && mv "$R.tmp" "$R"
fi
ln -sfn "$R" "$APP/current.new" && mv -Tf "$APP/current.new" "$APP/current"
# Keep the newest three releases.
ls -1dt "$APP"/releases/*/ 2>/dev/null | tail -n +4 | xargs -r rm -rf
# The launcher the service runs (made once).
if [ ! -x "$APP/run.sh" ]; then
  printf '#!/usr/bin/env bash\nexport PORT=8080 NODE_ENV=production\nexec node %s/current/worker/dist/main.js\n' "$APP" > "$APP/run.sh"
  chmod +x "$APP/run.sh"
fi
echo "$(date -u +%FT%TZ) restarting on $C"
if sprite-env services get rocket >/dev/null 2>&1; then sprite-env services restart rocket
else sprite-env services create rocket --cmd "$APP/run.sh" --dir "$APP" --http-port 8080 --no-stream; fi
