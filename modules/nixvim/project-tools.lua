-- The shell owns the environment. One editor session uses one project devShell.
local M = {}

local function formatter_available()
  if #require('conform').list_formatters_to_run(0) == 0 then
    vim.notify('No formatter available in the project environment', vim.log.levels.INFO)
    return false
  end
  return true
end

function M.formatexpr()
  -- Insert-mode text wrapping is automatic; only explicit gq needs a message.
  if vim.tbl_contains({ 'i', 'R', 'ic', 'ix' }, vim.fn.mode()) then
    return 1
  end
  if not formatter_available() then
    return 0
  end
  return require('conform').formatexpr({ lsp_format = 'never' })
end

function M.setup(servers)
  vim.lsp.config('*', {
    capabilities = require('cmp_nvim_lsp').default_capabilities(),
  })
  for name, cmd in pairs(servers) do
    if vim.fn.executable(cmd[1]) == 1 then
      vim.lsp.enable(name)
    end
  end

  for key, spec in pairs({
    gd = { action = 'definition', method = 'textDocument/definition' },
    gr = { action = 'references', method = 'textDocument/references' },
    K = { action = 'hover', method = 'textDocument/hover' },
    ['<leader>lr'] = { action = 'rename', method = 'textDocument/rename' },
    ['<leader>la'] = { action = 'code_action', method = 'textDocument/codeAction' },
  }) do
    vim.keymap.set('n', key, function()
      if #vim.lsp.get_clients({ bufnr = 0, method = spec.method }) == 0 then
        vim.notify('No language server available for ' .. spec.action .. '; check :ProjectTools',
          vim.log.levels.INFO)
        return
      end
      vim.lsp.buf[spec.action]()
    end, { silent = true, desc = 'LSP ' .. spec.action })
  end

  vim.api.nvim_create_user_command('Format', function()
    if not formatter_available() then
      return
    end
    require('conform').format({ async = true, lsp_format = 'never' })
  end, { desc = 'Format using project tools' })

  vim.api.nvim_create_user_command('ProjectTools', function()
    local lines = { 'Project tools (inherited PATH):', '', 'Language servers:' }
    local names = vim.tbl_keys(servers)
    table.sort(names)
    for _, name in ipairs(names) do
      local executable = servers[name][1]
      local path = vim.fn.exepath(executable)
      table.insert(lines, ('  %s: %s'):format(name, path ~= '' and path or 'not available'))
    end
    table.insert(lines, '')
    table.insert(lines, 'Configured formatters (all filetypes):')
    local formatters = require('conform').list_all_formatters()
    for _, formatter in ipairs(formatters) do
      table.insert(lines, ('  %s: %s'):format(formatter.name,
        formatter.available and 'available' or (formatter.available_msg or 'not available')))
    end
    vim.notify(table.concat(lines, '\n'), vim.log.levels.INFO)
  end, { desc = 'Show project language tool availability' })
end

return M
