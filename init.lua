-- rex-links: open web links in a floating pane inside Rex.
--
-- Binds ⌘⇧B to an action that opens a URL in a floating pane: the link you just clicked
-- (left in a file by the Rex Links app, which presses ⌘⇧B), else the clipboard's, else one
-- you type. With the pane already open and no new link, ⌘⇧B closes it.
--
--   require("rex-links").setup{}

local M = {}

local defaults = {
  label = "rex-links",            -- label of the floating pane
  bounds = { 0.15, 0.05, 0.7, 0.9 }, -- x, y, width, height, as fractions of the tab
  -- Command that shows the page in the pane. Default: terminal-browser (brew install terminal-browser).
  command = function(url) return { "/opt/homebrew/bin/terminal-browser", "open", url } end,
}

-- Attach to the session only if the app isn't attached already.
local function with_session(sid, fn)
  local ok_view, view = pcall(rex.call, "session.view", { session_id = sid })
  if ok_view and view then return fn(view) end
  local attached, err = rex.call("session.attach", { session_id = sid })
  if not attached then error("rex-links: couldn't attach to the session: " .. tostring(err)) end
  local ok, result = pcall(fn, attached.view)
  rex.call("session.detach", { session_id = sid })
  if not ok then error(result) end
  return result
end

local function window_of(view, block_id)
  for _, w in ipairs(view and view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then return w end
      end
    end
  end
end

local function find_block(window, label)
  for _, layer in ipairs(window and window.layers or {}) do
    for _, b in ipairs(layer.blocks or {}) do
      if b.label == label then return b.block_id end
    end
  end
end

-- The app presses ⌘⇧B, so the action and its key are fixed.
local ACTION = "rex_links_open"
local KEY = "cmd+shift+b"

-- URL left by the app for a clicked link; good for 10 seconds and read once.
local PENDING = os.getenv("HOME") .. "/Library/Caches/rex-links/pending-url"

local function clicked_url()
  local st = rex.exec({ "/usr/bin/stat", "-f", "%m", PENDING }, { timeout = 2 })
  local mtime = st and st.ok and tonumber(st.stdout)
  if not mtime then return end
  local r = rex.exec({ "/bin/cat", PENDING }, { timeout = 2 })
  rex.exec({ "/bin/rm", "-f", PENDING }, { timeout = 2 })
  if os.time() - mtime > 10 then return end
  local text = r and r.stdout and r.stdout:match("^%s*(.-)%s*$") or ""
  if text:match("^https?://%S+$") then return text end
end

local function url_from_clipboard()
  local r = rex.exec({ "pbpaste" }, { timeout = 2 })
  local text = r and r.stdout and r.stdout:match("^%s*(.-)%s*$") or ""
  if text:match("^https?://%S+$") then return text end
end

function M.setup(opts)
  local o = {}
  for k, v in pairs(defaults) do o[k] = v end
  for k, v in pairs(opts or {}) do o[k] = v end

  rex.action{
    name = ACTION,
    title = "Open Link in Rex",
    description = "Opens a URL in a floating pane: the clicked link, or the clipboard's. Closes the pane when it's already open and no URL is given.",
    category = "Links",
    keywords = "browser web url link popup floating",
    args = { url = "string?" },
    run = function(ctx, args)
      if not ctx.session_id or not ctx.block_id then return end
      local given = clicked_url() or (args and args.url)
      with_session(ctx.session_id, function(view)
        local window = window_of(view, ctx.block_id)
        local existing = find_block(window, o.label)
        if existing then
          rex.call("block.close", { session_id = ctx.session_id, block_id = existing })
          if not given then return end -- the key closes; a new link replaces the page
        end
        local url = given or url_from_clipboard()
        if not url then
          url = rex.ui.input({ title = "Open URL" })
          if not url or url == "" then return end
          if not url:match("^%a[%w+.-]*://") then url = "https://" .. url end
        end
        local r, err = rex.call("session.new_layer", {
          session_id = ctx.session_id,
          window_id = window and window.window_id,
          bounds = o.bounds,
          focus = true,
          layout = { block = {
            flavor = "com.superlogical.terminal.shell",
            label = o.label,
            options = { command = o.command(url), shell = "none" },
          } },
        })
        if not r then error("rex-links: couldn't open the floating pane: " .. tostring(err)) end
      end)
    end,
  }

  rex.bind(KEY, ACTION)
end

return M
