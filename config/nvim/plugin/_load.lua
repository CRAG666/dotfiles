-- Lazy-load builtin plugins

-- vscode-neovim
if vim.g.vscode then
  return
end

local load = require('utils.load')

-- expandtab
load.on_events('InsertEnter', 'plugin.expandtab', function()
  require('plugin.expandtab').setup()
end)

-- jupytext
load.on_events(
  { event = 'BufReadCmd', pattern = '*.ipynb', retrig = true },
  'plugin.jupytext',
  function()
    require('plugin.jupytext').setup()
  end
)

-- org-sync
load.on_events(
  {
    event = 'BufReadPost',
    pattern = vim.fs.normalize('~/Documents/Org') .. '/*',
  },
  'plugin.org-sync',
  function()
    require('plugin.org-sync').setup()
  end
)

-- lsp & diagnostic commands
load.on_events(
  { 'Syntax', 'FileType', 'LspAttach', 'DiagnosticChanged' },
  'plugin.lsp-commands',
  vim.schedule_wrap(function()
    require('plugin.lsp-commands').setup()
  end)
)

-- readline
load.on_events({ 'CmdlineEnter', 'InsertEnter' }, 'plugin.readline', function()
  require('plugin.readline').setup()
end)

-- winbar
load.on_events(load.ft_event, 'plugin.winbar', function()
  if vim.g.loaded_winbar ~= nil then
    return
  end

  require('plugin.winbar').setup({
    bar = { hover = false },
  })

  local winbar_api = require('plugin.winbar.api')
  vim.keymap.set(
    'n',
    '<Leader>;',
    winbar_api.pick,
    { desc = 'Pick symbols in winbar' }
  )
  vim.keymap.set(
    'n',
    '[;',
    winbar_api.goto_context_start,
    { desc = 'Go to start of current context' }
  )
  vim.keymap.set(
    'n',
    '];',
    winbar_api.select_next_context,
    { desc = 'Select next context' }
  )
end)

---Load ui elements e.g. tabline, statusline, statuscolumn
---@param name string
local function load_ui(name)
  local loaded_flag = 'loaded_' .. name
  if vim.g[loaded_flag] ~= nil then
    return
  end
  vim.g[loaded_flag] = true
  vim.opt[name] = string.format("%%!v:lua.require'plugin.%s'()", name)
end

load_ui('tabline')
load_ui('statusline')
load_ui('statuscolumn')

-- tabout
load.on_events('InsertEnter', 'plugin.tabout', function()
  require('plugin.tabout').setup()
end)

-- z
if vim.g.loaded_z == nil then
  vim.keymap.set('n', '<Leader>z', function()
    require('plugin.z').select()
  end, { desc = 'Open a directory from z' })

  local function setup()
    require('plugin.z').setup()
  end

  load.on_events('UIEnter', 'plugin.z', vim.schedule_wrap(setup))
  load.on_events('DirChanged', 'plugin.z', vim.schedule_wrap(setup))
  load.on_cmds({ 'Z', 'ZSelect' }, 'plugin.z', setup)
end

-- addasync
load.on_events('InsertEnter', 'plugin.addaync', function()
  require('plugin.addasync').setup()
end)

-- session
if vim.g.loaded_session == nil then
  vim.keymap.set('n', '<Leader>w', function()
    require('plugin.session').select(true)
  end, { desc = 'Load session (workspace) interactively' })

  vim.keymap.set('n', '<Leader>W', function()
    require('plugin.session').load(nil, true)
  end, { desc = 'Load session (workspace) for cwd' })

  local function setup()
    require('plugin.session').setup({
      autoload = { enabled = false },
      autoremove = { enabled = false },
    })
  end

  load.on_events('BufRead', 'plugin.session', setup)
  load.on_cmds({
    'SessionLoad',
    'SessionSave',
    'SessionRemove',
    'SessionSelect',
    'Mksession',
    'Restart',
  }, 'plugin.session', setup)
end

require('plugin.term')
require('plugin.run_code')
require('plugin.colorify').run()
