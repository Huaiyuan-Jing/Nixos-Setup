# Fixed work across job/core settings. Build once, then time --rebuild.
{pkgs, jobs ? 4, units ? 16}:
builtins.genList (job: pkgs.runCommand "compile-probe-${toString job}" {
  nativeBuildInputs = [pkgs.stdenv.cc pkgs.gnumake];
  preferLocalBuild = true;
  allowSubstitutes = false;
} ''
  for i in {1..180}; do
    echo "unsigned f$i(unsigned x,unsigned y){for(int j=0;j<$((20+i%27));j++){x=x*$((12345+i))u+(x>>3)^y;y+=x<<5;}return x+y;}"
  done > probe.c
  echo "all: $(seq -s ' ' -f '%g.o' 1 ${toString units})" > Makefile
  printf '%%.o: probe.c\n\t$(CC) -O2 -pipe -c $< -o $@\n' >> Makefile
  make -rs -j"$NIX_BUILD_CORES"
  sha256sum *.o > "$out"
'') jobs
