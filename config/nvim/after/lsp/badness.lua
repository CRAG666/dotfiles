---@type lsp.config
return {
  filetypes = { 'tex', 'bib' },
  cmd = { 'badness', 'lsp' },
  root_markers = {
    'badness.toml',
    '.git',
    '.latexmkrc',
    'latexmkrc',
    'Tectonic.toml',
  },
  -- bibtex_tidy formats bib but has no range formatting, so `gq` would use badness
  on_attach = function(_, buf)
    if vim.bo[buf].filetype == 'bib' then
      vim.bo[buf].formatexpr = ''
    end
  end,
}
