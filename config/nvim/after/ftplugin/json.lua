require('utils.ftplugin')({
  shiftwidth = 2,
  tabstop = 2,
  softtabstop = -1,
  expandtab = true,
  autoindent = true,
  textwidth = 0,
  wrap = false,
  spell = false,
  conceallevel = 0,
  commentstring = '',
})
require('utils.pack').request('ts', { 'json', 'json5' })
