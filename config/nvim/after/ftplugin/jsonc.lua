require('utils.ftplugin')({
  shiftwidth = 2,
  tabstop = 2,
  softtabstop = -1,
  expandtab = true,
  textwidth = 0,
  wrap = false,
  spell = false,
  conceallevel = 0,
  commentstring = '// %s',
})
require('utils.pack').request('ts', { 'jsonc' })
