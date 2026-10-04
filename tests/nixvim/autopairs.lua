local function run()
  local cases = {
    { '(', '()' }, { '[', '[]' }, { '{', '{}' },
    { '"', '""' }, { "'", "''" },
  }
  local function type_keys(keys)
    vim.cmd.enew({ bang = true })
    vim.bo.filetype = 'lua'
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes('i' .. keys .. '<Esc>', true, false, true), 'xt', false)
    return vim.api.nvim_get_current_line()
  end
  for _, case in ipairs(cases) do
    local actual = type_keys(case[1])
    assert(actual == case[2], ('Typing %q: expected %q, got %q'):format(case[1], case[2], actual))
    assert(type_keys(case[2]) == case[2], 'Closing delimiter must skip the existing one: ' .. case[2])
    assert(type_keys(case[1] .. '<BS>') == '', 'Backspace must remove an empty pair: ' .. case[2])
  end
  assert(type_keys('(x') == '(x)', 'Typing must insert text inside the pair')
  print('PASS: bracket/quote pairing, closing-delimiter skip, paired deletion and inner text')
end

local ok, err = pcall(run)
if not ok then
  vim.api.nvim_err_writeln(tostring(err))
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
