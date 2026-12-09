local M = {}

vim.api.nvim_create_autocmd({ 'BufWrite', 'FileChangedShellPost' }, {
  group = vim.api.nvim_create_augroup('git.refresh_writetick', {}),
  callback = function(args)
    vim.b[args.buf].git_writetick = vim.uv.hrtime()
  end,
})

---Output of git commands, indexed by buffer and joined command args
---@type table<integer, table<string, { tick: integer, out: string? }>>
local exec_cache = vim.defaulttable(function()
  return {}
end)

vim.api.nvim_create_autocmd('BufWipeout', {
  group = vim.api.nvim_create_augroup('git.clear_exec_cache', {}),
  callback = function(args)
    exec_cache[args.buf] = nil
  end,
})

---@class git.diffstat
---@field add? integer
---@field removed? integer
---@field changed? integer

---Get the diff stats for the current buffer asynchronously
---@param buf integer? buffer handler, defaults to the current buffer
---@param args string[]? arguments passed to `git` command
---@return git.diffstat? # diff stats
function M.diffstat(buf, args)
  buf = vim._resolve_bufnr(buf or 0)
  if not vim.api.nvim_buf_is_valid(buf) then
    return {}
  end

  if
    (vim.b[buf].git_diffstat_writetick or 0) < (vim.b[buf].git_writetick or 1)
  then
    local bufname = vim.api.nvim_buf_get_name(buf)
    local dirname = vim.fs.dirname(bufname)
    local now = vim.uv.hrtime()
    vim.b[buf].git_diffstat_writetick = now
    -- Spawning blocks, keep it out of the statusline redraw
    vim.schedule_wrap(pcall)(
      vim.system,
      vim.list_extend({ 'git', '-C', dirname, unpack(args or {}) }, {
        '--no-pager',
        'diff',
        '-U0',
        '--no-color',
        '--no-ext-diff',
        '--',
        bufname,
      }),
      { stderr = false },
      vim.schedule_wrap(function(o)
        if not vim.api.nvim_buf_is_valid(buf) then
          return
        end

        local stat = { added = 0, removed = 0, changed = 0 }
        for _, line in ipairs(vim.split(o.stdout, '\n')) do
          if line:find('^@@ ') then
            local num_lines_old, num_lines_new =
              line:match('^@@ %-%d+,?(%d*) %+%d+,?(%d*)')
            num_lines_old = tonumber(num_lines_old) or 1
            num_lines_new = tonumber(num_lines_new) or 1
            local num_lines_changed = math.min(num_lines_old, num_lines_new)
            stat.changed = stat.changed + num_lines_changed
            if num_lines_old > num_lines_new then
              stat.removed = stat.removed + num_lines_old - num_lines_changed
            else
              stat.added = stat.added + num_lines_new - num_lines_changed
            end
          end
        end

        if vim.b[buf].git_diffstat_writetick == now then
          vim.b[buf].git_diffstat = o.code == 0 and stat or nil
        end
      end)
    )
  end

  return vim.b[buf].git_diffstat
end

---Asynchronously execute git command and get output
---NOTE: output can be out of date
---@param buf integer? buffer handler, defaults to the current buffer
---@param args string[] arguments passed to `git` command
---@param once boolean? run once per buffer instead of again after each write
---@return string?
function M.execute(buf, args, once)
  buf = vim._resolve_bufnr(buf or 0)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end

  local key = table.concat(args, '\0')
  local entry = exec_cache[buf][key]
  if
    not entry or (not once and entry.tick < (vim.b[buf].git_writetick or 1))
  then
    local now = vim.uv.hrtime()
    entry = { tick = now, out = entry and entry.out }
    exec_cache[buf][key] = entry
    -- Spawning blocks, keep it out of the statusline redraw
    vim.schedule_wrap(pcall)(
      vim.system,
      {
        'git',
        '-C',
        vim.fs.dirname(vim.api.nvim_buf_get_name(buf)),
        unpack(args),
      },
      { stderr = false },
      vim.schedule_wrap(function(o)
        if entry.tick == now then
          entry.out = o.code == 0 and vim.trim(o.stdout) or nil
        end
      end)
    )
  end

  return entry.out
end

---Get buffer's current work tree and git dir, resolved once per buffer
---@param buf integer? buffer handler, default to current buffer
---@return string? work_tree
---@return string? git_dir
function M.resolve_context(buf)
  buf = vim._resolve_bufnr(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end

  return M.execute(buf, { 'rev-parse', '--show-toplevel' }, true),
    M.execute(buf, { 'rev-parse', '--git-dir' }, true)
end

return M
