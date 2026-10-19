# Exercise Esc Esc in a real ZLE session. No sudo/editor commands are executed.
export SUDO_PLUGIN="$1" ZDOTDIR="$HOME" TERM=xterm-256color
cat > "$HOME/.zshrc" <<'RC'
bindkey -e
setopt NO_BEEP
HISTFILE=
unset SUDO_EDITOR VISUAL
EDITOR=nvim
source "$SUDO_PLUGIN"
for keymap in emacs viins vicmd; do
  [[ "$(bindkey -M "$keymap" $'\e\e')" == *sudo-command-line ]] || exit 1
done
# Guards against accidental execution, including any call to real sudo.
sudo() { : > "$HOME/executed"; }
sudo-probe-command() { : > "$HOME/executed"; }
nvim() { : > "$HOME/executed"; }
probe_snapshot() {
  print -r -- "__BUFFER__${BUFFER}__END__"
  zle redisplay
}
zle -N probe_snapshot
bindkey '^X' probe_snapshot
print -s -- 'sudo-probe-command previous'
PROMPT='__READY__> '
RC

zmodload zsh/zpty || exit 1
zpty sudo-probe "$2" -d -i || exit 1

assert_buffer() {
  local keys="$1" expected="$2" response
  zpty -w -n sudo-probe "$keys"$'\x18'
  zpty -r sudo-probe response "*__BUFFER__${expected}__END__*" || return 1
  if [[ "$response" != *"__BUFFER__${expected}__END__"* ]]; then
    print -ru2 -- "Expected buffer '$expected', got: $response"
    return 1
  fi
  print -r -- "PASS: Esc Esc -> $expected"
}

run_tests() {
  local response
  zpty -r sudo-probe response '*__READY__> *' || return 1
  assert_buffer $'sudo-probe-command arg\e\e' 'sudo sudo-probe-command arg' || return 1
  assert_buffer $'\e\e' 'sudo-probe-command arg' || return 1
  assert_buffer $'\x15\e\e' 'sudo sudo-probe-command previous' || return 1
  assert_buffer $'\x15nvim /etc/hosts\e\e' 'sudo -e /etc/hosts' || return 1
  assert_buffer $'\e\e' 'nvim /etc/hosts' || return 1
  [[ ! -e "$HOME/executed" ]]
}

run_tests
result=$?
zpty -d sudo-probe
exit "$result"
