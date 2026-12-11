#!/bin/sh
# Dry-run tests for clank. Each case runs "clank -N ..." with HOME in a scratch
# directory that holds one session per account and compares what it prints with
# what it should print. Claude Code is not needed; jq is.
#
# usage: sh test.sh [SHELL]    the shell to run clank with: bash (the default),
#                              or zsh; on macOS /bin/bash is 3.2

here=$(cd "$(dirname "$0")" && pwd)
bash_bin=${1:-bash}
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT

# One session per account: personal (the default dir) on Fable, work on Opus.
P=11111111-1111-4111-8111-111111111111
W=22222222-2222-4222-8222-222222222222
mkdir -p "$tmp/.claude/projects/demo" "$tmp/.claude-work/projects/demo"
echo '{"type":"assistant","message":{"model":"claude-fable-5-2"}}' \
  > "$tmp/.claude/projects/demo/$P.jsonl"
echo '{"type":"assistant","message":{"model":"claude-opus-5-5"}}' \
  > "$tmp/.claude-work/projects/demo/$W.jsonl"

work="export CLAUDE_CONFIG_DIR=$tmp/.claude-work"
personal="unset CLAUDE_CONFIG_DIR"
fable_env="export CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION=false"
other_env="unset CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION"

lines() { printf '%s\n' "$@"; }

fails=0
pass() { echo "ok    $1"; }
fail() { fails=$((fails + 1)); printf 'FAIL  %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3"; }

# expect NAME WANT [clank args...]: run "clank -N args" in a clean environment
# (plus $EXTRA_ENV) and compare its output with WANT.
EXTRA_ENV=
expect() {
  name=$1 want=$2; shift 2
  got=$(env -u CLAUDE_CONFIG_DIR -u CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION \
        HOME="$tmp" $EXTRA_ENV "$bash_bin" "$here/clank" -N "$@" 2>&1)
  if [ "$got" = "$want" ]; then pass "$name"; else fail "$name" "$want" "$got"; fi
}

expect "the default model, Opus, runs on work" \
  "$(lines "$work" "$other_env" 'claude --model opus')"
expect "-o is Opus, on work" "$(lines "$work" "$other_env" 'claude --model opus')" -o
expect "-f is Fable, on personal, with its variable" \
  "$(lines "$personal" "$fable_env" 'claude --model fable')" -f
expect "-a wins over the model's account" \
  "$(lines "$work" "$fable_env" 'claude --model fable')" -m fable -a work
expect "-s is Sonnet; effort and permission mode" \
  "$(lines "$personal" "$other_env" \
      'claude --model sonnet --effort high --permission-mode auto')" -s -e high -A
expect "--set pairs fold into one --settings" \
  "$(lines "$work" "$other_env" \
      "claude --model opus --settings '{\"outputStyle\":\"Explanatory\",\"permissions\":{\"defaultMode\":\"plan\"},\"cleanupPeriodDays\":30}'")" \
  --set outputStyle=Explanatory --set permissions.defaultMode=plan --set cleanupPeriodDays=30
expect "a quoted --set value stays a string" \
  "$(lines "$work" "$other_env" \
      "claude --model opus --settings '{\"env\":{\"CLAUDE_CODE_EXPERIMENTAL_CODE_MODE\":\"1\"}}'")" \
  --set 'env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE="1"'
expect "claude's own arguments go after --" \
  "$(lines "$work" "$other_env" "claude --model opus -p 'two words'")" -- -p 'two words'
expect "an apostrophe in an argument is quoted" \
  "$(lines "$work" "$other_env" "claude --model opus -p 'it'\\''s'")" -- -p "it's"
expect "a resume finds the personal transcript and its model" \
  "$(lines "$personal" "$fable_env" "claude --resume $P")" -- --resume "$P"
expect "a resume finds the work transcript" \
  "$(lines "$work" "$other_env" "claude --resume $W")" -- --resume "$W"
expect "-m on a resume is passed on" \
  "$(lines "$work" "$other_env" "claude --model sonnet --resume $W --fork-session")" \
  -m sonnet -- --resume "$W" --fork-session

EXTRA_ENV="CLAUDE_CONFIG_DIR=/elsewhere CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION=false"
expect "inherited variables are cleared" \
  "$(lines "$personal" "$other_env" 'claude --model sonnet')" -m sonnet
EXTRA_ENV=

expect "an unknown option is an error" \
  "clank: unknown option '-x' (claude's own options go after --)" -x
expect "an unknown account is an error" "clank: no account named 'home'" -a home
expect "--set needs KEY=VALUE" "clank: --set expects KEY=VALUE, got 'outputStyle'" --set outputStyle
mv "$tmp/.claude-work" "$tmp/off"
expect "a missing account dir is an error" \
  "clank: $tmp/.claude-work does not exist: set up the work account first"
mv "$tmp/off" "$tmp/.claude-work"

# README.md shows clank's setup block; the two must not drift apart.
readme_block=$(awk '/<!-- same as in clank/ { f = 1; next }
                    f && /^```bash/ { g = 1; next }
                    g && /^```/ { exit }
                    g' "$here/README.md")
clank_block=$(awk '/^# ---- Your setup/ { f = 1 } /^# ---- The launcher/ { exit } f' "$here/clank")
if [ -n "$clank_block" ] && [ "$readme_block" = "$clank_block" ]; then
  pass "README's setup block matches clank"
else
  fail "README's setup block matches clank" "(the block in clank)" "(README.md's differs)"
fi

if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
