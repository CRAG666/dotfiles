require('utils.ftplugin')({
  shiftwidth = 2,
  tabstop = 2,
  softtabstop = -1,
  expandtab = true,
  conceallevel = 2,
  concealcursor = '',
  textwidth = 0,
  wrap = true,
  linebreak = true,
  breakindent = true,
  spell = true,
})
require('utils.pack').request('ts', { 'norg', 'norg_meta' })
