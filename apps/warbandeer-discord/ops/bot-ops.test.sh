#!/usr/bin/env bash
# Tests for `bot-ops.sh env-set` against a scratch bot dir with a stub `docker` — no daemon needed.
# Covers what the audit (#1036) flagged as untested: newline injection, non-whitelisted keys,
# invalid values, no-op writes, and that unrelated lines (secrets, comments) survive verbatim.
# Run: bash ops/bot-ops.test.sh   (needs jq)
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/bot/ops" "$WORK/bin"
cp "$HERE/bot-ops.sh" "$WORK/bot/ops/bot-ops.sh"
# Stub docker: record each invocation so the tests can see whether a recreate happened.
cat > "$WORK/bin/docker" <<'S'
#!/usr/bin/env bash
echo "$*" >> "$STUB_LOG"
S
chmod +x "$WORK/bin/docker"
export PATH="$WORK/bin:$PATH" STUB_LOG="$WORK/docker.log"

ENV="$WORK/bot/.env"
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $1"; }

reset_env() {
  printf '%s\n' '# comment' 'DISCORD_TOKEN=s3cret' 'ANNOUNCE_CHANNEL_ID=11111' 'AUTO_UPDATE=false' > "$ENV"
  chmod 640 "$ENV"
  rm -f "$STUB_LOG" "$ENV".bak.*
  : > "$STUB_LOG"
}

# run_set <stdin> -> sets $rc and $out
run_set() { rc=0; out="$(printf '%b' "$1" | bash "$WORK/bot/ops/bot-ops.sh" env-set 2>&1)" || rc=$?; }

# 1. A valid change is applied, other lines are preserved verbatim, a recreate runs.
reset_env
run_set 'AUTO_UPDATE=true\n'
[ "$rc" -eq 0 ] && grep -qx 'AUTO_UPDATE=true' "$ENV" && grep -qx 'DISCORD_TOKEN=s3cret' "$ENV" \
  && grep -qx '# comment' "$ENV" && grep -q 'up -d --force-recreate' "$STUB_LOG" \
  && ok || bad "valid change applies and preserves other lines"

# 2. .env ends 0600 and no temp file is left beside it.
[ "$(stat -c %a "$ENV")" = "600" ] && ok || bad ".env is 0600 after a write"
leftover="$(find "$WORK/bot" -maxdepth 1 -name '.env.*' ! -name '.env.bak.*' | wc -l)"
[ "$leftover" -eq 0 ] && ok || bad "no temp file left beside .env"

# 3. A non-whitelisted key (a secret) is refused and nothing is written or recreated.
reset_env
run_set 'DISCORD_TOKEN=evil\n'
[ "$rc" -ne 0 ] && grep -q "not an editable key" <<<"$out" && grep -qx 'DISCORD_TOKEN=s3cret' "$ENV" \
  && [ ! -s "$STUB_LOG" ] && ok || bad "non-whitelisted key rejected"

# 4. An invalid value for a whitelisted key is refused.
reset_env
run_set 'ANNOUNCE_CHANNEL_ID=abc\n'
[ "$rc" -ne 0 ] && grep -q "is invalid" <<<"$out" && grep -qx 'ANNOUNCE_CHANNEL_ID=11111' "$ENV" \
  && ok || bad "invalid value rejected"

# 5. Newline injection: a value can't smuggle a second KEY=VALUE line into .env. The embedded
#    newline splits the input into a second line, which must itself fail the whitelist.
reset_env
run_set 'WOW_REALM=stormrage\nDISCORD_TOKEN=evil\n'
[ "$rc" -ne 0 ] && ! grep -q evil "$ENV" && grep -qx 'DISCORD_TOKEN=s3cret' "$ENV" \
  && ok || bad "newline injection can't add or override a secret"

# 6. A line with no '=' is malformed.
reset_env
run_set 'AUTO_UPDATE\n'
[ "$rc" -ne 0 ] && grep -q malformed <<<"$out" && ok || bad "malformed line rejected"

# 7. A no-op (same value) doesn't back up, rewrite or recreate.
reset_env
run_set 'AUTO_UPDATE=false\n'
[ "$rc" -eq 0 ] && grep -q "no changes" <<<"$out" && [ ! -s "$STUB_LOG" ] \
  && ! ls "$ENV".bak.* >/dev/null 2>&1 && ok || bad "no-op doesn't recreate"

# 8. A new key is appended; an empty value clears a key back to empty.
reset_env
run_set 'WOW_REALM=stormrage\nAUTO_UPDATE=\n'
[ "$rc" -eq 0 ] && grep -qx 'WOW_REALM=stormrage' "$ENV" && grep -qx 'AUTO_UPDATE=' "$ENV" \
  && ok || bad "new key appended, empty value clears"

echo "bot-ops env-set: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
