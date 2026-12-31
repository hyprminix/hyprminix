-- HyprMinix's Neovim, with the keys of LazyVim (Omarchy's).  Upgrades
-- replace this file; ~/.config/nvim/init.lua loads it, and what you write
-- there wins.  Everything comes with the packages: nothing is downloaded.
-- Space is the key for commands: press it and wait to see them.
vim.g.mapleader = ' '
vim.g.maplocalleader = '\\'

local o = vim.opt
o.number = true
o.relativenumber = true
o.signcolumn = 'yes'
o.cursorline = true
o.wrap = false
o.scrolloff = 4
o.sidescrolloff = 8
o.splitright = true
o.splitbelow = true
o.expandtab = true
o.shiftwidth = 2
o.tabstop = 2
o.smartindent = true
o.ignorecase = true
o.smartcase = true
o.undofile = true
o.confirm = true
o.mouse = 'a'
o.showmode = false
o.termguicolors = true
o.updatetime = 300
o.timeoutlen = 300
o.completeopt = 'menuone,noselect,fuzzy'
o.shortmess:append('WcI')
o.list = true
o.listchars = { tab = '  ', trail = '·', nbsp = '␣' }
o.fillchars = { eob = ' ' }
o.clipboard = 'unnamedplus' -- the desktop's clipboard
o.grepprg = 'rg --vimgrep'

-- The theme.  Its file follows `hyprminix theme` in open editors.
local function links()
  for group, to in pairs({
    MiniStatuslineModeNormal = 'TabLineSel',
    MiniStatuslineModeInsert = 'IncSearch',
    MiniStatuslineModeVisual = 'Search',
    MiniStatuslineModeReplace = 'IncSearch',
    MiniStatuslineModeCommand = 'Search',
    MiniStatuslineModeOther = 'TabLineSel',
    MiniStatuslineDevinfo = 'StatusLine',
    MiniStatuslineFileinfo = 'StatusLine',
    MiniStatuslineFilename = 'StatusLineNC',
    MiniTablineCurrent = 'TabLineSel',
    MiniTablineVisible = 'StatusLine',
    MiniTablineHidden = 'TabLine',
    MiniTablineModifiedCurrent = 'TabLineSel',
    MiniTablineModifiedVisible = 'StatusLine',
    MiniTablineModifiedHidden = 'TabLine',
    MiniPickMatchCurrent = 'Visual',
    MiniPickMatchRanges = 'Special',
    MiniStarterHeader = 'Title',
    MiniStarterSection = 'Statement',
    MiniStarterItemPrefix = 'Special',
    MiniStarterFooter = 'Comment',
    MiniIndentscopeSymbol = 'NonText',
    FloatBorder = 'Special',
    FloatTitle = 'Title',
  }) do
    vim.api.nvim_set_hl(0, group, { link = to })
  end
end
vim.api.nvim_create_autocmd('ColorScheme', { callback = links })
local config = vim.env.XDG_CONFIG_HOME or (vim.env.HOME .. '/.config')
local colors = config .. '/hyprminix/current/colors.vim'
if vim.uv.fs_stat(colors) then
  vim.cmd.source(vim.fn.fnameescape(colors))
end

if not pcall(vim.cmd.packadd, 'mini.nvim') then
  links()
  return -- the package mini-nvim is not there: plain Neovim
end

-- MINIX cannot watch files for changes; look at them every two seconds.
if not vim.uv.new_fs_event() then
  vim.uv.new_fs_event = function()
    local poll = vim.uv.new_fs_poll()
    local w = {}
    function w:start(path, _, callback)
      -- What is watched is a repository's .git: tell of its index.
      local index = path .. '/index'
      return poll:start(vim.uv.fs_stat(index) and index or path, 2000, function(err)
        callback(err, 'index', { change = true })
      end)
    end
    function w:stop() return poll:stop() end
    function w:close() if not poll:is_closing() then poll:close() end end
    function w:is_active() return poll:is_active() end
    function w:is_closing() return poll:is_closing() end
    return w
  end
  vim.uv.fs_event_stop = function(w) return w:stop() end
end

