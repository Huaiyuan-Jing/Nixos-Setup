local p = require('ember_palette')[vim.o.background]
local fg, bg, panel = p.on_surface, p.surface, p.surface_container
local muted, line, accent = p.on_surface_variant, p.outline_variant, p.primary
local ansi = p.terminal.normal

vim.cmd('highlight clear')
vim.g.colors_name = 'claude-ember'

local function hl(names, style)
  for name in names:gmatch('%S+') do
    vim.api.nvim_set_hl(0, name, style)
  end
end

-- Keep the canvas identical to Ghostty, including its dark-mode opacity.
hl('Normal NormalNC SignColumn', { fg = fg, bg = bg })
hl('NormalFloat Pmenu StatusLine TabLine WinBar', { fg = fg, bg = panel })
hl('FloatBorder PmenuSbar', { fg = line, bg = panel })
hl('FloatShadow', { bg = line, blend = 80 })
hl('FloatShadowThrough', { bg = line, blend = 100 })
hl('WinSeparator NonText Whitespace SpecialKey EndOfBuffer', { fg = line })
hl('LineNr FoldColumn Conceal LspInlayHint DevIconDefault', { fg = muted })
hl('CursorLineNr Title Directory FloatTitle NeoTreeDirectoryName', { fg = accent, bold = true })
hl('CursorLine CursorColumn ColorColumn', { bg = panel })
hl('Folded StatusLineNC TabLineFill WinBarNC', { fg = muted, bg = panel })
hl('TabLineSel', { fg = accent, bg = bg, bold = true })
hl('PmenuThumb', { bg = line })
hl('Visual PmenuSel Search', { fg = p.on_hover, bg = p.hover })
hl('CurSearch IncSearch WildMenu MatchParen Todo', { fg = p.on_primary, bg = accent, bold = true })
hl('Cursor', { fg = p.terminal.cursor_text, bg = p.terminal.cursor })
hl('QuickFixLine', { bg = p.hover })

-- Tree-sitter and LSP captures inherit the standard groups where possible.
hl('Identifier @variable Delimiter Operator', { fg = fg })
hl('Comment @comment', { fg = muted, italic = true })
hl('String Character @string', { fg = p.secondary })
hl('Function @function @function.call @function.method', { fg = fg, bold = true })
hl('Statement Keyword PreProc Constant Number Boolean Special @keyword @operator', { fg = accent })
hl('Type @type', { fg = ansi.blue })
hl('Underlined @markup.link.url', { fg = accent, underline = true })
hl('Question MoreMsg ModeMsg PmenuMatch', { fg = accent, bold = true })
hl('PmenuMatchSel', { fg = p.on_hover, bold = true })
hl('DiagnosticDeprecated', { fg = muted, strikethrough = true })
hl('SpellBad', { sp = p.error, undercurl = true })
hl('SpellCap SpellRare SpellLocal', { sp = accent, undercurl = true })

-- Tint large diff regions lightly; reserve stronger colors for small markers.
local function tint(color)
  local function channel(i)
    return math.floor(0.88 * tonumber(bg:sub(i, i + 1), 16) + 0.12 * tonumber(color:sub(i, i + 1), 16))
  end
  return string.format('#%02x%02x%02x', channel(2), channel(4), channel(6))
end
hl('DiffAdd', { bg = tint(ansi.green) })
hl('DiffDelete', { fg = p.error, bg = tint(p.error) })
hl('DiffChange', { bg = panel })
hl('DiffText', { bg = p.hover, fg = p.on_hover, bold = true })
hl('Added GitSignsAdd NeoTreeGitAdded NeoTreeGitUntracked OkMsg', { fg = ansi.green })
hl('Changed GitSignsChange NeoTreeGitModified WarningMsg', { fg = accent })
hl('Removed GitSignsDelete NeoTreeGitDeleted Error ErrorMsg', { fg = p.error })
for level, color in pairs({ Error = p.error, Warn = accent, Info = ansi.blue, Hint = muted, Ok = ansi.green }) do
  hl('Diagnostic' .. level, { fg = color })
  hl('DiagnosticUnderline' .. level, { sp = color, undercurl = true })
end

-- Link plugin defaults to the same surfaces, including after a live reload.
hl('NeoTreeNormal NeoTreeNormalNC NeoTreeSignColumn TelescopeNormal TroubleNormal TroubleNormalNC WhichKeyNormal',
  { link = 'NormalFloat' })
hl('NeoTreeWinSeparator TelescopeBorder WhichKeyBorder', { link = 'FloatBorder' })
hl('NeoTreeEndOfBuffer NeoTreeIndentMarker', { fg = line, bg = panel })
-- Neo-tree otherwise uses fixed cterm colors even with true color enabled.
hl('NeoTreeDotfile NeoTreeFadeText1 NeoTreeFadeText2 NeoTreeGitIgnored NeoTreeMessage NeoTreeFileStats', { fg = muted })
hl('NeoTreeModified NeoTreeFileStatsHeader', { fg = accent })
hl('NeoTreeGitConflict', { fg = p.error, bold = true })
hl('NeoTreeTabActive NeoTreeTitleBar', { link = 'TabLineSel' })
hl('NeoTreeTabInactive', { link = 'TabLineFill' })
hl('NeoTreeTabSeparatorActive NeoTreeTabSeparatorInactive', { link = 'WinSeparator' })
hl('NeoTreeDirectoryIcon NeoTreeRootName TelescopePromptPrefix TelescopeMatching WhichKey WhichKeyGroup',
  { link = 'Title' })
hl('NeoTreeCursorLine TelescopeSelection TroublePreview', { link = 'Visual' })
hl('NeoTreeDimText CmpItemMenu CmpItemAbbrDeprecated', { fg = muted })
hl('CmpItemAbbr CmpItemKind WhichKeyDesc', { fg = fg })
hl('CmpItemAbbrMatch CmpItemAbbrMatchFuzzy', { link = 'PmenuMatch' })
hl('BufferLineFill BufferLineBackground BufferLineBuffer BufferLineBufferVisible BufferLineCloseButton BufferLineCloseButtonVisible',
  { link = 'TabLineFill' })
hl('BufferLineModified BufferLineModifiedVisible', { fg = accent, bg = panel })
hl('BufferLineModifiedSelected', { fg = accent, bg = bg })
hl('BufferLineBufferSelected BufferLineCloseButtonSelected', { fg = fg, bg = bg, bold = true })
hl('BufferLineIndicatorSelected', { link = 'TabLineSel' })
hl('BufferLineSeparator BufferLineSeparatorVisible', { fg = line, bg = panel })
hl('BufferLineSeparatorSelected', { fg = line, bg = bg })
hl('RenderMarkdownCode RenderMarkdownCodeInline', { bg = panel })
for i = 1, 6 do
  hl('RenderMarkdownH' .. i .. 'Bg', { bg = panel })
  hl('RenderMarkdownH' .. i .. ' @markup.heading.' .. i, { fg = i == 1 and accent or fg, bold = true })
end

for i, name in ipairs({ 'black', 'red', 'green', 'yellow', 'blue', 'magenta', 'cyan', 'white' }) do
  vim.g['terminal_color_' .. (i - 1)] = ansi[name]
  vim.g['terminal_color_' .. (i + 7)] = p.terminal.bright[name]
end
