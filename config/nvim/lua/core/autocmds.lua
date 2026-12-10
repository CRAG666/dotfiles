---@param group string
---@vararg { [1]: string|string[], [2]: vim.api.keyset.create_autocmd }
---@return nil
local function augroup(group, ...)
  local id = vim.api.nvim_create_augroup(group, {})
  for _, a in ipairs({ ... }) do
    a[2].group = id
    vim.api.nvim_create_autocmd(unpack(a))
  end
end

-- This can only handle cases where the big file exists on disk before opening
-- it but not big buffers without corresponding files
-- TODO: Handle big buffers without corresponding files
do
  vim.g.bigfile_max_size = vim.g.bigfile_max_size or 1048576
  vim.g.bigfile_max_lines = vim.g.bigfile_max_lines or 32768

  augroup('bigfile', {
    'BufReadPre',
    {
      desc = 'Detect big files.',
      callback = function(args)
        local stat = vim.uv.fs_stat(args.match)
        if stat and stat.size > vim.g.bigfile_max_size then
          vim.b[args.buf].bigfile = true
        end
      end,
    },
  }, {
    { 'BufEnter', 'TextChanged', 'CmdWinEnter' },
    {
      desc = 'Detect big files.',
      callback = function(args)
        local buf = args.buf
        if vim.b[buf].bigfile then
          return
        end

        if vim.api.nvim_buf_line_count(buf) > vim.g.bigfile_max_lines then
          vim.b[buf].bigfile = true
        end
      end,
    },
  }, {
    'FileType',
    {
      once = true,
      desc = 'Prevent treesitter from attaching to big files.',
      callback = function(args)
        vim.api.nvim_del_autocmd(args.id)

        local ts_get_parser = vim.treesitter.get_parser
        local ts_foldexpr = vim.treesitter.foldexpr

        ---@diagnostic disable-next-line: duplicate-set-field
        function vim.treesitter.get_parser(buf, ...)
          if not buf or buf == 0 then
            buf = vim.api.nvim_get_current_buf()
          end
          -- HACK: Getting parser for a big buffer can freeze nvim, so return a
          -- fake parser on an empty buffer if current buffer is big
          if
            vim.treesitter._create_parser
            and vim.api.nvim_buf_is_valid(buf)
            and vim.b[buf].bigfile
          then
            return vim.treesitter._create_parser(
              vim.api.nvim_create_buf(false, true),
              vim.treesitter.language.get_lang(vim.bo.ft) or vim.bo.ft
            )
          end
          return ts_get_parser(buf, ...)
        end

        ---@diagnostic disable-next-line: duplicate-set-field
        function vim.treesitter.foldexpr(...)
          if vim.b.bigfile then
            return
          end
          return ts_foldexpr(...)
        end
      end,
    },
  }, {
    'BufReadPre',
    {
      desc = 'Disable options in big files.',
      callback = function(args)
        local buf = args.buf
        if not vim.b[buf].bigfile then
          return
        end
        vim.api.nvim_buf_call(buf, function()
          vim.opt_local.spell = false
          vim.opt_local.swapfile = false
          vim.opt_local.undofile = false
          vim.opt_local.breakindent = false
          vim.opt_local.foldmethod = 'manual'
        end)
      end,
    },
  }, {
    { 'TextChanged', 'FileType' },
    {
      desc = 'Stop treesitter in big files.',
      callback = function(args)
        local buf = args.buf
        if vim.b[buf].bigfile and require('utils.ts').is_active(buf) then
          vim.treesitter.stop(buf)
          vim.bo[buf].syntax = 'ON'
        end
      end,
    },
  })
end

augroup('yank_highlight', {
  { 'TextYankPost', 'TextPutPost' },
  {
    desc = 'Highlight the selection on yank.',
    callback = function()
      pcall(vim.hl.hl_op, {
        higroup = 'Visual',
        timeout = 200,
      })
    end,
  },
})

augroup('win_close_jmp', {
  'WinClosed',
  {
    nested = true,
    desc = 'Jump to last accessed window on closing the current one.',
    command = "if expand('<amatch>') == win_getid() | wincmd p | endif",
  },
})

