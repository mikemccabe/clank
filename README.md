# clank -- a launcher for Claude Code

Claude Code takes a flag for almost everything, but some needs fall
between the flags: two accounts on one machine, rules such as "Opus runs
on the work account", a setting for one session without editing
`settings.json`, and a resume that comes back on the right account. A
small launcher script is the place for those choices. This repo has one,
`clank` (**CLA**ude lau**N**cher **K**it; about 120 lines of bash, plus
comments), the reasoning behind it, and ways to grow it.

The page is written for people and for coding agents alike. To get a
launcher of your own, you can hand it to your agent: *Following
https://github.com/mikemccabe/clank, make me a launcher for my
setup.* [Building one](#building-one) is the part it needs.

## Try it

```sh
git clone https://github.com/mikemccabe/clank
cd clank
sh test.sh             # the dry-run tests; no Claude Code needed
./clank -N -f          # what a launch would run, without running it
```

`clank` runs under bash 3.2 or later (macOS's own is 3.2) and under zsh,
and needs jq and Claude Code. Put it on your `PATH` as it is, or under a
name of your own ([Building one](#building-one), step 3). The script
itself: https://github.com/mikemccabe/clank/blob/main/clank

```sh
clank                                # Opus, on the work account
clank -f                             # Fable, on the personal account
clank -s -e high -A                  # Sonnet, high effort, auto permission mode
clank -m haiku                       # any model, by alias or full name
clank --set outputStyle=Explanatory  # this session only; settings.json untouched
clank -- --resume 3f9c2e1a-...       # on whichever account holds that session
clank -- -n release-notes            # claude's own options go after --
```

The dry run, `-N`, prints the environment and the command:

```
$ clank -N -f
unset CLAUDE_CONFIG_DIR
export CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION=false
claude --model fable
```

## Your setup

Everything particular to one setup sits at the top of `clank`: the
accounts, the default model, and the rules. The rest of the script
follows them.

<!-- same as in clank; test.sh checks -->
```bash
# ---- Your setup --------------------------------------------------------------

ACCOUNTS=(personal work)
DEFAULT_MODEL=opus

# Each account's config dir. Empty means Claude Code's default, ~/.claude
# (with ~/.claude.json beside it, not inside). For that one CLAUDE_CONFIG_DIR
# is unset, never set to ~/.claude.
account_dir() {
  case $1 in
    personal) echo "" ;;
    work)     echo "$HOME/.claude-work" ;;
    *)        return 1 ;;
  esac
}

# The account each model runs on.
model_account() {
  case $1 in
    *opus*) echo work ;;
    *)      echo personal ;;
  esac
}

# Environment for one model only: set for that model and unset for the others,
# since a launch from inside a session inherits that session's environment.
model_env() {
  case $1 in
    *fable*) export CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION=false ;;
    *)       unset CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION ;;
  esac
}

# The variables the dry run (-N) shows.
SHOW_ENV=(CLAUDE_CONFIG_DIR CLAUDE_CODE_ENABLE_PROMPT_SUGGESTION)
```

## What a launch chooses

| Choice | In clank | Becomes | Note |
|---|---|---|---|
| Account | `-a`, or by rule | `CLAUDE_CONFIG_DIR` | unset for the default account |
| Model | `-m`, or `-o` `-s` `-f` | `--model` | the rules go by it |
| Effort | `-e` | `--effort` | Claude Code can also keep one per model |
| Permission mode | `-A` | `--permission-mode auto` | |
| Settings for one session | `--set KEY=VALUE` | one `--settings` object | never written to `settings.json` |
| Environment | by rule | exported, or unset | read once, at launch |
| Anything else | after `--` | passed as it is | |

## Rules

- **Account**: `-a` if given; for a resume by session id, the account
  whose config dir holds that session's transcript, since claude looks
  only in its own; otherwise the model's account (`model_account`).
- **The model the rules go by**: `-m`; for a resume, the model the
  session last used, read from its transcript; otherwise
  `DEFAULT_MODEL`.
- **`--model` is passed** on a fresh launch, or when `-m` is given.
  claude restores a resumed session's model by itself.
- **Per-model environment** is set for its model and unset for every
  other: a launch from inside a session (an agent starting another, a
  shell opened from one) inherits that session's environment.
- **The default account means `CLAUDE_CONFIG_DIR` unset.** Setting it to
  `~/.claude` is not the same thing: the default account keeps its
  `.claude.json` at `~/.claude.json`, and pointing the variable at
  `~/.claude` starts a second, empty one inside it.

## Accounts

Claude Code has no profiles. An account is a config directory: the
login, the session history and `.claude.json` (account state, user-level
MCP servers, per-project trust) live there, and `CLAUDE_CONFIG_DIR` picks
one. To give a second account everything else -- instructions,
settings, skills, plugins -- link those entries back to `~/.claude`:

```sh
mkdir -p ~/.claude-work
for f in CLAUDE.md settings.json keybindings.json skills commands agents \
         output-styles plugins; do
  if [ -e ~/.claude/$f ]; then ln -s ~/.claude/$f ~/.claude-work/$f; fi
done
CLAUDE_CONFIG_DIR=~/.claude-work claude auth login
```

Then check each account on its own:

```sh
CLAUDE_CONFIG_DIR=~/.claude-work claude auth status --text
(unset CLAUDE_CONFIG_DIR; claude auth status --text)
```

On macOS the login goes to the Keychain, in an entry per config dir
(per the authentication docs), so the logins stay apart there too.

## Settings and environment for one session

- `--set` pairs become one `--settings` object. That source sits above
  the user and project settings files and below managed policy, and
  lasts only as long as the session. Dotted keys nest, and a value that
  parses as JSON keeps its type: `--set cleanupPeriodDays=30` is a
  number, `--set 'permissions.allow=["Bash(make:*)"]'` a list.
- Environment reaches claude two ways: exported by the launcher (read
  once at launch, and inherited by everything the session runs), or
  under `env` in settings (`--set env.NAME=value`, this session only).
  Some variables count from only one of the two; the environment
  variable reference says which.
- Code Mode, an experimental way of working in which Claude writes
  JavaScript that makes its tool calls, is an example: one variable,
  `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE`, turned on for one session with
  `clank --set 'env.CLAUDE_CODE_EXPERIMENTAL_CODE_MODE="1"'`, where an
  export in a shell profile or an `env` entry in the user
  `settings.json` would turn it on for every launch. The inner quotes
  keep the value a string, as `env` values are. A project's settings
  files cannot turn it on, and a `0` in any source keeps it off. A Code
  Mode session resumes only with Code Mode on, so its resume needs the
  same `--set` (the Code Mode docs).
- The output style is part of the system prompt, which Claude Code
  records at a session's first launch and reuses on every resume until
  the conversation is compacted (`--system-prompt-snapshot`). An
  `outputStyle` set on a resume does nothing until then.
- A variable for one machine only goes in that machine's shell setup,
  not in a `settings.json` the machines share.

## Resume

`claude --resume` brings back the conversation, the model and the
permission mode. It does not bring back `--settings`, `--plugin-dir`,
`--add-dir` or the environment (the sessions docs). `clank -- --resume <id>`
adds the account and the per-model environment; pass anything else that
launch had again, or record launches ([Extend it](#extend-it)).

Claude Code's own exit hint, `claude --resume <id>`, leaves out the
account, so on any account but the default it finds nothing.

## Design notes

- `clank`'s own options come first and claude's after `--`. `clank` drops
  the `--` itself: claude reads everything after a literal `--` as prompt
  text.
- An unknown option is an error rather than something passed along, so
  a typo never becomes a prompt or a different flag.
- `clank` writes nothing: no settings, no state.
- The dry run shows exactly what would run. It is what `test.sh`
  checks, and the quickest answer to "which account will this use?"
- The help is the comment at the top of the file, so the two cannot
  disagree.
- It runs under bash 3.2 and zsh alike: lists are arrays, not strings
  to split (zsh does not split them); arrays are walked, never indexed
  (zsh counts from 1); no glob that may match nothing (an error in zsh);
  `printf`, not `echo`, for anything printed.
- `exec claude`: once claude starts, the launcher is gone.

## Extend it

Each of these is a few lines; give each its own case in `test.sh`.

- **Shortcuts.** More one-letter flags like `-o`, `-s` and `-f` (`-k`
  for Haiku, one per effort level), and a default effort or permission
  mode, so the usual launch is a bare `clank`.
- **A home directory.** `cd` to the repo you start sessions from, with a
  flag to stay put: instructions, project settings and session history
  all go by the directory.
- **Record launches and replay them.** Mint the session id
  (`--session-id "$(uuidgen | tr A-F a-f)"`), append it with `clank`'s own
  arguments to a file, and add `-r ID`, which runs those arguments again
  with `-- --resume ID`. A resume then gets back its `--set` pairs,
  plugins and environment too.
- **Resume options on exit.** Run claude without `exec`, then print the
  line that resumes it. The id changes on `/clear` and on a fork, so a
  SessionStart hook that writes the current id to a file the launcher
  names keeps it right.
- **Agents starting agents.** A new terminal or tmux window starts with
  the terminal's environment, not the session's, so pass the account
  (`-a`), or let the child take its parent's account by finding the
  parent's transcript as a resume does. Pass a long prompt from a file,
  not inside a quoted window command, where the first apostrophe breaks
  it.
- **A plugin for one session.** `--plugin-dir <checkout>` loads a plugin
  without installing it or touching settings.
- **Code Mode as a flag.** `-c` for the `--set` pair in
  [Settings and environment for one session](#settings-and-environment-for-one-session),
  so trying it is `clank -c`; with recorded launches, its resumes get
  the flag back.
- **Gates.** Refuse a combination that cannot work -- a mode a model
  does not support, a flag print mode ignores -- before launch, rather
  than let claude start without it. Code Mode, for one, starts only in
  an interactive terminal session, on Opus 5.5, Sonnet 5.5, Haiku 5.5
  or Fable 5.2, and not with `--remote-control`.
- **Login warnings.** `claude auth status` reports `loginExpiresAt`;
  warn at launch when it is close.
- **MCP sign-ins on every account.** A loop over the accounts that runs
  `claude mcp login <server>` with each one's `CLAUDE_CONFIG_DIR`.
- **A drift check.** Warn when a linked entry in an account dir has
  turned into a plain file ([Still awkward](#still-awkward)).
- **Another backend.** An Anthropic-compatible endpoint is one more
  account: a config dir, plus `ANTHROPIC_BASE_URL` and a token kept
  outside the repo.

## Still awkward

What a launcher cannot fix, as of Claude Code 2.1.331:

- **MCP sign-ins are per account, and per machine.** OAuth tokens live
  in each config dir's credential store, so each OAuth MCP server needs
  a login on every account; claude.ai connectors come with whichever
  account is signed in. `claude mcp login <server>` (`--no-browser` over
  ssh) does it from a shell, one browser trip each.
- **Logins are per account and per machine,** and each expires on its
  own schedule (`claude auth status`).
- **Accounts do not see each other's sessions.** Anything that finds
  running sessions -- listing them, messaging between them -- reads only
  its own account's config dir.
- **`/model` in a session changes only the model.** The account and the
  launch environment stay as launched.
- **Plugin installs rewrite `settings.json`** as a plain file. Run from
  the second account, that replaces its link with a copy, and the two
  accounts drift apart without a word.
- **An `ANTHROPIC_API_KEY` in the environment** reaches every account
  launched from that shell; the authentication docs give the order in
  which credentials win.
- **Some claude options take more than one word.** `--remote-control
  [name]` takes the next word unless it starts with `-`, and
  `--channels` takes every word after it, so put them where nothing
  follows that they could swallow.

## Built in now

As of Claude Code 2.1.331 (November 2026), some of what launchers used
to do has a native form:

- `-n NAME` names a session, and `claude --resume NAME` finds it.
- Effort can be kept per model: `modelSettings.<model>.effortLevel` in
  settings, which `/effort` writes for the model in use.
- `ANTHROPIC_DEFAULT_MODEL` sets the model new sessions start on, and
  `ANTHROPIC_DEFAULT_OPUS_MODEL` and its siblings what each alias means.
- `claude auth status` shows the config dir, the account and the
  login's expiry; `claude mcp login <server>` signs in to an MCP server.

There are still no account profiles: the docs' own answer for a second
account is an alias that sets `CLAUDE_CONFIG_DIR`.

## Building one

For a person, or an agent, making a launcher for a particular setup:

1. **Find out the setup.** The accounts and their config dirs (the
   default one is "unset"); which model runs on which account; any
   variable for one model only; the usual model, effort and permission
   mode; the shell and OS (macOS has bash 3.2 and zsh; `clank` runs
   under both); and whether resumes should replay their launch.
2. **Start from `clank`.** Change the block at the top -- `ACCOUNTS`,
   `DEFAULT_MODEL`, `account_dir`, `model_account`, `model_env`,
   `SHOW_ENV` -- and keep the rules there, not spread through the
   script.
3. **Name it.** Keep `clank`, or pick a short name of your own: one
   that `type <name>` does not find and that no popular package or
   Claude tool already uses (`cc`, for one, is the C compiler). Rename
   the file, the prefix of its messages and the tests to match.
4. **Set up any account dir** that does not exist yet
   ([Accounts](#accounts)), and sign in to it once.
5. **Change `test.sh` to match**: its expected lines, and a case per
   rule. `sh test.sh` must pass.
6. **Dry-run against the real dirs**: `clank -N`, `clank -N -m <model>` for
   each model, and `clank -N -- --resume <id>` with a real session id from
   each account.
7. **Do not** write to `settings.json`, set `CLAUDE_CONFIG_DIR` to
   `~/.claude`, or pass the `--` on to claude.
8. **Extend one idea at a time** ([Extend it](#extend-it)), each with
   its dry-run case.

---

Checked on Linux with Claude Code 2.1.331; `test.sh` also passes on
macOS 27 under its own bash 3.2 and zsh 5.9. 0BSD licensed: copy
freely.
