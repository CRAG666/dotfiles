local M = {}

---@class pack.structured_spec.data
---Mark plugin as optional
---
---Plugins marked as optional will not be installed, managed or enabled unless
---there's another spec for the same plugin with `optional=nil` or
---`optional=false`
---
---Useful for optional dependencies and plugins that are only used under
---specific conditions
---@field optional? boolean
---@field deps? pack.spec|pack.spec[] Dependencies of the plugin, always loaded **before** the main plugin
---@field exts? pack.spec|pack.spec[] Extensions of the plugin, always loaded **after** the main plugin
---Build command for the plugin, useful for plugins that need
---compilation/building steps, can be a string, a list of string, or a function
---
---If it is a string with ':' prefix, `build` is treated as a vim command,
---otherwise it is treated as a sh command and executed with `sh -c`
---
---If it is a list of string, it is treated as a command following by its
---arguments
---
---If a function is provided, the function is called with the plugin spec and
---path to build the plugin
---@field build? string|string[]|fun(spec: pack.spec, path: string)
---@field init? fun(spec: pack.spec, path: string) Function to call at startup to setup the plugin
---Custom loader for the plugin
---
---When specified, `preload` and `postload` will not execute unless explicitly
---called in `loader`. The loader is fully responsible for loading the plugin
---and handling pre/post-load callbacks
---@field load? fun(spec: pack.spec, path: string)
---@field preload? fun(spec: pack.spec, path: string) Function to execute before loading the plugin
---@field postload? fun(spec: pack.spec, path: string) Function to execute after loading the plugin
---Mark the plugin as lazy-loaded
---
---Unlike non-lazy plugins that are loaded on startup, lazy-loaded plugins can
---be loaded on specific keys, events, commands, or manually using
---`utils.pack.load()`
---@field lazy? boolean
---Defer loading triggered during startup until after the first redraw
---
---With `'idle'`, load while idle after any trigger instead of blocking on it
---@field defer? boolean|'idle'
---Load the plugin while idle after the first redraw instead of blocking on
---its first trigger
---@field idle? boolean
---Whether the plugin is registered as a dependency/extension of another plugin
---Plugins that are both explicitly registered as stand-alone and as deps/exts
---have `asdeps=false`
---@field asdeps? boolean
---@field keys? load.key.spec|load.key.spec[] Keys that lazy-load the plugin
---@field events? load.event.spec|load.event.spec[] Events that lazy-load the plugin
---@field cmds? load.cmd.spec|load.cmd.spec[] Commands that lazy-load the plugin

---Extended pack spec with lazy-loading
---@class pack.structured_spec : vim.pack.Spec
---@field data? pack.structured_spec.data

---@alias pack.spec string|pack.structured_spec|vim.pack.Spec

---Merged plugin specs indexed by plugin src
---@type table<string, pack.structured_spec>
local specs_registry = {}

---Loaded plugins
---@type table<string, boolean>
local loaded = {}

---Plugins whose `init()` is already called
---@type table<string, boolean>
local initialized = {}

---Get plugin installation root dir
---@return string
function M.root()
  return vim.fs.joinpath(vim.fn.stdpath('data'), 'site/pack/core/opt')
end

---Get install path of a plugin given spec
---@param spec pack.spec
function M.path(spec)
  return vim.fs.joinpath(M.root(), vim.fs.basename(spec.name or spec.src))
end

---Load a plugin with init, pre/post hooks, dependencies etc.
---@param spec pack.spec
---@param path string
function M.load(spec, path)
  if type(spec) == 'string' then
    spec = { src = spec }
  end

  if spec.data and spec.data.optional then
    return
  end

  if loaded[spec.src] then
    return
  end
  loaded[spec.src] = true

  spec.data = spec.data or {}

  -- Dependencies must be loaded before current plugin
  if spec.data.deps then
    if not vim.islist(spec.data.deps) then
      spec.data.deps = { spec.data.deps }
    end
    for _, dep in
      ipairs(spec.data.deps --[=[@as pack.spec[]]=])
    do
      local dep_spec = specs_registry[type(dep) == 'string' and dep or dep.src]
      M.load(dep_spec, M.path(dep_spec))
    end
  end

  -- Custom per-spec load function takes full control of loading that plugin,
  -- including running pre/post-loading hooks as only the custom loader
  -- knows when the plugin can be considered as 'loaded'
  if spec.data.load then
    spec.data.load(spec, path)
  else
    if spec.data.preload then
      spec.data.preload(spec, path)
    end

    pcall(vim.cmd.packadd, vim.fs.basename(path))

    if spec.data.postload then
      spec.data.postload(spec, path)
    end
  end

  -- Extensions should be loaded after current plugin
  if spec.data.exts then
    if not vim.islist(spec.data.exts) then
      spec.data.exts = { spec.data.exts }
    end
    for _, ext in
      ipairs(spec.data.exts --[=[@as pack.spec[]]=])
    do
      local ext_spec = specs_registry[type(ext) == 'string' and ext or ext.src]
      M.load(ext_spec, M.path(ext_spec))
    end
  end