augroup('last_pos_jmp', {
  'BufReadPre',
  {
    desc = 'Last position jump.',
    callback = function(args)
      -- `BufReadPre` can be triggered multiple times for the same buffer due
      -- to lazy-loading
      -- We should skip re-triggered events to prevent re-setting cursor pos
      -- which can unexpectedly override target line number given in cmdline,
      -- i.e. `nvim <file> +<linenr>`
      if vim.b[args.buf].lpj then
        return
      end
      vim.b[args.buf].lpj = true

      vim.api.nvim_create_autocmd('FileType', {
        once = true,
        buf = args.buf,
        callback = function(a)
          local ft = vim.bo[a.buf].ft
          if ft == 'gitcommit' or ft == 'gitrebase' then
            return
          end
          local last_pos = vim.api.nvim_buf_get_mark(a.buf, '"')
          if vim.deep_equal(last_pos, { 0, 0 }) then
            return
          end
          for _, win in ipairs(vim.fn.win_findbuf(a.buf)) do
            pcall(vim.api.nvim_win_set_cursor, win, last_pos)
          end
        end,
      })
    end,
  },
})

do
  ---Set the buffer-local directory (`:bcd`) of `buf` to its project root
  ---@param buf integer
  local function set_root_dir(buf)
    local file = vim.api.nvim_buf_get_name(buf)
    -- Don't change cwd of special buffers, e.g. help buffers or oil preview
    -- buffers
    if file == '' or vim.bo[buf].bt ~= '' then
      return
    end

    local fs_utils = require('utils.fs')
    local root_dir =
      fs_utils.root(file, vim.b[buf].root_markers or fs_utils.root_markers)
    if
      not root_dir
      or fs_utils.is_home_dir(root_dir)
      or fs_utils.is_root_dir(root_dir)
    then
      root_dir = vim.fs.dirname(file)
    end

    vim.b[buf]._root_dir = root_dir
    vim.api.nvim_buf_call(buf, function()
      pcall(vim.cmd.bcd, {
        root_dir,
        mods = { silent = true, emsg_silent = true },
      })
    end)
  end

  -- `BufWinEnter` comes after `FileType`, so ftplugins can set
  -- `b:root_markers` before the root is resolved once per buffer
  augroup('auto_cwd', {
    'BufWinEnter',
    {
      desc = 'Set buffer-local directory to project root.',
      callback = function(args)
        if vim.b[args.buf]._root_dir == nil then
          set_root_dir(args.buf)
        end
      end,
    },
  }, {
    'BufFilePost',
    {
      desc = 'Update buffer-local directory after renaming.',
      callback = function(args)
        set_root_dir(args.buf)
      end,
    },
  }, {
    'FileType',
    {
      desc = 'Update buffer-local directory after filetype change.',
      callback = function(args)
        if vim.b[args.buf]._root_dir == nil then
          return
        end
        -- Wait for ftplugins to set `b:root_markers`
        vim.schedule(function()
          if vim.api.nvim_buf_is_valid(args.buf) then
            set_root_dir(args.buf)
          end
        end)
      end,
    },
  })
end

augroup('prompt_keymaps', {
  'BufEnter',
  {
    desc = 'Undo automatic <C-w> remap in prompt buffers.',
    callback = function(args)
      if vim.bo[args.buf].buftype == 'prompt' then
        vim.keymap.set('i', '<C-w>', '<C-S-W>', { buf = args.buf })
      end
    end,
  },
})

do
  local win_ratio = {}
  augroup('keep_win_ratio', {
    { 'VimResized', 'TabEnter' },
    {
      desc = 'Keep window ratio after resizing nvim.',
      callback = function()
        vim.g._vim_resized = true
        vim.api.nvim_create_autocmd('WinResized', {
          once = true,
          callback = function()
            vim.g._vim_resized = nil
          end,
        })
        require('utils.win').restore_ratio(win_ratio)
      end,
    },
  }, {
    'WinResized',
    {
      desc = 'Record window ratio.',
      callback = function()
        -- Don't record ratio if window resizing is caused by vim resizing
        if vim.g._vim_resized then
          return
        end
        require('utils.win').save_ratio(win_ratio, vim.v.event.windows)
      end,
    },
  }, {
    { 'TermOpen', 'WinNew' },
    {
      desc = 'Record window ratio.',
      callback = function()
        require('utils.win').save_ratio(win_ratio, vim.api.nvim_list_wins())
      end,
    },
  })
