local function read(path)
  return table.concat(vim.fn.readfile(path), '\n')
end

local function run()
  assert(vim.v.errmsg == '', 'Startup error: ' .. vim.v.errmsg)
  -- Autosave is plugin-driven; Vim's own autowrite options stay disabled.
  assert(not vim.o.autowrite and not vim.o.autowriteall, 'Builtin autowrite must stay disabled')
  assert(pcall(require, 'auto-save'), 'Autosave plugin must be loaded')

  local root = vim.env.TEST_ROOT .. '/autosave'
  vim.fn.mkdir(root, 'p')

  -- Leaving insert mode saves after the plugin's debounce delay.
  local insert_path = root .. '/insert.lua'
  vim.fn.writefile({'local x = 1'}, insert_path)
  vim.cmd.edit(insert_path)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('o<Esc>', true, false, true), 'xt', false)
  assert(vim.wait(3000, function()
    return read(insert_path) == 'local x = 1\n'
  end), 'Leaving insert mode must autosave the buffer')

  -- Leaving the buffer saves the modified buffer.
  local leave_path = root .. '/leave.lua'
  vim.fn.writefile({'local a = 1'}, leave_path)
  vim.cmd.edit(leave_path)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, {'local b = 2'})
  vim.cmd.edit(insert_path)
  assert(vim.wait(3000, function()
    return read(leave_path) == 'local b = 2'
  end), 'Leaving the buffer must autosave the modified buffer')

  -- Losing window focus saves too.
  local focus_path = root .. '/focus.lua'
  vim.fn.writefile({'local c = 1'}, focus_path)
  vim.cmd.edit(focus_path)
  vim.api.nvim_buf_set_lines(0, 0, -1, false, {'local d = 2'})
  vim.api.nvim_exec_autocmds('FocusLost', {})
  assert(vim.wait(3000, function()
    return read(focus_path) == 'local d = 2'
  end), 'Losing focus must autosave the modified buffer')

  -- Unnamed scratch buffers are skipped and left modified.
  vim.cmd.enew()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, {'scratch'})
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('i<Esc>', true, false, true), 'xt', false)
  vim.wait(1500)
  assert(vim.bo.modified, 'Unnamed buffers must stay modified instead of being written')
  assert(vim.v.errmsg == '', 'Autosave must not raise errors: ' .. vim.v.errmsg)
  print('PASS: autosave on insert leave, buffer leave and focus loss; unnamed buffers skipped')
end

local ok, err = pcall(run)
if not ok then
  vim.api.nvim_err_writeln(tostring(err))
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
