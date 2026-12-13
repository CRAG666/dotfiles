---@type pack.spec
return {
  src = 'https://github.com/lervag/vimtex',
  data = {
    cmds = 'VimtexInverseSearch',
    events = {
      -- Loaded before `FileType`, vimtex's ftplugin is on the runtimepath in
      -- time and the syntax file is not sourced twice by the re-trigger
      { event = 'BufReadPre', pattern = '*.tex' },
      { event = 'BufNewFile', pattern = '*.tex' },
      {
        event = 'FileType',
        pattern = 'tex',
        -- vimtex's ftplugin is not on the runtimepath on the first `FileType`
        retrig = true,
      },
    },
    preload = function()
      -- Enable vim's legacy regex-based syntax highlighting alongside treesitter
      -- highlighting for some vimtex functions, e.g. changing modifiers, formatting,
      -- indentation, etc.
      vim.treesitter.start = (function(cb)
        ---@param bufnr integer? Buffer to be highlighted (default: current buffer)
        ---@param lang string? Language of the parser (default: from buffer filetype)
        return function(bufnr, lang, ...)
          bufnr = vim._resolve_bufnr(bufnr)
          cb(bufnr, lang, ...)
          if vim.bo[bufnr].ft ~= 'tex' and lang ~= 'latex' then
            return
          end
          -- Re-enable regex syntax highlighting after starting treesitter
          vim.bo[bufnr].syntax = 'on'
        end
      end)(vim.treesitter.start)
    end,
    postload = function()
      if vim.env.TERM == 'linux' then
        vim.g.vimtex_syntax_conceal_disable = true
      end

      vim.g.vimtex_quickfix_mode = 0
      vim.g.vimtex_format_enabled = 1
      vim.g.vimtex_imaps_enabled = 0
      vim.g.vimtex_mappings_prefix = '<LocalLeader>l'

      -- Tectonic.toml projects compile with the tectonic podman wrapper; the
      -- rest use latexmk via texlive-shim. latexmk picks the engine per
      -- project from `% !TEX program = lualatex` or `$pdf_mode` in .latexmkrc.
      vim.g.vimtex_compiler_method = function(file)
        return vim.fs.root(file, 'Tectonic.toml') and 'tectonic' or 'latexmk'
      end

      -- Follow mode: forward search tracks the cursor (debounced), so j/k
      -- scroll the pdf along with the text. Zathura forwards the position to
      -- the open instance over dbus and exits, so no new window is spawned.
      local follow_autocmds = {} ---@type table<integer, integer>
      local follow_timer = assert(vim.uv.new_timer())
      local last_buf, last_line = -1, -1

      local function follow_sync()
        follow_timer:start(
          150,
          0,
          vim.schedule_wrap(function()
            local buf = vim.api.nvim_get_current_buf()
            local line = vim.api.nvim_win_get_cursor(0)[1]
            if
              vim.fn.exists('b:vimtex') == 0
              or (buf == last_buf and line == last_line)
              or vim.fn.filereadable(
                  vim.api.nvim_eval('b:vimtex.viewer.out()')
                )
                == 0
            then
              return
            end
            last_buf, last_line = buf, line
            vim.cmd('VimtexView')
          end)
        )
      end

      local function follow_toggle(buf)
        if follow_autocmds[buf] then
          pcall(vim.api.nvim_del_autocmd, follow_autocmds[buf])
          follow_autocmds[buf] = nil
          vim.notify('VimTeX: cursor follow off')
          return
        end
        follow_autocmds[buf] = vim.api.nvim_create_autocmd('CursorMoved', {
          buffer = buf,
          group = vim.api.nvim_create_augroup(
            'vimtex.follow',
            { clear = false }
          ),
          callback = follow_sync,
        })
        vim.cmd('VimtexView')
        vim.notify('VimTeX: cursor follow on')
      end

      vim.api.nvim_create_autocmd('FileType', {
        pattern = 'tex',
        group = vim.api.nvim_create_augroup('vimtex.settings', {}),
        callback = function(args)
          -- Make surrounding delimiters large
          vim.keymap.set('n', 'css', vim.fn['vimtex#delim#add_modifiers'], {
            buf = args.buf,
            desc = 'Surround with large delimiters',
          })
          vim.keymap.set('n', '<LocalLeader>lf', function()
            follow_toggle(args.buf)
          end, {
            buf = args.buf,
            desc = 'Toggle pdf follows cursor',
          })
          -- Remove default `]]` mapping in insert mode as it causes lagging
          -- when typing `]`
          pcall(vim.keymap.del, 'i', ']]', {
            buf = args.buf,
          })
        end,
      })

      -- Explicitly set view method for forward and inverse search.
      -- Synchronous: the first tex buffer initializes b:vimtex right after
      -- this postload, so an async result would arrive too late.
      if vim.fn.executable('xdg-mime') == 1 then
        local o = vim
          .system({ 'xdg-mime', 'query', 'default', 'application/pdf' })
          :wait(500)
        local desktop = o.stdout or ''
        if desktop:find('zathura') then
          -- The plain zathura method tracks the window with xdotool (X11 only)
          vim.g.vimtex_view_method = vim.env.WAYLAND_DISPLAY
              and 'zathura_simple'
            or 'zathura'
        elseif desktop:find('okular') then
          vim.g.vimtex_view_general_viewer = 'okular'
          vim.g.vimtex_view_general_options =
            '--unique file:@pdf#src:@line@tex'
        end
      end
    end,
  },
}
