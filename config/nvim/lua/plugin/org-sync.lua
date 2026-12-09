local org_dir = vim.fs.normalize('~/Documents/Org') .. '/'
local bin_dir = vim.fs.normalize('~/.local/bin') .. '/'
local debounce_ms = 1000
local timer = assert(vim.uv.new_timer())
local mirror_pending = false

local function run()
  local script = mirror_pending and '"$0" && "$1"' or '"$0"'
  mirror_pending = false
  vim.system(
    {
      'systemd-cat',
      '-t',
      'org-sync',
      'sh',
      '-c',
      script,
      bin_dir .. 'org-sync',
      bin_dir .. 'org-mirror',
    },
    { detach = true },
    vim.schedule_wrap(function(obj)
      if obj.code == 0 then
        vim.cmd.checktime()
        return
      end
      vim.notify(
        string.format(
          'Org sync failed (exit %d), see journalctl --user -t org-sync',
          obj.code
        ),
        vim.log.levels.ERROR
      )
    end)
  )
end

---@param mirror boolean
local function schedule(mirror)
  mirror_pending = mirror_pending or mirror
  timer:start(debounce_ms, 0, vim.schedule_wrap(run))
end

local function setup()
  if vim.g.loaded_org_sync ~= nil then
    return
  end
  vim.g.loaded_org_sync = true

  local group = vim.api.nvim_create_augroup('org_sync', {})
  local pattern = org_dir .. '*'
  vim.api.nvim_create_autocmd('BufReadPost', {
    group = group,
    pattern = pattern,
    desc = 'Pull Org notes from Drive.',
    callback = function()
      schedule(false)
    end,
  })
  vim.api.nvim_create_autocmd('BufWritePost', {
    group = group,
    pattern = pattern,
    desc = 'Push Org notes to Drive and the INAOE mirrors.',
    callback = function()
      schedule(true)
    end,
  })
  vim.api.nvim_create_autocmd('FocusGained', {
    group = group,
    desc = 'Pull Org notes edited elsewhere while nvim was unfocused.',
    callback = function()
      if vim.startswith(vim.api.nvim_buf_get_name(0), org_dir) then
        schedule(false)
      end
    end,
  })
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = group,
    desc = 'Run a pending Org sync before nvim exits.',
    callback = function()
      if timer:is_active() then
        timer:stop()
        run()
      end
    end,
  })

  schedule(false)
end

return { setup = setup }
