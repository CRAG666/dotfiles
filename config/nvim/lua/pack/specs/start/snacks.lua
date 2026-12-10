return {
  src = 'https://github.com/folke/snacks.nvim',
  data = {
    -- Only the dashboard and the explorer on a directory show icons on the
    -- first redraw, else nvim-web-devicons loads after it
    deps = (vim.fn.argc(-1) == 0 or vim.fn.isdirectory(vim.fn.argv(0)) == 1)
        and {
          {
            src = 'https://github.com/nvim-tree/nvim-web-devicons',
            data = { optional = false },
          },
        }
      or nil,
    -- events = { 'VimEnter' },
    postload = function()
      require('snacks').setup({
        dashboard = {
          enabled = vim.fn.argc(-1) == 0
            or vim.fn.isdirectory(vim.fn.argv(0)) == 1,
          sections = {
            {
              section = 'terminal',
              cmd = 'oh-my-logo "Diego\nCrag" ocean --filled -d diagonal --block-font block',
              height = 15,
              align = 'center',
              indent = 0,
              ttl = 60 * 60,
              padding = 1,
            },
            { section = 'keys', gap = 1 },
            {
              icon = ' ',
              title = 'Recent Files',
              section = 'recent_files',
              indent = 2,
              padding = { 2, 2 },
            },
            {
              icon = ' ',
              title = 'Projects',
              section = 'projects',
              indent = 2,
              padding = 2,
            },
          },
        },
        bigfile = { enabled = false },
        animate = { enabled = true },
        scroll = { enabled = false },
        quickfile = { enabled = false },
        statuscolumn = { enabled = false },
        dim = { enabled = false },
        indent = { enabled = true },
        scope = {
          enabled = true,
          -- Injections make every scope update parse the whole document
          treesitter = { injections = false },
        },
        layout = { enabled = true },
        picker = {
          enabled = true,
          layout = {
            --   preset = 'sidebar',
            -- layout = {
            --   width = 0.9,
            --   height = 0.9,
            --   -- position = 'right'
            -- },
            layout = {
              box = 'vertical',
              backdrop = false,
              row = -1,
              width = 0,
              height = 0.6,
              border = 'top',
              title = ' {title} {live} {flags}',
              title_pos = 'left',
              { win = 'input', height = 1, border = 'bottom' },
              {
                box = 'horizontal',
                { win = 'list', border = 'none' },
                {
                  win = 'preview',
                  title = '{preview}',
                  width = 0.6,
                  border = 'left',
                },
              },
            },
          },
          previewers = {
            diff = {
              builtin = false,
            },
            git = {
              builtin = false,
            },
          },
        },
        image = { enabled = true },
        explorer = { enabled = true },
        input = { enabled = true },
        notifier = {
          enabled = true,
        },
        words = { enabled = true },
      })

      local key = require('utils.keymap')

      local top_leader_maps = {
        {
          ',',
          function()
            require('snacks').picker.buffers()
          end,
          'Buffers',
        },
        {
          '/',
          function()
            require('snacks').picker.grep()
          end,
          'Grep',
        },
        {
          ':',
          function()
            require('snacks').picker.command_history()
          end,
          'Command History',
        },
        {
          '.',
          function()
            require('snacks').explorer()
          end,
          'File Explorer',
        },
        {
          "'",
          function()
            require('snacks').picker.marks()
          end,
          'Marks',
        },
        {
          'x',
          function()
            require('snacks').scratch()
          end,
          'Toggle Scratch Buffer',
        },
        {
          'S',
          function()
            require('snacks').scratch.select()
          end,
          'Select Scratch Buffer',
        },
        {
          'bd',
          function()
            require('snacks').bufdelete()
          end,
          'Delete Buffer',
        },
        {
          'cR',
          function()
            require('snacks').rename.rename_file()
          end,
          'Rename File',
        },
        {
          'un',
          function()
            require('snacks').notifier.hide()
          end,
          'Dismiss All Notifications',
        },
        {
          'N',
          function()
            require('snacks').win({
              file = vim.api.nvim_get_runtime_file('doc/news.txt', false)[1],
              width = 0.6,
              height = 0.6,
              wo = {
                spell = false,
                wrap = false,
                signcolumn = 'yes',
                statuscolumn = ' ',
                conceallevel = 3,
              },
            })
          end,
          'Neovim News',
        },
      }
      key.pmaps('n', '<leader>', top_leader_maps)

      local find_maps = {
        {
          'c',
          function()
            require('snacks').picker.files({ cwd = vim.fn.stdpath('config') })
          end,
          'Find Config File',
        },
        {
          'd',
          function()
            require('snacks').picker.files({ cwd = vim.fn.expand('%:p:h') })
          end,
          'Find Files in directory',
        },
        {
          'f',
          function()
            require('snacks').picker.files({
              cwd = vim.lsp.buf.list_workspace_folders()[1] or '.',
            })
          end,
          'Find Files in root path',
        },
        {
          'g',
          function()
            require('snacks').picker.git_files()
          end,
          'Find Git Files',
        },
        {
          'p',
          function()
            require('snacks').picker.projects()
          end,
          'Projects',
        },
        {
          'r',
          function()
            require('snacks').picker.recent()
          end,
          'Recent',
        },
      }
      key.pmaps('n', '<leader>f', find_maps)

      local git_maps = {
        {
          'b',
          function()
            require('snacks').picker.git_branches()
          end,
          'Git Branches',
        },
        {
          'l',
          function()
            require('snacks').picker.git_log()
          end,
          'Git Log',
        },
        {
          'L',
          function()
            require('snacks').picker.git_log_line()
          end,
          'Git Log Line',
        },
        {
          't',
          function()
            require('snacks').picker.git_status()
          end,
          'Git Status',
        },
        {
          'T',
          function()
            require('snacks').picker.git_stash()
          end,
          'Git Stash',
        },
        {
          'd',
          function()
            require('snacks').picker.git_diff()
          end,
          'Git Diff (Hunks)',
        },
        {
          'f',
          function()
            require('snacks').picker.git_log_file()
          end,
          'Git Log File',
        },
      }
      key.pmaps('n', '<leader>g', git_maps)

      local search_maps = {
        {
          'B',
          function()
            require('snacks').picker.grep_buffers()
          end,
          'Grep Open Buffers',
        },
        {
          "'",
          function()
            require('snacks').picker.registers()
          end,
          'Registers',
        },
        {
          '/',
          function()
            require('snacks').picker.search_history()
          end,
          'Search History',
        },
        {
          'a',
          function()
            require('snacks').picker.autocmds()
          end,
          'Autocmds',
        },
        {
          'b',
          function()
            require('snacks').picker.lines()
          end,
          'Buffer Lines',
        },
        {
          'c',
          function()
            require('snacks').picker.commands()
          end,
          'Commands',
        },
        {
          'D',
          function()
            require('snacks').picker.diagnostics()
          end,
          'Diagnostics',
        },
        {
          'd',
          function()
            require('snacks').picker.diagnostics_buffer()
          end,
          'Buffer Diagnostics',
        },
        {
          'h',
          function()
            require('snacks').picker.help()
          end,
          'Help Pages',
        },
        {
          'H',
          function()
            require('snacks').picker.highlights()
          end,
          'Highlights',
        },
        {
          'i',
          function()
            require('snacks').picker.icons()
          end,
          'Icons',
        },
        {
          'j',
          function()
            require('snacks').picker.jumps()
          end,
          'Jumps',
        },
        {
          'k',
          function()
            require('snacks').picker.keymaps()
          end,
          'Keymaps',
        },
        {
          'l',
          function()
            require('snacks').picker.loclist()
          end,
          'Location List',
        },
        {
          'm',
          function()
            require('snacks').picker.man()
          end,
          'Man Pages',
        },
        {
          'q',
          function()
            require('snacks').picker.qflist()
          end,
          'Quickfix List',
        },
        {
          'r',
          function()
            require('snacks').picker.resume()
          end,
          'Resume',
        },
        {
          'u',
          function()
            require('snacks').picker.undo()
          end,
          'Undo History',
        },
        {
          's',
          function()
            require('snacks').picker.lsp_symbols()
          end,
          'LSP Symbols',
        },
        {
          'S',
          function()
            require('snacks').picker.lsp_workspace_symbols()
          end,
          'LSP Workspace Symbols',
        },
      }

      key.map({ 'n', 'x' }, '<leader>sw', function()
        require('snacks').picker.grep_word()
      end, { desc = 'Visual selection or word' })

      key.pmaps('n', '<leader>s', search_maps)

      key.map('n', '<leader>uC', function()
        require('snacks').picker.colorschemes()
      end, { desc = 'Colorschemes' })

      local lsp_maps = {
        {
          'd',
          function()
            require('snacks').picker.lsp_definitions()
          end,
          'Goto Definition',
        },
        {
          'D',
          function()
            require('snacks').picker.lsp_declarations()
          end,
          'Goto Declaration',
        },
        {
          'rr',
          function()
            require('snacks').picker.lsp_references()
          end,
          'References',
          { nowait = true },
        },
        {
          'ri',
          function()
            require('snacks').picker.lsp_implementations()
          end,
          'Goto Implementation',
        },
        {
          'rt',
          function()
            require('snacks').picker.lsp_type_definitions()
          end,
          'Goto T[y]pe Definition',
        },
      }
      key.pmaps('n', 'g', lsp_maps)

      key.map('n', ']r', function()
        require('snacks').words.jump(vim.v.count1)
      end, { desc = 'Next Reference' })
      key.map('n', '[r', function()
        require('snacks').words.jump(-vim.v.count1)
      end, { desc = 'Prev Reference' })
    end,
  },
}