end

-- Fix bug where windows with fixed height are resized after opening/closing
-- windows with winbar attached, see https://github.com/neovim/neovim/issues/30955
--
-- This does not fix windows with fixed height being resized on `<C-w>=` if
-- multiple horizontal splits are opened/closed after the creation of the
-- fixed-height window
do
  local win_heights = {}

  ---Save heights for fixed-height widows
  local function win_save_fixed_heights()
    require('utils.win').save_heights(
      win_heights,
      vim
        .iter(vim.api.nvim_tabpage_list_wins(0))
        :filter(function(win)
          return vim.wo[win].winfixheight
        end)
        :totable()
    )
  end

  augroup('fix_winfixheight_with_winbar', {
    { 'WinNew', 'WinClosed' },
    {
      desc = 'Save heights for windows with a fixed height.',
      callback = function()
        -- Set flag to indicate that a new window is created or an existing
        -- window is closed, so that we can distinguish between manual resizing
        -- and resizing due to window creation/deletion
        vim.g._win_list_changed = true
        vim.schedule(function()
          vim.g._win_list_changed = nil
        end)

        -- Schedule to wait for `winfixheight` to be set after opening a new
        -- window
        vim.schedule(win_save_fixed_heights)
      end,
    },
  }, {
    'OptionSet',
    {
      desc = 'Save heights for windows with a fixed height.',
      pattern = 'winfixheight',
      callback = win_save_fixed_heights,
    },
  }, {
    'WinResized',
    {
      desc = 'Restore heights for windows with a fixed height.',
      callback = function()
        -- Update window height instead of restoring it on manual resizing,
        -- else the fixed-height window will be restored to height before the
        -- manual resizing after win open/close
        if not vim.g._win_list_changed then
          win_save_fixed_heights()
          return
        end
        require('utils.win').restore_heights(win_heights)
      end,
    },
  }, {
    'FileType',
    {
      desc = 'Set quickfix window initial height.',
      pattern = 'qf',
      callback = function(args)
        -- Quickfix window height can be incorrectly set to a value larger
        -- than 10 (the default value) if there's vertical splits with winbar
        -- attached above the quickfix window
        pcall(vim.api.nvim_win_resize, vim.fn.bufwinid(args.buf), -1, 10)
      end,
    },
  })
end

augroup('fix_cmdline_iskeyword', {
  'CmdLineEnter',
  {
    desc = 'Have consistent &iskeyword and &lisp in Ex command-line mode.',
    pattern = '[:>/?=@]',
    callback = function(args)
      -- Don't reset 'iskeyword' and 'lisp' in insert or append command-line
      -- mode ('-'): if we are inserting into a lisp file, we want to have the
      -- same behavior as in insert mode
      vim.g._isk_lisp_buf = args.buf
      vim.g._isk_save = vim.bo[args.buf].isk
      vim.g._lisp_save = vim.bo[args.buf].lisp
      vim.cmd.setlocal('isk&')
      vim.cmd.setlocal('lisp&')
    end,
  },
}, {
  'CmdLineLeave',
  {
    desc = 'Restore &iskeyword after leaving command-line mode.',
    pattern = '[:>/?=@]',
    callback = function()
      if
        vim.g._isk_lisp_buf
        and vim.api.nvim_buf_is_valid(vim.g._isk_lisp_buf)
        and vim.g._isk_save ~= vim.b[vim.g._isk_lisp_buf].isk
      then
        vim.bo[vim.g._isk_lisp_buf].isk = vim.g._isk_save
        vim.bo[vim.g._isk_lisp_buf].lisp = vim.g._lisp_save
        vim.g._isk_save = nil
        vim.g._lisp_save = nil
        vim.g._isk_lisp_buf = nil
      end
    end,
  },
})

