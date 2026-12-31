# claude-accounts: one Claude subscription per config dir, one account per repo.
#
#   claude-login <n>            sign in <n>; the first login pins its org
#   claude-bind <n>             bind this repo to <n> (local git config)
#   claude-stderr|-cta|-wte     run as that account; refused if repo differs

# Empty = default ~/.claude with CLAUDE_CONFIG_DIR unset.
typeset -gA CLAUDE_DIRS=(stderr '' cta "$HOME/.claude-cta" wte "$HOME/.claude-wte")
: ${CLAUDE_PIN_DIR:=$HOME/.config/claude-accounts}

_claude_exec() {
  local dir=$CLAUDE_DIRS[$1]; shift
  # These outrank the subscription login, so drop them.
  local -a e=(-u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN
              -u CLAUDE_CODE_OAUTH_TOKEN -u CLAUDE_CONFIG_DIR)
  [[ -n $dir ]] && e+=("CLAUDE_CONFIG_DIR=$dir")
  command env $e claude "$@"
}

_claude_org() { _claude_exec $1 auth status 2>/dev/null | jq -r '.orgId // empty'; }

_claude_valid() {
  [[ -n $1 ]] && (( ${+CLAUDE_DIRS[$1]} )) && return
  print -u2 "accounts: ${(ko)CLAUDE_DIRS}"; return 1
}

_claude_run() {
  local name=$1; shift
  local bound=$(git config --local --get claude.account 2>/dev/null)
  if git rev-parse --git-dir &>/dev/null && [[ $bound != $name ]]; then
    print -u2 "claude: repo is bound to '${bound:-nothing}', not '$name' (claude-bind <account>)"; return 1
  fi
  local pin=$(cat $CLAUDE_PIN_DIR/$name.org 2>/dev/null)
  if [[ -z $pin || $(_claude_org $name) != $pin ]]; then
    print -u2 "claude: '$name' is not signed in to its pinned org; run: claude-login $name"; return 1
  fi
  _claude_exec $name "$@"
}

claude-login() {
  _claude_valid $1 || return
  local dir=$CLAUDE_DIRS[$1] pinfile=$CLAUDE_PIN_DIR/$1.org
  [[ -n $dir ]] && mkdir -p -m 700 $dir
  _claude_exec $1 auth login --claudeai || return
  local org=$(_claude_org $1)
  [[ -n $org ]] || { print -u2 "claude: no org found after login"; return 1; }
  if [[ ! -f $pinfile ]]; then
    mkdir -p -m 700 $CLAUDE_PIN_DIR && print -r -- $org > $pinfile
  elif [[ $org != $(<$pinfile) ]]; then
    print -u2 "claude: wrong org for '$1'; log in again"; return 1
  fi
}

claude-bind() { _claude_valid $1 && git config --local claude.account $1; }

claude-stderr() { _claude_run stderr "$@"; }
claude-cta()    { _claude_run cta "$@"; }
claude-wte()    { _claude_run wte "$@"; }