end

---Plugins to load while idle, as `{ spec, path }`
---@type [pack.spec, string][]
local idle_queue = {}

---Load queued plugins one per timer tick to keep input responsive
local function load_idle()
  local args = table.remove(idle_queue, 1)
  if not args then
    return
  end
  M.load(args[1], args[2])
  vim.defer_fn(load_idle, 10)
end

---Load a plugin while idle after the first redraw
---@param spec pack.spec
---@param path string
local function load_when_idle(spec, path)
  table.insert(idle_queue, { spec, path })
  if #idle_queue > 1 then
    return
  end
  local function start()
    vim.defer_fn(load_idle, 100)
  end
  if vim.v.vim_did_enter == 1 then
    start()
  else
    vim.api.nvim_create_autocmd('UIEnter', { once = true, callback = start })
  end
end

---Lazy-load plugin for given plugin spec
---@param spec pack.spec
---@param path string
function M.lazy_load(spec, path)
  spec.data = spec.data or {}

  if spec.data.init and not initialized[spec.src] then
    spec.data.init(spec, path)
    initialized[spec.src] = true
  end

  ---Whether the plugin is lazy-loaded
  ---Some plugin may set `spec.data.lazy` to `true` without setting
  ---cmd/key/event triggers to serve as a 'library'
  local lazy = spec.data.lazy

  local function load()
    if spec.data.defer == 'idle' then
      load_when_idle(spec, path)
      return
    end
    if not spec.data.defer or vim.v.vim_did_enter == 1 then
      M.load(spec, path)
      return
    end
    vim.api.nvim_create_autocmd('VimEnter', {
      once = true,
      callback = vim.schedule_wrap(function()
        M.load(spec, path)
      end),
    })
  end

  for _, trig in ipairs({ 'cmds', 'keys', 'events' }) do
    if not spec.data[trig] then
      goto continue
    end
    lazy = true
    require('utils.load')['on_' .. trig](spec.data[trig], spec.src, load)
    ::continue::
  end

  if not lazy and not (spec.data and spec.data.asdeps) then
    M.load(spec, path)
  end

  if spec.data.idle then
    load_when_idle(spec, path)
  end
end

---@class (partial) pack.structured_spec.opts : pack.structured_spec

---Add specified plugin spec with lazy-loading
---@param specs pack.spec|pack.spec[]
---@param default pack.structured_spec.opts? Default options to merge with the plugin spec table if the plugin is not registered
function M.register(specs, default)
  if not vim.islist(specs) then
    specs = { specs } ---@cast specs pack.spec[]
  end

  ---@cast specs pack.structured_spec[]
  for i, spec in ipairs(specs) do
    if type(spec) == 'string' then
      specs[i] = { src = spec }
    end
  end

  -- Set default fields in the spec, prepare for merging and registration
  for _, spec in ipairs(specs) do
    local existing_spec = specs_registry[spec.src]

    -- A plugin can flagged as an optional dependency of other plugins
    -- Optional plugins will not be installed and configured unless there's
    -- another spec for the same plugin without `data.optional` or with
    -- `data.optional` being `false`
    local optional = spec.data
      and spec.data.optional
      and (
        not existing_spec
        or existing_spec.data and existing_spec.data.optional
      )

    if not optional then
      spec.data = spec.data or {}
      spec.data.optional = false
    end
  end

  -- Actual registration
  for _, spec in ipairs(specs) do
    -- First register dependencies/Extensions
    if spec.data then
      if spec.data.deps then
        M.register(spec.data.deps, {
          data = { asdeps = true },
        })
      end
      if spec.data.exts then
        M.register(spec.data.exts, {
          data = { asdeps = true },
        })
      end
    end

    -- Then register self
    -- A plugin is only a dependency if every registration of it is one
    local existing_spec = specs_registry[spec.src]
    local asdeps = (
      spec.data.asdeps
      or vim.tbl_get(default or {}, 'data', 'asdeps')
      or false
    ) and (not existing_spec or existing_spec.data.asdeps or false)

    specs_registry[spec.src] =
      vim.tbl_deep_extend('force', existing_spec or default or {}, spec)

    -- `asdeps` in the existing and new spec should be `AND`ed together
    if specs_registry[spec.src].data then
      specs_registry[spec.src].data.asdeps = asdeps
    end
  end
