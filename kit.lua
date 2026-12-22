-- kit.lua — semua plugin Rex di satu file. Install ulang = copy file ini
-- + `require("kit")` di init.lua + 3 baris zsh di ~/.zshrc (lihat bawah).
--
-- Isi:
--   1. autosuggest — right-arrow terima saran history, alt+h pick command
--   2. ssh/sftp   — ctrl+alt+s / ctrl+alt+f picker host dari
--                   ~/.ssh/config, session per host (ssh & sftp numpang),
--                   window idempotent per jenis koneksi
--   3. snippets   — ctrl+alt+p paste snippet (snippets.lua) ke pane,
--                   lokal/ssh sama; {var} = placeholder ditanya sekali
--
-- Zshrc companion (buat preview abu-abu + live history):
--   source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh
--   ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=8'
--   setopt INC_APPEND_HISTORY SHARE_HISTORY
--
-- CATATAN API (hasil riset, jangan dilupa):
--   - Lua 5.1: io.read butuh "*a", gak ada utf8 lib
--   - rex.call: args method HARUS nested di `args = { ... }` — flat form
--     diam-diam no-op (write) walau format/process kehiba flat
--   - rex.ui.pick HARUS dipanggil langsung, JANGAN dibungkus pcall —
--     pcall bikin UI gak render. Cancel balik (nil, "cancelled", nil)
--   - rex.block() gak ada; pakai rex.call(method, {session_id=..., block_id=..., args={...}})

local M = {}

-- ============================================================ autosuggest
--
-- right-arrow: kalau terminal fokus jalanin zsh di foreground dan baris
-- input sekarang prefix dari entry ~/.zsh_history, ketik sisanya. Selain
-- itu key lolos normal — cursor move & TUI (vim, fzf, ...) aman.
--
-- alt+h: pick command dari history, ketik ke pane.
--
-- Gak ada preview abu-abu level terminal (gak bisa gambar di dalam line
-- shell) dan gak ada posisi cursor (server ignore extra_cursor), jadi
-- right-arrow mid-line nyisipin suffix di cursor kalau match. Pair dgn
-- plugin zsh di ~/.zshrc buat preview.

local HISTORY_FILE = os.getenv("HOME") .. "/.zsh_history"
local SHELL_NAMES = { "zsh", "ssh" } -- zsh = lokal; ssh = remote, saran dari history lokal
local MAX_ENTRIES = 5000        -- entry history di memori
local PICK_ITEMS = 200          -- entry di picker alt+h

-- Karakter yang bisa nutup prompt; command mulai setelah yang pertama di
-- baris cursor. Sesuaikan prompt lu (starship, oh-my-zsh, ...).
local PROMPT_CHARS = { "❯", "➜", "$", "%", "#", "»", "›" }

local history = nil             -- commands, oldest first
local history_size = nil        -- byte size yg tercakup cache
local history_offset = 0        -- bytes yang udah diparse

