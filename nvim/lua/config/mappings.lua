local keymap = vim.keymap.set

-- Disable some useless action
keymap("", "<C-a>", "<Nop>", { unique = true, desc = "which_key_ignore" })
keymap("", "<C-x>", "<Nop>", { unique = true, desc = "which_key_ignore" })

-- Shortcuts
keymap("i", "jk", "<Esc>", { desc = "Esc Alias" })
keymap("n", "U", "<C-r>", { desc = "Redo Alias" })
keymap("n", "<C-a>", "<CMD>keepjumps normal! ggVG<CR>", { desc = "Select All" })

-- Comment
keymap("n", "<leader>/", "gcc", { remap = true, desc = "Toggle comment" })
keymap("x", "<leader>/", "gc", { remap = true, desc = "Toggle comment" })

-- Move cursor
keymap("i", "<C-h>", "<Left>", { desc = "Cusor go Left" })
keymap("i", "<C-j>", "<Down>", { desc = "Cusor go Down" })
keymap("i", "<C-k>", "<Up>", { desc = "Cusor go Up" })
keymap("i", "<C-l>", "<Right>", { desc = "Cusor go Right" })

keymap({ "n", "x", "o" }, "H", "^", { desc = "Home" })
keymap({ "n", "x", "o" }, "L", "$", { desc = "End" })

-- Move lines
keymap("n", "<A-j>", "<CMD>m .+1<CR>==", { desc = "Line go Down" })
keymap("n", "<A-k>", "<CMD>m .-2<CR>==", { desc = "Line go Up" })

keymap("x", "<A-j>", ":m '>+1<CR>gv=gv", { silent = true, desc = "Line go Down" })
keymap("x", "<A-k>", ":m '<-2<CR>gv=gv", { silent = true, desc = "Line go Up" })

keymap("n", "<A-h>", "v<", { desc = "Line go Left" })
keymap("n", "<A-l>", "v>", { desc = "Line go Right" })

keymap("x", "<A-h>", "<gv", { desc = "Line go Left" })
keymap("x", "<A-l>", ">gv", { desc = "Line go Right" })

-- Move buffers
keymap("n", "<C-h>", "<C-w>h", { desc = "Window go Left" })
keymap("n", "<C-j>", "<C-w>j", { desc = "Window go Down" })
keymap("n", "<C-k>", "<C-w>k", { desc = "Window go Up" })
keymap("n", "<C-l>", "<C-w>l", { desc = "Window go Right" })

keymap("t", "<C-h>", "<C-\\><C-N><C-w>h", { desc = "which_key_ignore" })
keymap("t", "<C-j>", "<C-\\><C-N><C-w>j", { desc = "which_key_ignore" })
keymap("t", "<C-k>", "<C-\\><C-N><C-w>k", { desc = "which_key_ignore" })
keymap("t", "<C-l>", "<C-\\><C-N><C-w>l", { desc = "which_key_ignore" })

keymap("t", "<C-x>", "<C-\\><C-N>", { desc = "Escape terminal mode" })

-- Marks
keymap("n", "dm", ":delmarks ", { desc = "Delete Marks" })

-- Multicursor
local multicursor_ns = vim.api.nvim_create_namespace("nvim.multicursor")
keymap("n", "<C-M-j>", "1Qj1q=", { desc = "Add cursor below" })
keymap("n", "<C-M-k>", "1Qk1q=", { desc = "Add cursor above" })
keymap("n", "<Esc>", function()
    vim.cmd.nohlsearch()
    vim.api.nvim_buf_clear_namespace(0, multicursor_ns, 0, -1)
end, { desc = "Clear search highlights and multicursors" })
keymap("n", "=", function()
    local api = vim.api
    local primary = api.nvim_win_get_cursor(0)
    local primary_row = primary[1] - 1
    local columns = { [primary_row] = primary[2] }
    -- Keep only one cursor per line, preferring the primary cursor.
    for _, mark in ipairs(api.nvim_buf_get_extmarks(0, multicursor_ns, 0, -1, {})) do
        columns[mark[2]] = columns[mark[2]] or mark[3]
    end

    local widths, target = {}, 0
    for row, col in pairs(columns) do
        local line = api.nvim_buf_get_lines(0, row, row + 1, true)[1]
        widths[row] = vim.fn.strdisplaywidth(line:sub(1, col))
        target = math.max(target, widths[row])
    end

    local changed = false
    for row, col in pairs(columns) do
        local pad = target - widths[row]
        if pad > 0 then
            if changed then vim.cmd.undojoin() end
            api.nvim_buf_set_text(0, row, col, row, col, { string.rep(" ", pad) })
            if row == primary_row then api.nvim_win_set_cursor(0, { row + 1, col + pad }) end
            changed = true
        end
    end
end, { desc = "Align multicursors" })