require('mini.icons').setup()
MiniIcons.tweak_lsp_kind()
require('mini.statusline').setup()
require('mini.tabline').setup()
require('mini.notify').setup({ lsp_progress = { enable = false } })
require('mini.pairs').setup()
require('mini.surround').setup({
  mappings = {
    add = 'gsa', delete = 'gsd', find = 'gsf', find_left = 'gsF',
    highlight = 'gsh', replace = 'gsr', update_n_lines = 'gsn',
  },
})
require('mini.ai').setup()
require('mini.completion').setup()
require('mini.bufremove').setup()
require('mini.git').setup()
require('mini.diff').setup({ view = { style = 'sign', signs = { add = '▎', change = '▎', delete = '▁' } } })
require('mini.indentscope').setup({
  symbol = '│',
  draw = { delay = 0, animation = require('mini.indentscope').gen_animation.none() },
})
vim.api.nvim_create_autocmd('User', {
  pattern = 'MiniStarterOpened',
  callback = function() vim.b.miniindentscope_disable = true end,
})
vim.api.nvim_create_autocmd('FileType', {
  pattern = { 'help', 'minifiles', 'minipick' },
  callback = function(a) vim.b[a.buf].miniindentscope_disable = true end,
})
require('mini.files').setup({ windows = { preview = true, width_preview = 50 } })
require('mini.extra').setup()
require('mini.pick').setup({
  window = {
    config = function()
      local h = math.floor(0.7 * vim.o.lines)
      local w = math.floor(0.7 * vim.o.columns)
      return {
        anchor = 'NW', height = h, width = w,
        row = math.floor(0.5 * (vim.o.lines - h)),
        col = math.floor(0.5 * (vim.o.columns - w)),
      }
    end,
  },
})
vim.ui.select = MiniPick.ui_select

-- Keys.
local function map(lhs, rhs, desc, mode)
  vim.keymap.set(mode or 'n', lhs, rhs, { desc = desc, silent = true })
end
local pick, extra = MiniPick.builtin, MiniExtra.pickers

local function explorer()
  if not MiniFiles.close() then
    local name = vim.api.nvim_buf_get_name(0)
    MiniFiles.open(vim.uv.fs_stat(name) and name or nil, false)
  end
end
local function term(cmd)
  vim.cmd.tabnew()
  vim.fn.jobstart(cmd, {
    term = true,
    on_exit = function() vim.cmd('silent! bwipeout!') end,
  })
  vim.cmd.startinsert()
end
local function toggle(name, text)
  return function()
    vim.o[name] = not vim.o[name]
    vim.notify(text .. (vim.o[name] and ': on' or ': off'))
  end
end

map('<leader><space>', pick.files, 'Find file')
map('<leader>/', pick.grep_live, 'Search in files')
map('<leader>,', pick.buffers, 'Open files')
map('<leader>e', explorer, 'Explorer')
map('<leader>ff', pick.files, 'Find file')
map('<leader>fr', extra.oldfiles, 'Recent files')
map('<leader>fn', '<cmd>enew<cr>', 'New file')
map('<leader>fc', function() pick.files({}, { source = { cwd = config } }) end, 'Configuration files')
map('<leader>sg', pick.grep_live, 'Search in files')
map('<leader>sh', pick.help, 'Help')
map('<leader>sk', extra.keymaps, 'Keys')
map('<leader>sd', extra.diagnostic, 'Diagnostics')
map('<leader>sr', pick.resume, 'Last search again')
map('<leader>gg', function() term({ 'lazygit' }) end, 'Lazygit')
map('<leader>gc', extra.git_commits, 'Commits')
map('<leader>gh', extra.git_hunks, 'Changes')
map('<leader>go', function() MiniDiff.toggle_overlay(0) end, 'Changes in this file')
map('<leader>bd', function() MiniBufremove.delete() end, 'Close file')
map('<leader>bo', function()
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if b ~= vim.api.nvim_get_current_buf() and vim.bo[b].buflisted and not vim.bo[b].modified then
      MiniBufremove.delete(b)
    end
  end
end, 'Close other files')
map('<leader>uw', toggle('wrap', 'Wrap'), 'Wrap long lines')
map('<leader>ul', toggle('number', 'Line numbers'), 'Line numbers')
map('<leader>uL', toggle('relativenumber', 'Relative numbers'), 'Relative numbers')
map('<leader>us', toggle('spell', 'Spelling'), 'Spelling')
map('<leader>un', function() MiniNotify.show_history() end, 'Messages')
map('<leader>qq', '<cmd>qall<cr>', 'Quit')
map('<leader>-', '<cmd>split<cr>', 'Split below')
map('<leader>|', '<cmd>vsplit<cr>', 'Split right')
map('<leader>wd', '<cmd>close<cr>', 'Close window')
map('<S-h>', '<cmd>bprevious<cr>', 'Previous file')
map('<S-l>', '<cmd>bnext<cr>', 'Next file')
for key, where in pairs({ h = 'left', j = 'below', k = 'above', l = 'right' }) do
  map('<C-' .. key .. '>', '<C-w>' .. key, 'Window ' .. where)
