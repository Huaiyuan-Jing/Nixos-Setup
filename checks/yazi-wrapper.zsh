# Run with zsh -f; the interactive guard avoids GPG/fastfetch side effects.
source "$1"
fail() { print -u2 -- "$*"; exit 1; }
(( $+functions[y] )) || fail 'The official y() wrapper must be defined'

root="$TMPDIR/yazi-wrapper"
mkdir -p "$root/bin" "$root/start" "$root/with space" "$root/"$'with\nnewline\n'
export YAZI_TEST_CAPTURE="$root/cwd-file"
cat > "$root/bin/yazi" <<'SH'
#!/bin/sh
[ "$#" -eq 3 ] && [ "$1" = 'one two' ] && [ "$2" = '--test' ] || exit 99
case "$3" in --cwd-file=*) tmp="${3#--cwd-file=}" ;; *) exit 99 ;; esac
printf '%s' "$tmp" > "$YAZI_TEST_CAPTURE"
printf '%s' "$YAZI_TEST_CWD" > "$tmp"
SH
chmod +x "$root/bin/yazi"
export PATH="$root/bin:$PATH"
# command yazi and builtin cd must bypass shell functions with these names.
yazi() { fail 'The wrapper must invoke the executable, not a shell function'; }
cd() { fail 'The wrapper must use builtin cd'; }

probe() {
  builtin cd -- "$root/start"
  export YAZI_TEST_CWD="$1"
  command rm -f -- "$YAZI_TEST_CAPTURE"
  y 'one two' --test
  [[ "$PWD" == "$2" ]] || fail "Unexpected cwd for ${(qqq)1}: ${(qqq)PWD}"
  [[ -s "$YAZI_TEST_CAPTURE" ]] || fail 'Yazi did not receive the expected arguments'
  local tmp="$(<"$YAZI_TEST_CAPTURE")"
  [[ ! -e "$tmp" ]] || fail 'The temporary cwd file was not removed'
}

probe "$root/with space" "$root/with space"
probe "$root/"$'with\nnewline\n' "$root/"$'with\nnewline\n'
probe '' "$root/start"
probe "$root/start" "$root/start"
probe "$root/missing" "$root/start"
probe "$root/bin/yazi" "$root/start"
probe 'sftp://truenas//mnt/Data/jellyfin_media_lib' "$root/start"
print 'Yazi wrapper: all directory, argument and cleanup probes passed'
