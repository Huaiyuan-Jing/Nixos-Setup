import assert from "node:assert/strict";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { isWorkspaceID, workspace } from "./opendesign.mjs";

test("accepts only a bounded workspace identifier", () => {
  assert.equal(isWorkspaceID("fixture-workspace"), true);
  for (const invalid of ["", "--help", "a / b", "a\nb", "a\n", "x".repeat(129)]) assert.equal(isWorkspaceID(invalid), false);
});

test("reads the workspace file and treats a missing or invalid one as unset", async (t) => {
  const dir = await mkdtemp(join(tmpdir(), "od-workspace-fixture-"));
  const previous = process.env.XDG_CONFIG_HOME;
  t.after(() => {
    if (previous === undefined) delete process.env.XDG_CONFIG_HOME;
    else process.env.XDG_CONFIG_HOME = previous;
    return rm(dir, { recursive: true });
  });
  process.env.XDG_CONFIG_HOME = dir;
  assert.equal(await workspace(), "");
  await mkdir(join(dir, "opencode"));
  const file = join(dir, "opencode/opendesign-workspace");
  await writeFile(file, "fixture-workspace\n");
  assert.equal(await workspace(), "fixture-workspace");
  await writeFile(file, "a / b\n");
  assert.equal(await workspace(), "");
});
