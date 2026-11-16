# Shared Syncthing ignore patterns, one list per folder.
#
# Consumed twice by modules/syncthing/pairing.nix:
#   * services.syncthing.settings.folders.<name>.ignorePatterns (REST API)
#   * the "syncthing-ignores" activation script, which seeds <folder>/.stignore
#     before the service starts so the first scan cannot see build output.
#
# Syncthing uses first-match-wins: every "!" whitelist must come before the
# pattern it excepts. Edit this file, never the Syncthing GUI (activation
# rewrites .stignore on every switch).
{
  Code = [
    # Whitelist tracked output directories and logs first (first match wins).
    "!/intgral/intcad/packages/assistant-web/dist"
    "!/intgral/intcad/worktrees/*/packages/assistant-web/dist"
    "!/intgral/open-source/mastra/packages/cli/src/commands/build"
    "!/intgral/open-source/mastra/mastracode/factory/src/build"
    "!/intgral/open-source/mastra/packages/deployer/src/build"
    "!/intgral/open-source/mastra/packages/_internals/find-workspaces/src/__fixtures__/**"
    "!/ece438_network/docs/experiments/**"
    "!/intgral/open-source/mastra/packages/loggers/src/file/fixtures/test.log"

    # Build and dependency output at any depth.
    "target"
    ".targets"
    ".shared-target"
    ".direnv"
    "node_modules"
    ".pnpm-store"
    "dist"
    "build"
    "bld"
    "cmake-build-*"
    "CMakeFiles"
    "CMakeCache.txt"
    ".next"
    ".nuxt"
    ".output"
    ".svelte-kit"
    ".venv"
    "venv"
    "__pycache__"
    "*.pyc"
    "*.pyo"
    ".pytest_cache"
    ".mypy_cache"
    ".ruff_cache"
    ".tox"
    ".nox"
    ".cache"
    ".gradle"
    ".turbo"
    ".parcel-cache"
    ".nyc_output"
    "coverage"
    "test-results"
    "playwright-report"
    ".mastra"

    # Course artifacts that live outside build directories.
    "/cs426_compiler/mp*_handout/src/*.o"
    "/cs426_compiler/mp1_handout/src/cool.flex.cc"
    "/cs426_compiler/mp1_handout/src/cool.y.cc"
    "/cs426_compiler/mp1_handout/src/cool.y.h"
    "/cs426_compiler/mp1_handout/src/lexer"
    "/cs426_compiler/mp1_handout/src/parser"
    "/cs426_compiler/mp2_handout/src/cgen-1"
    "/cs426_compiler/mp2_handout/src/cgen-2"
    "/ece438_network/mp*/obj"
    "/ece438_network/mp*/server"
    "/ece438_network/mp*/client"
    "/ece438_network/mp*/talker"
    "/ece438_network/mp*/listener"
    "/ece438_network/mp*/http_server"
    "/ece438_network/mp*/http_client"
    "/ece438_network/mp*/reliable_sender"
    "/ece438_network/mp*/reliable_receiver"
    "/ece438_network/mp*/output"
    "/ece438_network/mp*/distvec"
    "/ece438_network/mp*/linkstate"

    # Local-only editor state, temporary files and logs.
    ".DS_Store"
    "tmp"
    "*.log"
    ".tmp*"
    ".idea"
    ".vscode"
    ".continue"
    ".deploy_git"
  ];

  Documents = [
    # Obsidian rewrites these per device; settings and plugin files stay shared.
    "/Obsidian/.obsidian/workspace.json"
    "/Obsidian/.obsidian/workspace-mobile.json"
    "/Obsidian/.obsidian/appearance.json"
    "/Obsidian/.obsidian/community-plugins.json"
    "/Obsidian/.obsidian/core-plugins.json"
    "/Obsidian/.obsidian/core-plugins-migration.json"
    "/Obsidian/.obsidian/cache"
    "/Obsidian/.trash"

    # Not note content.
    ".DS_Store"
    "*.tmp"
    "*.swp"
    ".pili_logs.json"
  ];

  CalibreLib = [
    # Per-device Calibre trash and regenerated metadata copies.
    "/.caltrash"
    "/metadata_db_prefs_backup.json"

    # SQLite journals are transient and must not cross devices.
    "*.db-journal"
    "*.db-wal"
    "*.db-shm"

    ".DS_Store"
    "*.tmp"
  ];
}