-- Make `colorcolumn` follow `textwidth` automatically
augroup('dynamic_cc', {
  { 'BufNew', 'BufEnter' },
  {
    desc = 'Set `colorcolumn` to follow `textwidth` in new buffers.',
    callback = function(args)
      if vim.bo[args.buf].tw == 0 then
        return
      end

      for _, win in ipairs(vim.fn.win_findbuf(args.buf)) do
        if vim.wo[win].cc == '' or vim.wo[win].cc:find('+', 1, true) then
          goto continue
        end
        vim.b[args.buf].cc = vim.wo[win].cc
        vim.wo[win][0].cc = '+1'
        ::continue::
      end
    end,
  },
}, {
  'OptionSet',
  {
    desc = 'Set `colorcolumn` to follow `textwidth` when `textwidth` is set.',
    pattern = 'textwidth',
    callback = function()
      if vim.v.option_command == 'setglobal' then
        return
      end

      local cc_is_relative = vim.wo.cc:find('+', 1, true)
      local wins = vim.fn.win_findbuf(vim.api.nvim_get_current_buf())

      -- `textwidth` is set, make `colorcolumn` follow it
      if vim.v.option_new > 0 and not cc_is_relative then
        vim.b.cc = vim.wo.cc
        for _, win in ipairs(wins) do
          if vim.wo[win].cc ~= '' then
            vim.wo[win][0].cc = '+1'
          end
        end
        return
      end

      -- `textwidth` is unset, restore `colorcolumn`
      if vim.v.option_new == 0 and cc_is_relative and vim.b.cc then
        for _, win in ipairs(wins) do
          if vim.wo[win].cc ~= '' then
            vim.wo[win][0].cc = vim.b.cc
          end
        end
        vim.b.cc = nil
      end
    end,
  },
})

do
  ---Check if a window is normal (has empty win type)
  ---@param win integer
  ---@return boolean
  local function win_is_normal(win)
    return vim.fn.win_gettype(win) == ''
  end

  ---Get list of normal windows in given tabpage
  ---@param tab integer tabpage id
  ---@return integer[]
  local function tabpage_list_normal_wins(tab)
    return vim
      .iter(vim.api.nvim_tabpage_list_wins(tab))
      :filter(win_is_normal)
      :totable()
  end

  augroup('session_wipe_empty_bufs', {
    'SessionLoadPost',
    {
      desc = 'Wipe empty buffers after loading session.',
      nested = true,
      callback = function()
        local whitelist = {} ---@type table<integer, true>

        -- Don't wipe out buffers in tabpages that shows <= 1 valid buffers, else
        -- the tabpage will be closed or the layout will change
        for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
          local buf = nil ---@type integer?

          for _, win in ipairs(tabpage_list_normal_wins(tab)) do
            local win_buf = vim.api.nvim_win_get_buf(win)
            buf = buf or win_buf
            if buf ~= win_buf then -- second buf in tabpage found
              goto continue
            end
          end

          if buf then
            whitelist[buf] = true
          end
          ::continue::
        end

        -- Wipe out invalid buffers
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
          if whitelist[buf] or not require('utils.buf').is_empty(buf) then
            goto continue
          end
          local bufname = vim.api.nvim_buf_get_name(buf)
          if bufname:match('://') then
            goto continue
          end
          -- Don't use async fs_stat and delete the buffer in callback here,
          -- else the buffer won't be deleted because nvim api cannot be called
          -- in a fast event context, see `:h E5560`
          if not vim.uv.fs_stat(bufname) then
            pcall(vim.api.nvim_buf_delete, buf, {})
          end
          ::continue::
        end
      end,
    },
  })
end

-- Use vertical splits for help windows
augroup('HelpConfig', {
  'FileType',
  {
    pattern = 'help',
    callback = function()
      vim.bo.bufhidden = 'unload'
      vim.cmd.wincmd('L')
      vim.cmd.wincmd('=')
    end,
  },
})

augroup('EasyQuit', {
  'FileType',
  {
    pattern = { 'man', 'nvim-pack', 'help' },
    command = [[nnoremap <buffer><silent> q :quit<CR>]],
  },
})

augroup('BufferConfig', {
  'BufWritePre',
  {
    desc = 'Remove trailing whitespaces.',
    callback = function(args)
      local buf = args.buf
      if
        vim.b[buf].trim_whitespace == false
        or vim.g.trim_whitespace == false
        or not vim.bo[buf].modifiable
        or vim.bo[buf].binary
        or vim.tbl_contains(
          { 'diff', 'patch', 'gitsendemail', 'markdown' },
          vim.bo[buf].filetype
        )
      then
        return
      end
      local view = vim.fn.winsaveview()
      vim.cmd([[keeppatterns %s/\s\+$//e]])
      vim.fn.winrestview(view)
    end,
  },
})
