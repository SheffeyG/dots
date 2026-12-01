local opt = vim.opt
local o = vim.o
local g = vim.g

-- Custom global flags
g.is_tmux = os.getenv("TMUX") ~= nil
g.is_win = vim.fn.has("win32") == 1 or vim.fn.has("win64") == 1
g.is_wsl = os.getenv("WSL_DISTRO_NAME") ~= nil or os.getenv("WSL_INTEROP") ~= nil
g.is_ssh = os.getenv("SSH_CONNECTION") ~= nil or os.getenv("SSH_CLIENT") ~= nil
g.is_wide = vim.api.nvim_win_get_width(0) > 120

g.mapleader = " "

o.mouse = "a"
o.clipboard = "unnamedplus"
o.laststatus = 3
o.showtabline = 0
o.colorcolumn = ""
o.signcolumn = "yes"
o.scrolloff = 3
o.sidescrolloff = 3
o.statusline = " %t %m %r %h%w %= %l:%c %p%% "

o.wrap = false
o.undofile = true
o.ignorecase = true
o.smartcase = true
o.cursorline = true
o.splitbelow = true
o.splitright = true

o.updatetime = 300
o.timeoutlen = 500
o.ttimeoutlen = 10

o.expandtab = true
o.shiftwidth = 4
o.smartindent = true
o.tabstop = 4
o.softtabstop = 4

o.number = true
o.numberwidth = 2
o.relativenumber = false

o.foldenable = true
o.foldlevel = 99
o.foldmethod = "expr"
o.foldexpr = "v:lua.vim.treesitter.foldexpr()"
o.foldtext = ""
o.foldcolumn = "0"

o.list = true
o.ruler = false
o.showmode = false

opt.viewoptions = { "folds", "cursor" }
opt.listchars:append({ tab = "░░" })
opt.fillchars:append({ eob = " ", fold = " ", diff = "╱" })
-- Disable some message
opt.shortmess:append({ W = true, I = true, c = true, C = true })
-- Allow cursor across line boundaries
opt.whichwrap:append("<>[]hl")
-- Set vertical diffview
opt.diffopt:append("vertical")

-- Disable other providers
g.loaded_node_provider = 0
g.loaded_python3_provider = 0
g.loaded_perl_provider = 0
g.loaded_ruby_provider = 0

-- Clipboard providers
-- Copy always goes out as OSC 52: supported by Ghostty, Windows Terminal and tmux
-- (set-clipboard on), spawns no process (wl-copy 2.2.1 hangs on this session), and
-- works over ssh.
-- Paste uses a local tool when one exists, because OSC 52 paste ("+p) requires the
-- terminal to answer the query, which Windows Terminal and tmux do not.
local osc52 = require("vim.ui.clipboard.osc52")

local paste
if g.is_wsl then
    paste = { "powershell.exe", "-NoLogo", "-NoProfile", "-Command", "Get-Clipboard" }
elseif vim.env.WAYLAND_DISPLAY and vim.fn.executable("wl-paste") == 1 then
    paste = { "wl-paste", "--no-newline" }
elseif vim.env.DISPLAY and vim.fn.executable("xclip") == 1 then
    paste = { "xclip", "-o", "-selection", "clipboard" }
end

if paste then
    g.clipboard = {
        name = "osc52-copy+local-paste",
        copy = { ["+"] = osc52.copy("+"), ["*"] = osc52.copy("*") },
        paste = { ["+"] = paste, ["*"] = paste },
    }
else
    g.clipboard = "osc52"
end
