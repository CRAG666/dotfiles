local M = {}
local api = vim.api

local state = require('plugin.colorify.state')
state.ns = api.nvim_create_namespace('Colorify')

M.attach = require('plugin.colorify.attach')

M.run = function()
  local group = api.nvim_create_augroup('Colorify', { clear = true })
  api.nvim_create_autocmd({
    'TextChanged',
    'TextChangedI',
    'TextChangedP',
    'VimResized',
    'LspAttach',
    'WinScrolled',
    'BufEnter',
  }, {
    group = group,
    callback = function(args)
      if vim.bo[args.buf].bl then
        M.attach(args.buf, args.event)
      end
    end,
  })
end

return M
