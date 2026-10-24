#!/usr/bin/env zsh
# Exercise the pinned Oh My Zsh extract plugin: function/alias wiring plus
# representative archive branches. Backend command availability is checked
# separately by checks/29-zsh.nix.
# Usage: zsh -f checks/zsh-extract.zsh <extract.plugin.zsh>

emulate -L zsh
# The plugin's arithmetic bookkeeping returns status 1 for success (zero), so
# errexit would abort inside extract(). Failures are checked via the filesystem
# assertions below instead.
setopt NO_UNSET PIPE_FAIL

plugin=$1
[[ -r $plugin ]] || {
  print -u2 "missing extract plugin: $plugin"
  exit 1
}
source "$plugin"

(( $+functions[extract] )) || {
  print -u2 "extract function is not defined"
  exit 1
}
(( $+aliases[x] )) || {
  print -u2 "x alias is not defined"
  exit 1
}

work=$(mktemp -d "${TMPDIR:-/tmp}/zsh-extract.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
cd "$work"

print -r -- 'extract smoke test' > hello.txt

# zip: created with 7za, extracted through the plugin's unzip branch.
7za a hello.zip hello.txt >/dev/null
mkdir zip-out
(cd zip-out && extract ../hello.zip >/dev/null)
[[ -f zip-out/hello.txt ]] || {
  print -u2 "zip extraction failed"
  exit 1
}

# 7z
7za a hello.7z hello.txt >/dev/null
mkdir 7z-out
(cd 7z-out && extract ../hello.7z >/dev/null)
[[ -f 7z-out/hello.txt ]] || {
  print -u2 "7z extraction failed"
  exit 1
}

# tar.zst
tar --zstd -cf hello.tar.zst hello.txt
mkdir zst-out
(cd zst-out && extract ../hello.tar.zst >/dev/null)
[[ -f zst-out/hello.txt ]] || {
  print -u2 "tar.zst extraction failed"
  exit 1
}

# tar.lz4
tar -cf - hello.txt | lz4 -q > hello.tar.lz4
mkdir lz4-out
(cd lz4-out && extract ../hello.tar.lz4 >/dev/null)
[[ -f lz4-out/hello.txt ]] || {
  print -u2 "tar.lz4 extraction failed"
  exit 1
}

# tar.lz
tar -cf - hello.txt | lzip -q > hello.tar.lz
mkdir lzip-out
(cd lzip-out && extract ../hello.tar.lz >/dev/null)
[[ -f lzip-out/hello.txt ]] || {
  print -u2 "tar.lz extraction failed"
  exit 1
}

# -r removes the archive after a successful extraction.
7za a remove.zip hello.txt >/dev/null
mkdir remove-out
(cd remove-out && extract -r ../remove.zip >/dev/null)
[[ ! -e remove.zip && -f remove-out/hello.txt ]] || {
  print -u2 "extract -r failed"
  exit 1
}

print "extract smoke test passed"
