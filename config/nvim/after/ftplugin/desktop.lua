require('utils.ftplugin')({
  textwidth = 0,
  wrap = false,
  spell = false,
  formatoptions = vim.bo.formatoptions:gsub('t', ''),
})
require('utils.pack').request('ts', { 'desktop' })
