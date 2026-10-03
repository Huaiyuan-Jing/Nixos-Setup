local function run()
  assert(vim.v.errmsg == '', 'Startup error: ' .. vim.v.errmsg)
  local path = vim.env.TEST_ROOT .. '/project/flake.nix'
  vim.fn.writefile({ '{answer=42;}' }, path)
  vim.cmd.edit(path)
  assert(vim.wait(10000, function()
    return #vim.lsp.get_clients({ name = 'nixd', bufnr = 0 }) > 0
  end), 'Project PATH must enable and attach the real nixd server')

  vim.cmd.write()
  assert(vim.deep_equal(vim.fn.readfile(path), { '{answer = 42;}' }),
    'Save must format with project-provided Alejandra')

  vim.api.nvim_buf_set_lines(0, 0, -1, false, { '{answer=7;}' })
  vim.cmd.Format()
  assert(vim.wait(5000, function()
    return vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { '{answer = 7;}' })
  end), 'Manual format must use the same project formatter')
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { '{answer=9;}' })
  vim.cmd('normal! gggqG')
  assert(vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { '{answer = 9;}' }),
    'gq must use the project formatter rather than LSP formatting')
  vim.cmd.ProjectTools()
  local messages = vim.api.nvim_exec2('messages', { output = true }).output
  assert(messages:find('alejandra: available', 1, true), 'ProjectTools must report available formatter')
  assert(not messages:find('nixd: not available', 1, true), 'ProjectTools must find inherited LSP')
  assert(vim.v.errmsg == '', 'Runtime error: ' .. vim.v.errmsg)
end

local ok, err = pcall(run)
if not ok then
  vim.api.nvim_err_writeln(tostring(err))
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