local function parse_lines(text, out)
  for line in (text .. "\n"):gmatch("(.-)\n") do
    local cmd = line:match("^: %d+:%d+;(.*)$") or line
    if cmd ~= "" then
      out[#out + 1] = cmd
    end
  end
end

local function trim_history(cmds)
  while #cmds > MAX_ENTRIES do
    table.remove(cmds, 1)
  end
end

local function load_history()
  local file = io.open(HISTORY_FILE, "r")
  if not file then return nil end
  local size = file:seek("end")
  if history and size == history_size then
    file:close()
    return history
  end
  if history and size > history_size then
    file:seek("set", history_offset)
    local chunk = file:read("*a") or ""
    history_offset = history_offset + #chunk
    parse_lines(chunk, history)
  else
    history = {}
    history_offset = 0
    file:seek("set")
    local all = file:read("*a") or ""
    history_offset = #all
    parse_lines(all, history)
  end
  trim_history(history)
  history_size = size
  file:close()
  return history
end

local SNIPPETS_FILE = os.getenv("HOME") .. "/.config/rex/snippets.lua"

local function load_snippets()
  local ok, snips = pcall(dofile, SNIPPETS_FILE)
  if ok and type(snips) == "table" then return snips end
  return {}
end

-- Newest-first yang aman diketik (gak ada newline/CR yang bakal eksekusi).
-- Snippet tanpa placeholder diurutin duluan — deterministic, buat command
-- yang diketik ulang terus (systemctl, cscli, dsb.); history menyusul.
local function suggestible()
  local out = {}
  for _, s in ipairs(load_snippets()) do
    if s.cmd and not s.cmd:match("{%w+}") and not s.cmd:find("[\r\n]") then
      out[#out + 1] = s.cmd
    end
  end
  local cmds = load_history() or {}
  for i = #cmds, 1, -1 do
    local cmd = cmds[i]
    if not cmd:find("[\r\n]") then
      out[#out + 1] = cmd
    end
  end
  return out
end

-- Pecah baris prompt jadi command yang diketik: semua setelah karakter
-- penutup prompt pertama, left-trim. Fallback: satu baris penuh.
local function typed_part(row)
  for _, ch in ipairs(PROMPT_CHARS) do
    local p = row:find(ch, 1, true)
    if p then
      return (row:sub(p + #ch):gsub("^%s+", ""))
    end
  end
  return row
end

local function current_line(sid, bid)
  local ok, f = pcall(rex.call, "com.superlogical.terminal.format", { session_id = sid, block_id = bid, args = { trim = true } })
  if not ok or not f then return nil end
  -- baris non-kosong terakhir di layar = baris input shell
  local row = ""
  for line in (f.content .. "\n"):gmatch("(.-)\n") do
    if line:match("%S") then row = line end
  end
  return row
end

local function is_suggest_target(sid, bid)
  local ok, proc = pcall(rex.call, "com.superlogical.terminal.process", { session_id = sid, block_id = bid, args = {} })
  if not ok or not proc or not proc.foreground then return false end
  for _, name in ipairs(SHELL_NAMES) do
    if proc.foreground.name == name then return true end
  end
  return false
end

-- True kalau TUI fullscreen aktif (vim/fzf/less/htop): application cursor
-- keys (DECCKM) atau 1049 diset. Gagal baca = anggap TUI (aman).
local function is_tui(sid, bid)
  local ok, r = pcall(rex.call, "com.superlogical.terminal.modes", { session_id = sid, block_id = bid, args = {} })
  if not ok or not r or not r.modes then return true end
  for _, m in ipairs(r.modes) do
    if m.set and (m.name == "cursor_keys" or m.name == "alt_screen_save_cursor_clear_enter") then
      return true
    end
  end
  return false
end

local function accept_suffix(ctx)
  if not ctx.block_id then return false end
  local sid, bid = ctx.session_id, ctx.block_id
  if not is_suggest_target(sid, bid) then return false end
  if is_tui(sid, bid) then return false end

  local ok_line, row = pcall(current_line, sid, bid)
  if not ok_line or not row then return false end

  local typed = typed_part(row)
  if typed == "" or typed == row then return false end -- gak mirip prompt shell -> jangan sentuh (vim, fzf, dsb.)
  for _, cmd in ipairs(suggestible()) do
    if #cmd > #typed and cmd:sub(1, #typed) == typed then
      local suffix = cmd:sub(#typed + 1)
      return (rex.call("com.superlogical.terminal.write", { session_id = sid, block_id = bid, args = { data = suffix } }) ~= nil) or true
    end
    if cmd == typed then return false end -- match terbaru persis: gak ada yg ditambah
  end
  return false
end

rex.bind("right", function(ctx, ev)
  local ok, handled = pcall(accept_suffix, ctx)
  if ok and handled then return true end
  return false
end)

rex.action({
  name = "history_pick",
  title = "Pick command from history",
  run = function(ctx, args)
    local cmds = suggestible()
    local seen, items = {}, {}
    for _, cmd in ipairs(cmds) do
      if not seen[cmd] then
        seen[cmd] = true
        items[#items + 1] = { id = cmd, title = cmd }
        if #items >= PICK_ITEMS then break end
      end
    end
    if #items == 0 then return end
    local choice = rex.ui.pick({ title = "Command history", placeholder = "Filter", items = items })
    if type(choice) ~= "string" then return end
    if not ctx.block_id then return end
    if is_tui(ctx.session_id, ctx.block_id) then return end
    rex.call("com.superlogical.terminal.write", { session_id = ctx.session_id, block_id = ctx.block_id, args = { data = choice } })
  end,
})

rex.bind("alt+h", "history_pick")

-- ================================================================== ssh
--
-- "SSH: Connect…" — picker host dari ~/.ssh/config, ala git-wt.
-- Session per-host, tab idempotent: kalo udah konek, switch tab aja,
-- gak dobel. Koneksi = `ssh <host>` polos (config lu yang urus
-- key/port/jump). Trigger: ctrl+alt+s / palette "SSH: Connect Host…" /
-- rex do kit.open_ssh_tab("host").

local SHELL_FLAVOR = "com.superlogical.terminal.shell"
local SSH_CONFIG = os.getenv("HOME") .. "/.ssh/config"

-- Parse ~/.ssh/config: blok Host polos (skip pattern * ? !), ambil
-- hostname/user/port buat subtitle.
function M.list_hosts()
  local hosts, cur = {}, nil
  local f = io.open(SSH_CONFIG, "r")
  if not f then return hosts end
  for line in f:lines() do
    local key, rest = line:match("^%s*[Hh]ost%s+(.+)%s*$")
    if key then
      for pat in key:gmatch("%S+") do
        if not pat:match("[*?!]") then
          cur = { host = pat }
          hosts[#hosts + 1] = cur
        end
      end
    else
      local k, v = line:match("^%s*(%S+)%s+(.+)%s*$")
      if cur and k and v and not k:match("^#") then
        local kl = k:lower()
        if kl == "hostname" then cur.hostname = v
        elseif kl == "user" then cur.user = v
        elseif kl == "port" then cur.port = v end
      end
    end
  end
  f:close()
  return hosts
end

local function host_layout(host, cmd)
  return rex.layout.block{ flavor = SHELL_FLAVOR,
    options = { command = { cmd, host }, cwd = os.getenv("HOME") } }
end

local function find_session(label)
  local ok, r = pcall(rex.call, "session.list", {})
  if not (ok and type(r) == "table") then return nil end
  for _, s in ipairs(r.sessions or {}) do
    if s.label == label then return s end
  end
  return nil
end

local function find_window(session, label)
  local ok, r = pcall(rex.call, "session.attach", { session_id = session.session_id })
  if not (ok and type(r) == "table" and r.view) then return nil end
  for _, w in ipairs(r.view.windows or {}) do
    if w.label == label then return w end
  end
  return nil
end

-- Session per-host (ssh & sftp numpang session yang sama), window per
-- jenis koneksi. Return {session_id, window_id}, bikin yang belum ada.
function M.open_host_tab(host, cmd)
  local session = find_session(host)
  local win_label = cmd == "ssh" and host or cmd
  local layout = host_layout(host, cmd)
  if not session then
    local created = rex.call("session.create", {
      label = host,
      initial_windows = { { window_label = win_label, layout = layout } },
    })
    return { session_id = created.session_id,
      window_id = created.initial_windows[1].window_id }
  end
  local window = find_window(session, win_label)
  if not window then
    window = rex.call("session.new_window", {
      session_id = session.session_id,
      window_label = win_label,
      layout = layout,
    })
  end
  return { session_id = session.session_id, window_id = window.window_id }
end

local function focus(tab)
  pcall(rex.client.queue, "session.select",
    { session_id = tab.session_id, window_id = tab.window_id })
end

-- ============================================================ recents
local RECENTS_FILE = os.getenv("HOME") .. "/.config/rex/ssh_recents.txt"

local function read_lines(path)
  local out = {}
  local f = io.open(path, "r")
  if not f then return out end
  for line in f:lines() do
    if line:match("%S") then out[#out + 1] = line end
  end
  f:close()
  return out
end

-- Catat host: hapus duplikat lama, append (baris terakhir = terbaru), max 20.
function M.remember_host(host)
  local lines = read_lines(RECENTS_FILE)
  local keep = {}
  for _, h in ipairs(lines) do
    if h ~= host then keep[#keep + 1] = h end
  end
  keep[#keep + 1] = host
  while #keep > 20 do table.remove(keep, 1) end
  local f = assert(io.open(RECENTS_FILE, "w"))
  for _, h in ipairs(keep) do f:write(h .. "\n") end
  f:close()
end

-- Order host: recents (terbaru dulu) menyusul sisanya urut file.
local function order_hosts(hosts)
  local recents = read_lines(RECENTS_FILE)
  local by_host = {}
  for _, h in ipairs(hosts) do by_host[h.host] = h end
  local seen, out = {}, {}
  for i = #recents, 1, -1 do
    local h = by_host[recents[i]]
    if h and not seen[h.host] then
      seen[h.host] = true
      out[#out + 1] = h
    end
  end
  for _, h in ipairs(hosts) do
    if not seen[h.host] then out[#out + 1] = h end
  end
  return out
end

-- Tambah host baru: append block ke ~/.ssh/config. Refuse duplikat alias.
function M.add_ssh_host(alias, hostname, user, port)
  if not alias or not alias:match("%S") then return nil, "alias kosong" end
  if not hostname or not hostname:match("%S") then return nil, "hostname kosong" end
  local f = io.open(SSH_CONFIG, "r")
  local text = f and f:read("*a") or ""
  if f then f:close() end
  for pat in text:gmatch("[Hh]ost%s+([^%n#]+)") do
    for tok in pat:gmatch("%S+") do
      if tok == alias then return nil, "alias '" .. alias .. "' udah ada" end
    end
  end
  local block = "\nHost " .. alias .. "\n    HostName " .. hostname .. "\n"
  if user and user:match("%S") then block = block .. "    User " .. user .. "\n" end
  if port and port:match("%S") then block = block .. "    Port " .. port .. "\n" end
  local w = assert(io.open(SSH_CONFIG, "a"))
  w:write(block)
  w:close()
  return true
end

-- Flow tanya-tanya alias/hostname/user/port. nil = user batal.
local function add_host_flow()
  local alias = rex.ui.input{ title = "Host alias (nama di picker)",
    placeholder = "misal: prod-1" }
  if type(alias) ~= "string" or alias == "" then return nil end
  local hostname = rex.ui.input{ title = "HostName (IP / domain)", placeholder = alias }
  if type(hostname) ~= "string" or hostname == "" then hostname = alias end
  local user = rex.ui.input{ title = "User (opsional)",
    placeholder = os.getenv("USER") or "root" }
  if user == "" then user = nil end
  local port = rex.ui.input{ title = "Port (opsional)", placeholder = "22" }
  if port == "" then port = nil end
  local ok, why = M.add_ssh_host(alias, hostname, user, port)
  if not ok then error(why, 0) end
  return { host = alias, hostname = hostname, user = user, port = port }
end

-- Picker host bersama: pilih host, balik tabel host-nya. nil = dibatalkan.
-- Item pertama = "tambah host baru" → flow input → host table juga.
local function pick_host(title, opts)
  local hosts = M.list_hosts()
  hosts = order_hosts(hosts)
  local items = {}
  -- mode items (debug/sftp/logsearch) cuma di picker utama — di picker
  -- kedua (pilih TARGET) nyasar ke hh.host = nil = crash concat
  if not (opts and opts.no_specials) then
    items[#items + 1] = { id = "ssh:debug", title = "🐞 Debug server…",
      subtitle = "pilih kelompok: django/caddy/crowdsec/vitals",
      icon = "wrench" }
    items[#items + 1] = { id = "ssh:sftp", title = "SFTP: pilih host…",
      subtitle = "file manager (numpang session host yang sama)" }
    items[#items + 1] = { id = "ssh:logsearch", title = "🔍 Cari log (500/Traceback di jam tertentu)…",
      subtitle = "journalctl gunicorn+caddy, difilter pola + rentang jam" }
  end
  items[#items + 1] = { id = "ssh:new", title = "＋ Tambah host baru…",
    subtitle = "append ke ~/.ssh/config, langsung bisa dikonek", icon = "plus" }
  for i, h in ipairs(hosts) do
    local subtitle = (h.user and (h.user .. "@") or "") .. (h.hostname or h.host)
    if h.port then subtitle = subtitle .. ":" .. h.port end
    items[#items + 1] = { id = "ssh:" .. i, title = h.host,
      subtitle = subtitle, icon = "branch" }
  end

  -- panggilan langsung — lihat catatan API di atas
  local sel = rex.ui.pick{
    title = title,
    items = items,
    placeholder = "Filter host…",
  }
  if sel == nil then return nil end  -- dibatalkan
  if sel == "ssh:debug" then return { debug = true } end
  if sel == "ssh:sftp" then return { sftp = true } end
  if sel == "ssh:logsearch" then return { logsearch = true } end
  if sel == "ssh:new" then return add_host_flow() end

  local idx = tonumber(sel:match("^ssh:(%d+)$"))
  local h = idx and hosts[idx]
  if not h then error("pilihan gak dikenal: " .. tostring(sel), 0) end
  return h
end

-- Kelompok debug: pilih kategori, cuma window itu yang kebuka.
local DEBUG_GROUPS = {
  { id = "dbg:g:dj", title = "🐍 Django/Gunicorn",
    desc = "log gunicorn -f + status service",
    labels = { "dbg:gunicorn", "dbg:gunicorn-status" } },
  { id = "dbg:g:cd", title = "🌐 Caddy",
    desc = "log caddy -f + status service",
    labels = { "dbg:caddy", "dbg:caddy-status" } },
  { id = "dbg:g:cs", title = "🥊 Crowdsec",
    desc = "cscli decisions + metrics",
    labels = { "dbg:crowdsec" } },
  { id = "dbg:g:vt", title = "📊 Vitals",
    desc = "htop + uptime/mem/disk/port/OOM",
    labels = { "dbg:htop", "dbg:vitals" } },
  { id = "dbg:g:all", title = "🩺 Semua sekaligus",
    desc = "kelompok-kelompok di atas sekaligus" },
}

rex.action{
  name = "ssh_open",
  title = "SSH: Connect Host…",
  run = function(ctx, args)
    local h = pick_host("SSH: Connect")
    if not h then return end
    if h.debug then
      local hh = pick_host("Debug: pilih host", { no_specials = true })
      if not hh then return end
      local gitems = {}
      for _, g in ipairs(DEBUG_GROUPS) do
        gitems[#gitems + 1] = { id = g.id, title = g.title, subtitle = g.desc }
      end
      local gsel = rex.ui.pick{ title = "Debug: kelompok command",
        items = gitems, placeholder = "Filter…" }
      if type(gsel) ~= "string" then return end
      for _, g in ipairs(DEBUG_GROUPS) do
        if g.id == gsel then
          local labels = g.labels
          if not labels then  -- "semua"
            labels = {}
            for _, p2 in ipairs(DEBUG_PANES) do labels[#labels + 1] = p2.label end
          end
          M.debug_triage(hh.host, labels)
          break
        end
      end
      return
    end
    if h.logsearch then
      local hh = pick_host("Cari log: pilih host", { no_specials = true })
      if not hh then return end
      local pattern = rex.ui.input{ title = "Pola (kode dipisah spasi = OR; regex boleh)",
        placeholder = "500 400 403  -- atau: Traceback" }
      if type(pattern) ~= "string" or pattern == "" then return end
      pattern = (pattern:gsub("%s+", "|"))  -- "500 400 403" → "500|400|403"
      local since = rex.ui.input{ title = "Sejak (10:00 / 1 hour ago / 2026-12-19 13:00)",
        placeholder = "1 hour ago" }
      if type(since) ~= "string" or since == "" then since = "1 hour ago" end
      local until_ = rex.ui.input{ title = "Sampai (kosong = sekarang)",
        placeholder = "13:00" }
      if until_ == "" then until_ = nil end
      M.log_search(hh.host, pattern, since, until_)
      return
    end
    if h.sftp then
      local hh = pick_host("SFTP: pilih host", { no_specials = true })
      if hh then
        local tab = M.open_host_tab(hh.host, "sftp")
        focus(tab)
        M.remember_host(hh.host)
      end
      return
    end
    local tab = M.open_host_tab(h.host, "ssh")
    focus(tab)
    M.remember_host(h.host)
    return "connected: " .. h.host
  end,
}

rex.bind("ctrl+alt+l", "ssh_open")  -- ctrl+alt+s = bentrok dgn builtin rex

-- ================================================== project launcher
--
-- ctrl+alt+o — pick project (repo git di ~/Development, max depth 2),
-- buka window shell di dir project. Session per project, idempotent:
-- udah kebuka → switch aja. (rex.layout.horizontal ke silent-fail di
-- session.create/new_window, jadi v1 = satu pane per window.)
--
-- NOTE: label session/window pakai basename project → kena filter label
-- polos, jangan pakai titik.

local DEV_ROOT = os.getenv("HOME") .. "/Development"

local function list_projects()
  local out = {}
  -- io.popen gak ada di env Rex → pakai rex.exec (argv table, stdout/stderr/exit)
  local r = rex.exec{ "/usr/bin/find", DEV_ROOT, "-maxdepth", "3", "-name", ".git", "-type", "d" }
  for line in (r.stdout or ""):gmatch("[^\n]+") do
    local path = line:match("(.*)/%.git$")
    if path then out[#out + 1] = path end
  end
  table.sort(out)
  return out
end

local function open_project_window(path)
  local label = path:match("[^/]+$")
  local layout = rex.layout.block{ flavor = SHELL_FLAVOR,
    options = { command = { "zsh" }, cwd = path } }
  local session = find_session(label)
  if not session then
    local created = rex.call("session.create", {
      label = label,
      initial_windows = { { window_label = "dev", layout = layout } },
    })
    return { session_id = created.session_id,
      window_id = created.initial_windows[1].window_id }
  end
  local window = find_window(session, "dev")
  if not window then
    window = rex.call("session.new_window", {
      session_id = session.session_id,
      window_label = "dev",
      layout = layout,
    })
  end
  return { session_id = session.session_id, window_id = window.window_id }
end

rex.action{
  name = "project_open",
  title = "Open project…",
  run = function(ctx, args)
    local projects = list_projects()
    if #projects == 0 then
      error("Gak ada repo git di " .. DEV_ROOT, 0)
    end
    local items = {}
    for i, path in ipairs(projects) do
      items[#items + 1] = { id = "prj:" .. i, title = path:match("[^/]+$"),
        subtitle = path, icon = "branch" }
    end
    local sel = rex.ui.pick{ title = "Open project", items = items,
      placeholder = "Filter project…" }
    if sel == nil then return end
    local idx = tonumber(sel:match("^prj:(%d+)$"))
    local path = idx and projects[idx]
    if not path then error("pilihan gak dikenal: " .. tostring(sel), 0) end
    local tab = open_project_window(path)
    focus(tab)
    return "buka: " .. path
  end,
}

rex.bind("ctrl+alt+o", "project_open")

-- ================================================== debug triage
--
-- ctrl+alt+x — checklist server down: pick host → 4 window pembantu di
-- session host itu: htop, journalctl gunicorn -f, journalctl caddy -f,
-- systemctl status. Tiap window = pane ssh + command diagnostic ke-tik
-- + Enter (semua read-only). Window debug yang udah ada di-skip.
--
-- NOTE: command di-tik 2 detik abis window dibuat; kalau ssh lebih
-- lambat dari itu, teks bisa ilang → tutup window dbg-*-nya, jalanin
-- action ini lagi.

local DEBUG_PANES = {
  { label = "dbg:htop", cmdline = "htop" },
  { label = "dbg:gunicorn", cmdline = "sudo journalctl -u gunicorn -n 50 -f" },
  { label = "dbg:gunicorn-status", cmdline = "systemctl status gunicorn --no-pager" },
  { label = "dbg:caddy", cmdline = "sudo journalctl -u caddy -n 50 -f" },
  { label = "dbg:caddy-status", cmdline = "systemctl status caddy --no-pager" },
  { label = "dbg:vitals",
    cmdline = "uptime; echo; free -h; echo; df -h / | tail -1; echo; "
      .. "sudo ss -tlnp | grep -E ':80 |:443 |gunicorn|caddy'; echo; "
      .. "sudo dmesg -T | grep -iE 'oom|killed process' | tail -8" },
  { label = "dbg:crowdsec",
    cmdline = "sudo cscli decisions list; echo; sudo cscli metrics | head -20" },
}

-- rex.sleep gak callable di env config → tidur beneran via exec.
local function sleep(sec)
  rex.exec{ "/bin/sleep", tostring(sec) }
end

-- 🔍 Cari log: journalctl gunicorn+caddy dalam rentang jam, difilter pola.
-- Window log:search lama ditutup dulu biar pencarian baru gak nyampur.
function M.log_search(host, pattern, since, until_)
  M.open_host_tab(host, "ssh")
  local session = find_session(host)
  if not session then error("session " .. host .. " gak ketemu", 0) end
  local old = find_window(session, "log:search")
  if old then
    rex.call("session.close_window", { session_id = session.session_id,
      window_id = old.window_id })
  end
  rex.call("session.new_window", { session_id = session.session_id,
    window_label = "log:search", layout = host_layout(host, "ssh") })
  sleep(2)
  local until_part = ""
  if until_ and until_:match("%S") then
    until_part = "--until " .. string.format("%q", until_)
  end
  local cmdline = string.format(
    -- -r (terbaru dulu) + head = berhenti cepat (SIGPIPE), gak telan
    -- seluruh rentang kayak tail
    "sudo journalctl -u gunicorn -u caddy -r --since %q %s --no-pager "
      .. "| grep -iE %q | head -100",
    since, until_part, pattern)
  if pattern:match("^%d+%.%d+%.%d+%.%d+$") then
    -- IP → sekalian cek crowdsec, IP sering "down" karena ke-ban
    cmdline = cmdline .. string.format(
      "; echo; echo '--- crowdsec (decisions utk IP ini) ---'; "
        .. "sudo cscli decisions list --ip %s", pattern)
  end
  local w = find_window(session, "log:search")
  local layer = w and w.layers and w.layers[1]
  local bid = layer and layer.blocks and layer.blocks[1]
    and layer.blocks[1].block_id
  if not bid then error("window log:search gak ketemu", 0) end
  rex.call("com.superlogical.terminal.write", { session_id = session.session_id,
    block_id = bid, args = { data = cmdline .. "\n" } })
  focus({ session_id = session.session_id, window_id = w.window_id })
  return "log search: " .. pattern .. " di " .. host .. " sejak " .. since
end

-- labels = list window label yang mau dibuka (subset DEBUG_PANES).
-- Cuma window BARU yang diketik command — window lama gak di-retype
-- biar journalctl -f gak dobel.
function M.debug_triage(host, labels)
  M.open_host_tab(host, "ssh")  -- pastikan session host-nya ada dulu
  local session = find_session(host)
  if not session then error("session " .. host .. " gak ketemu", 0) end
  local created, new_labels = 0, {}
  local wanted = {}
  for _, l in ipairs(labels) do wanted[l] = true end
  for _, spec in ipairs(DEBUG_PANES) do
    if wanted[spec.label] and not find_window(session, spec.label) then
      rex.call("session.new_window", { session_id = session.session_id,
        window_label = spec.label, layout = host_layout(host, "ssh") })
      created = created + 1
      new_labels[spec.label] = true
    end
  end
  if created > 0 then sleep(2) end  -- kasih ssh kesempatan konek sebelum ngetik
  local typed = 0
  for _, spec in ipairs(DEBUG_PANES) do
    if new_labels[spec.label] then
      local w = find_window(session, spec.label)
      local layer = w and w.layers and w.layers[1]
      local bid = layer and layer.blocks and layer.blocks[1]
        and layer.blocks[1].block_id
      if bid then
        rex.call("com.superlogical.terminal.write", { session_id = session.session_id,
          block_id = bid, args = { data = spec.cmdline .. "\n" } })
        typed = typed + 1
      end
    end
  end
  local fw = find_window(session, labels[1])
  if fw then focus({ session_id = session.session_id, window_id = fw.window_id }) end
  if created == 0 then
    return "window debug " .. host .. " udah kebuka semua"
  end
  return "triage " .. host .. ": " .. typed .. " window baru"
end

-- ============================================================= snippets
--
-- ctrl+alt+p — picker snippet (snippets.lua, dibaca ulang tiap dibuka),
-- diketik ke pane fokus. Jalan di pane lokal & ssh (cuma nulis bytes ke
-- pty, gak peduli shell-nya apa). {var} = placeholder: ditanya sekali
-- via ui.input, disuntik ke semua tempat.

-- Tanya nilai tiap {var} sekali, suntik ke semua kemunculan. nil = batal.
local function fill_placeholders(cmd)
  local vars = {}
  for v in cmd:gmatch("{(%w+)}") do vars[v] = true end
  for v in pairs(vars) do
    local val = rex.ui.input{ title = v, placeholder = v }
    if type(val) ~= "string" or val == "" then return nil end
    cmd = cmd:gsub("{" .. v .. "}", val:gsub("%%", "%%%%"))
  end
  return cmd
end

rex.action{
  name = "snippet_pick",
  title = "Paste snippet…",
  run = function(ctx, args)
    local snips = load_snippets()
    if #snips == 0 then error("Gak ada snippet di " .. SNIPPETS_FILE, 0) end
    local items = {}
    for i, s in ipairs(snips) do
      items[#items + 1] = { id = "snp:" .. i, title = s.title or s.cmd,
        subtitle = s.cmd, icon = "branch" }
    end
    local sel = rex.ui.pick{ title = "Snippet", items = items,
      placeholder = "Filter snippet…" }
    if sel == nil then return end
    local idx = tonumber(sel:match("^snp:(%d+)$"))
    local s = idx and snips[idx]
    if not s then error("pilihan gak dikenal: " .. tostring(sel), 0) end

    local cmd = s.cmd
    if cmd:match("{%w+}") then
      cmd = fill_placeholders(cmd)
      if not cmd then return end
    end
    if not ctx.block_id then return end
    if is_tui(ctx.session_id, ctx.block_id) then return end
    rex.call("com.superlogical.terminal.write", { session_id = ctx.session_id,
      block_id = ctx.block_id, args = { data = cmd } })
    return "pasted: " .. (s.title or cmd)
  end,
}

rex.bind("ctrl+alt+p", "snippet_pick")

-- ctrl+alt+n — simpan command terakhir dari history jadi snippet baru.
function M.save_snippet(title, cmd)
  local f = io.open(SNIPPETS_FILE, "r")
  if not f then return nil, "gak bisa baca " .. SNIPPETS_FILE end
  local text = f:read("*a")
  f:close()
  if text:find(cmd, 1, true) then return nil, "duplikat, skip" end
  local i = text:match("()%s*\n}%s*$")          -- posisi newline sebelum penutup
  if not i then return nil, "format file aneh" end
  local entry = string.format("  { title = %q, cmd = %q },\n", title, cmd)
  local out = text:sub(1, i) .. entry .. text:sub(i + 1)
  local w = assert(io.open(SNIPPETS_FILE, "w"))
  w:write(out)
  w:close()
  return true
end

rex.action{
  name = "snippet_save",
  title = "Save last command as snippet",
  run = function(ctx, args)
    local last = suggestible()[1]
    if not last then return end
    local title = rex.ui.input{ title = "Judul snippet", placeholder = last }
    if type(title) ~= "string" or title == "" then return end
    local ok, why = M.save_snippet(title, last)
    if not ok then error(why, 0) end
    return "snippet tersimpan: " .. title
  end,
}

rex.bind("ctrl+alt+n", "snippet_save")

return M
