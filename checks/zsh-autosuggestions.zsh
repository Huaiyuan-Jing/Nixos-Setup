# Test the configured strategies with an empty, isolated history. Fetching
# suggestions uses the real completion engine, but never executes the buffer.
zmodload zsh/parameter
autoload -Uz compinit
compinit -D
source "$1"
shift
ZSH_AUTOSUGGEST_STRATEGY=("$@")

mkdir -p "$HOME/bin" "$HOME/fixture"
print -rl -- '#!/bin/sh' 'exit 99' > "$HOME/bin/autosuggest-probe-command"
chmod +x "$HOME/bin/autosuggest-probe-command"
path=("$HOME/bin" $path)
rehash
cd "$HOME/fixture" || exit 1
: > never-used-file.txt

expect_suggestion() {
  local prefix="$1" expected="$2"
  unset suggestion
  _zsh_autosuggest_fetch_suggestion "$prefix"
  if [[ "${suggestion% }" != "$expected" ]]; then
    print -ru2 -- "For '$prefix': expected '$expected', got '${suggestion-}'"
    return 1
  fi
  print -r -- "PASS: $prefix -> $expected"
}

expect_suggestion 'autosuggest-probe-com' 'autosuggest-probe-command' || exit 1
expect_suggestion 'cat ./never-used-f' 'cat ./never-used-file.txt' || exit 1

# A matching history entry must still win over completion.
print -s -- 'cat ./never-used-file.txt --from-history'
# print -s leaves the latest event pending until the next history event.
print -s -- 'unrelated-history-entry'
expect_suggestion 'cat ./never-used-f' 'cat ./never-used-file.txt --from-history' || exit 1
