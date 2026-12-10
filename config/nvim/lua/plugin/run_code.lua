local key = require('utils.keymap')

local function load()
  vim.opt.runtimepath:prepend(vim.fn.expand('~/Git/code_runner.nvim'))
  local preview_cmd = '/bin/zathura'
  require('code_runner').setup({
    mode = 'better_term',
    better_term = {
      number = 0,
    },
    filetype = {
      typst = 'typst compile',
      v = 'v run',
      tex = function(...)
        local tectonic = require('code_runner.hooks.tectonic')
        local hr_preview_pdf = require('code_runner.hooks.preview_pdf')
        require('code_runner.hooks.ui').select({
          Project = function()
            tectonic.build()
            vim.g.tectonic_enabled = true
            vim.cmd('VimtexView')
          end,
          ['Project + logs'] = function()
            tectonic.build('--synctex --keep-logs')
            vim.g.tectonic_enabled = true
            vim.cmd('VimtexView')
          end,
          ['Single (tectonic)'] = function()
            tectonic.single('--synctex --keep-logs')
            vim.g.tectonic_enabled = true
            vim.cmd('VimtexView')
          end,
          ['Single (pdflatex)'] = function()
            local pdflatex = vim.fn.expand('~/.local/bin/pdflatex')
            if vim.fn.executable(pdflatex) == 0 then
              return vim.notify('pdflatex not found: ' .. pdflatex)
            end
            hr_preview_pdf.run({
              command = pdflatex,
              args = { '-interaction=nonstopmode', 'main.tex' },
              preview_cmd = preview_cmd,
              overwrite_output = '.',
            })
          end,
        })
      end,
      quarto = function(...)
        local quarto = require('code_runner.hooks.utils').create_job_runner({
          label = 'Quarto',
          stop_command = 'QuartoStop',
        })
        local root = vim.fn.expand('%:p')
        quarto.start(
          ('quarto preview %s --no-browser --port 4444'):format(root)
        )
        vim.defer_fn(function()
          vim.ui.open('http://localhost:4444')
        end, 10000)
      end,
      markdown = function(...)
        local hr_preview_pdf = require('code_runner.hooks.preview_pdf')
        require('code_runner.hooks.ui').select({
          Latex = function()
            hr_preview_pdf.run({
              command = 'pandoc',
              args = { '$fileName', '-o', '$tmpFile', '-t pdf' },
              preview_cmd = preview_cmd,
            })
          end,
          Beamer = function()
            hr_preview_pdf.run({
              command = 'pandoc',
              args = { '$fileName', '-o', '$tmpFile', '-t beamer' },
              preview_cmd = preview_cmd,
            })
          end,
          Eisvogel = function()
            hr_preview_pdf.run({
              command = 'bash',
              args = { './build.sh' },
              preview_cmd = preview_cmd,
              overwrite_output = '.',
            })
          end,
        })
      end,
      c = function(...)
        local c_base = {
          'cd $dir &&',
          'gcc $fileName -o',
          '/tmp/$fileNameWithoutExt',
        }
        local c_exec = {
          '&& /tmp/$fileNameWithoutExt &&',
          'rm /tmp/$fileNameWithoutExt',
        }
        vim.ui.input({ prompt = 'Add more args:' }, function(input)
          c_base[4] = input
          require('code_runner.commands').run_from_fn(
            vim.list_extend(c_base, c_exec)
          )
        end)
      end,
      cpp = function(...)
        local cpp_base = {
          [[cd '$dir' &&]],
          'g++ $fileName -o',
          '/tmp/$fileNameWithoutExt',
        }
        local cpp_exec = {
          '&& /tmp/$fileNameWithoutExt &&',
          'rm /tmp/$fileNameWithoutExt',
        }
        vim.ui.input({ prompt = 'Add more args:' }, function(input)
          cpp_base[4] = input
          require('code_runner.commands').run_from_fn(
            vim.list_extend(cpp_base, cpp_exec)
          )
        end)
      end,
      python = "python -u '$dir/$fileName'",
      sh = 'bash',
      typescriptreact = 'yarn dev$end',
    },
    project_path = vim.fn.expand('~/.config/nvim/project_manager.json'),
  })
  require('plugin.term').setup()
end

if vim.fn.isdirectory(vim.fn.expand('~/Git/code_runner.nvim')) == 1 then
  key.map_lazy('code_runner', load, 'n', '<leader>mc', function()
    require('code_runner').run_code()
  end, { desc = 'Compile and run code' })
end
