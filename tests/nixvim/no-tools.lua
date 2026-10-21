local function run()
  assert(vim.v.errmsg == '', 'Startup error: ' .. vim.v.errmsg)
  -- Lualine publishes setup warnings after a two-second deferred callback.
  vim.wait(2100)
  if vim.fn.exists(':LualineNotices') == 2 then
    vim.cmd.LualineNotices()
    local notices = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
    assert(not notices:find('not found, falling back', 1, true),
      'Lualine theme notices: ' .. notices)
    vim.cmd.close()
  end
  assert(not vim.o.autowrite and not vim.o.autowriteall,
    'Builtin autowrite must stay disabled; autosave is plugin-driven')
  assert(vim.o.undofile, 'Persistent undo must be enabled')
  assert(not vim.list_contains(require('neo-tree').ensure_config().sources, 'git_status'),
    'The file tree must not expose a Git action view')

  local fixtures = {
    { 'sample.nix', 'nix', 'nix', '{ answer=42; }' },
    { 'sample.rs', 'rust', 'rust', 'fn main() {}' },
    { 'sample.c', 'c', 'c', 'int main(void) { return 0; }' },
    { 'sample.cpp', 'cpp', 'cpp', 'int main() { return 0; }' },
    { 'sample.js', 'javascript', 'javascript', 'const x = 1;' },
    { 'sample.ts', 'typescript', 'typescript', 'const x: number = 1;' },
    { 'sample.typ', 'typst', 'typst', '= Heading' },
    { 'sample.sh', 'sh', 'bash', '#!/bin/sh' },
    { 'sample.lua', 'lua', 'lua', 'local x = 1' },
    { 'sample.md', 'markdown', 'markdown', '# Heading' },
    { 'sample.json', 'json', 'json', '{"x":1}' },
    { 'sample.yaml', 'yaml', 'yaml', 'x: 1' },
    { 'sample.toml', 'toml', 'toml', 'x = 1' },
  }
  for _, fixture in ipairs(fixtures) do
    local path = vim.env.TEST_ROOT .. '/plain/' .. fixture[1]
    vim.fn.writefile({ fixture[4] }, path)
    vim.cmd.edit(path)
    assert(vim.bo.filetype == fixture[2], 'Filetype: ' .. fixture[1])
    assert(vim.bo.shiftwidth == 8 and vim.bo.tabstop == 8 and vim.bo.expandtab,
      'Eight-space fallback: ' .. fixture[1])
    assert(vim.treesitter.get_parser(0, fixture[3]):parse()[1], 'Parser: ' .. fixture[1])
    vim.cmd.write()
    assert(vim.v.errmsg == '', 'Opening/saving without tools: ' .. vim.v.errmsg)
  end
  vim.wait(100)
  assert(#vim.lsp.get_clients() == 0, 'Missing language servers must not start')
  assert(vim.fn.executable('nixd') == 0 and vim.fn.executable('alejandra') == 0,
    'Editor must not bundle language tools')

  vim.cmd.edit(vim.env.TEST_ROOT .. '/plain/sample.nix')
  vim.cmd('normal! gggqG')
  assert(vim.api.nvim_exec2('messages', { output = true }).output:find('No formatter available', 1, true),
    'Manual gq must explain missing project formatters')
  vim.api.nvim_win_set_cursor(0, { 1, 3 })
  vim.cmd('normal gd')
  local action_messages = vim.api.nvim_exec2('messages', { output = true }).output
  assert(action_messages:find('No language server available for definition', 1, true),
    'Manual LSP navigation must explain unavailable tools')
  vim.api.nvim_feedkeys(' lr', 'mx', false)
  action_messages = vim.api.nvim_exec2('messages', { output = true }).output
  assert(action_messages:find('No language server available for rename', 1, true),
    'Manual rename must explain unavailable tools')
  vim.cmd.Format()
  vim.cmd.ProjectTools()
  local messages = vim.api.nvim_exec2('messages', { output = true }).output
  assert(messages:find('No formatter available', 1, true), 'Manual format must explain missing tool')
  assert(messages:find('nixd: not available', 1, true), 'ProjectTools must report missing LSP')
  assert(not messages:find('ERROR', 1, true), 'Unexpected error: ' .. messages)

  vim.fn.writefile({ '%%', '%%' }, vim.env.TEST_ROOT .. '/plain/scanner.l')
  vim.cmd.edit(vim.env.TEST_ROOT .. '/plain/scanner.l')
  assert(vim.bo.filetype == 'lex', 'Flex filetype support')

  vim.fn.writefile({ 'root = true', '[*]', 'indent_style = space', 'indent_size = 3' },
    vim.env.TEST_ROOT .. '/project/.editorconfig')
  vim.fn.writefile({ 'local x = 1' }, vim.env.TEST_ROOT .. '/project/config.lua')
  vim.cmd.edit(vim.env.TEST_ROOT .. '/project/config.lua')
  assert(vim.bo.shiftwidth == 3 and vim.bo.expandtab, 'Project EditorConfig must override defaults')
  assert(vim.v.errmsg == '', 'Runtime error: ' .. vim.v.errmsg)
end

local ok, err = pcall(run)
if not ok then
  vim.api.nvim_err_writeln(tostring(err))
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