end
map('<C-s>', '<cmd>write<cr><esc>', 'Save', { 'n', 'i', 'x' })
map('<esc>', '<cmd>nohlsearch<cr><esc>', 'No search marks')
map('<C-/>', function() term({ vim.o.shell }) end, 'Terminal')
map('<C-_>', function() term({ vim.o.shell }) end, 'Terminal')
map('<esc><esc>', '<C-\\><C-n>', 'Leave the terminal mode', 't')
map('<', '<gv', 'Outdent', 'x')
map('>', '>gv', 'Indent', 'x')

local clue = require('mini.clue')
clue.setup({
  window = { delay = 300, config = { width = 'auto' } },
  triggers = {
    { mode = 'n', keys = '<leader>' }, { mode = 'x', keys = '<leader>' },
    { mode = 'n', keys = 'g' }, { mode = 'x', keys = 'g' },
    { mode = 'n', keys = 'z' }, { mode = 'n', keys = '[' },
    { mode = 'n', keys = ']' }, { mode = 'n', keys = '<C-w>' },
    { mode = 'n', keys = '"' }, { mode = 'n', keys = "'" },
    { mode = 'i', keys = '<C-r>' },
  },
  clues = {
    { mode = 'n', keys = '<leader>b', desc = '+open files' },
    { mode = 'n', keys = '<leader>f', desc = '+files' },
    { mode = 'n', keys = '<leader>g', desc = '+git' },
    { mode = 'n', keys = '<leader>q', desc = '+quit' },
    { mode = 'n', keys = '<leader>s', desc = '+search' },
    { mode = 'n', keys = '<leader>u', desc = '+on and off' },
    { mode = 'n', keys = '<leader>w', desc = '+windows' },
    { mode = 'n', keys = 'gs', desc = '+surround' },
    clue.gen_clues.g(), clue.gen_clues.z(), clue.gen_clues.windows(),
    clue.gen_clues.marks(), clue.gen_clues.registers(),
    clue.gen_clues.square_brackets(), clue.gen_clues.builtin_completion(),
  },
})

local starter = require('mini.starter')
local function item(name, action) return { name = name, action = action, section = '' } end
starter.setup({
  header = 'H Y P R M I N I X',
  footer = '',
  evaluate_single = true,
  items = {
    item('Find file', function() pick.files() end),
    item('New file', 'enew'),
    item('Search in files', function() pick.grep_live() end),
    item('Recent files', function() extra.oldfiles() end),
    item('Configuration', function() pick.files({}, { source = { cwd = config } }) end),
    item('Git', function() term({ 'lazygit' }) end),
    item('Learn Neovim', 'Tutor'),
    item('Quit', 'qall'),
  },
  content_hooks = {
    starter.gen_hook.adding_bullet('  '),
    starter.gen_hook.aligning('center', 'center'),
  },
})
-- Only now does every group of the plugins exist.
links()

-- Colors from the language's grammar where there is one.
vim.api.nvim_create_autocmd('FileType', {
  callback = function(a) pcall(vim.treesitter.start, a.buf) end,
})
vim.api.nvim_create_autocmd('FileType', {
  pattern = { 'make', 'go', 'c', 'cpp', 'sh' },
  callback = function() vim.bo.expandtab = false; vim.bo.shiftwidth = 0; vim.bo.tabstop = 8 end,
})
vim.api.nvim_create_autocmd('TextYankPost', {
  callback = function() vim.hl.on_yank() end,
})
-- Back to the line where the file was left.
vim.api.nvim_create_autocmd('BufReadPost', {
  callback = function(a)
    local l = vim.api.nvim_buf_get_mark(a.buf, '"')[1]
    if l > 1 and l <= vim.api.nvim_buf_line_count(a.buf) and vim.bo[a.buf].filetype ~= 'gitcommit' then
      pcall(vim.api.nvim_win_set_cursor, 0, { l, 0 })
    end
  end,
})
