require('utils.ftplugin')({
  shiftwidth = 2,
  tabstop = 2,
  softtabstop = -1,
  textwidth = 0,
  expandtab = true,
  autoindent = true,
  wrap = false,
  spell = false,
})
require('utils.pack').request('ts', { 'lua', 'luadoc', 'luap', 'comment' })