end

---Maps from plugin spec src to building status
---@type table<string, boolean>
local built = {}

---Build plugin, e.g. build c/rust lib, install node dependencies, etc.
---comment
---@param spec pack.spec
---@param path string
---@param force? boolean build even if already built, e.g. after an update
function M.build(spec, path, force)
  -- Prevent building a plugin for multiple times during dependency resolution
  if
    not spec.data
    or not spec.data.build
    or (built[spec.src] and not force)
  then
    return
  end
  built[spec.src] = true

  -- Check whether the plugin is already built, if yes, don't re-build the
  -- plugin
  local built_file = vim.fs.joinpath(
    vim.fn.stdpath('state'),
    string.format('built_%s', spec.name or spec.src)
  )
  local built_info = require('utils.json').read(built_file)
  local stat = vim.uv.fs_stat(path)
  if not force and stat and stat.ino == built_info.ino then
    return
  end

  vim.notify(string.format('[utils.pack] Building %s', spec.src))

  -- Build can be a function, a vim command (starting with ':'), or a shell
  -- command
  local success ---@type boolean
  local err ---@type string

  if vim.is_callable(spec.data.build) then
    success, err = pcall(spec.data.build --[[@as function]], spec, path)
  elseif
    vim.startswith(spec.data.build --[[@as string]], ':')
  then
    success, err = pcall(
      vim.cmd --[[@as function]],
      spec
        .data
        .build --[[@as string]]
        :gsub('^:', '')
    )
  else
    local o = vim
      .system(
        type(spec.data.build) == 'table' and spec.data.build
          or { 'sh', '-c', spec.data.build },
        { cwd = path }
      )
      :wait()
    success = o.code == 0
    err = o.stderr
  end

  if success then
    -- Mark the plugin as successfully built
    require('utils.json').write(
      built_file,
      vim.tbl_deep_extend('force', built_info, { ino = stat and stat.ino })
    )
    vim.notify(
      string.format('[utils.pack] Successfully built plugin %s', spec.src)
    )
  else
    vim.notify(
      string.format('[utils.pack] Error building plugin %s: %s', spec.src, err),
      vim.log.levels.ERROR
    )
  end
end

---Append `items` to the list in `g:<name>`, skipping duplicates
---@param name string
---@param items string[]
function M.request(name, items)
  local list = vim.g[name] or {}
  for _, item in ipairs(items) do
    if not vim.list_contains(list, item) then
      list[#list + 1] = item
    end
  end
  vim.g[name] = list
end

local pack_add = vim.pack.add

---Wrapper of `vim.pack.add()` that handles lazy-loading, dependencies, etc.
---via the `data` field
---@param specs pack.spec|pack.spec[]
function M.add(specs)
  M.register(specs)

  -- Set autocmd to build plugin on pack changed (installed/updated)
  vim.api.nvim_create_autocmd('PackChanged', {
    group = vim.api.nvim_create_augroup('pack.build', { clear = true }),
    callback = function(args)
      if args.data.kind == 'delete' then
        return
      end
      M.build(args.data.spec, args.data.path, true)
    end,
  })

  specs = {}
  for _, spec in pairs(specs_registry) do
    if not spec.data or not spec.data.optional then
      table.insert(specs, spec)
    end
  end

  -- `vim.pack.add()` also throws if a previous install confirm was denied
  -- (plugins under `start` denied first, then the `opt` specs collected), so
  -- warn instead of aborting startup, but never hide a broken spec
  local ok, err = pcall(pack_add, specs, {
    load = function(args)
      M.build(args.spec, args.path)
      M.lazy_load(args.spec, args.path)
    end,
  })
  if not ok then
    vim.schedule(function()
      vim.notify('[pack] ' .. tostring(err), vim.log.levels.WARN)
    end)
  end
end

return M
