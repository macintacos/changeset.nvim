local highlights = require("changeset.highlights")
local present = require("support.present")
local window = require("changeset.window")

---What the band says is the sidebar's business; these tests only need one to pass on.
---@type changeset.Band
local BAND = { icon = "󰢱", icon_hl = "MiniIconsAzure", path = "src/session.ts" }

---A `usable` predicate that accepts only the listed windows.
---@param ok integer[]
---@return fun(win: integer): boolean
local function only(ok)
  return function(win)
    return vim.tbl_contains(ok, win)
  end
end

---The edge of the editor `win` runs the whole length of, if any.
---@param win integer
---@return "bottom"|"right"|nil
local function edge(win)
  local layout = vim.fn.winlayout()
  local siblings = present(layout[2])
  local last = present(siblings[#siblings])
  if last[1] ~= "leaf" or last[2] ~= win then
    return nil
  end
  return ({ col = "bottom", row = "right" })[layout[1]]
end

describe("changeset.window", function()
  describe("_clamp", function()
    it("keeps a line that is already inside the buffer", function()
      assert.equal(12, window._clamp(12, 40))
    end)

    it("pulls a line past the end back to the last one", function()
      assert.equal(40, window._clamp(88, 40))
    end)

    it("never lands on line zero when the buffer reports no lines", function()
      assert.equal(1, window._clamp(1, 0))
    end)

    it("never lands on line zero for a deletion hunk reported at the top of a file", function()
      assert.equal(1, window._clamp(0, 40))
    end)
  end)

  describe("_centred", function()
    it("puts the text on the middle row, padded to the middle column", function()
      local lines, row = window._centred("gone", 10, 5)

      assert.equal(2, row)
      assert.equal("   gone", lines[row + 1])
    end)

    it("does not pad text wider than the window", function()
      local lines, row = window._centred("a long message", 4, 1)

      assert.equal("a long message", lines[row + 1])
    end)
  end)

  describe("_candidates", function()
    it("offers the window with focus first, then the one focused before it", function()
      assert.same({ 7, 9, 3 }, window._candidates({ 7, 9 }, { 3, 7, 9 }))
    end)

    it("leaves out a previous window that is no longer there", function()
      assert.same({ 7, 3, 9 }, window._candidates({ 7, 0 }, { 3, 7, 9 }))
    end)
  end)

  describe("_pick_target", function()
    it("takes the first window that can hold a file", function()
      assert.equal(7, window._pick_target({ 7, 3 }, only({ 7, 3 })))
    end)

    it("skips candidates holding a special buffer", function()
      assert.equal(9, window._pick_target({ 7, 3, 9 }, only({ 9 })))
    end)

    it("asks for a new split when no window can hold a preview", function()
      assert.is_nil(window._pick_target({ 3, 9 }, only({})))
    end)
  end)

  describe("reveal_cursor", function()
    local buf ---@type integer
    local win ---@type integer

    before_each(function()
      buf = vim.api.nvim_create_buf(false, true)
      local lines = {}
      for i = 1, 200 do
        lines[i] = "line " .. i
      end
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
      win = vim.api.nvim_open_win(buf, true, { relative = "editor", row = 0, col = 0, width = 40, height = 20 })
      vim.wo[win].scrolloff = 0
      vim.wo[win].foldmethod = "manual"
    end)

    after_each(function()
      vim.api.nvim_win_close(win, true)
      vim.api.nvim_buf_delete(buf, { force = true })
    end)

    ---Reveal line `lnum` of the 20-line window.
    ---@param lnum integer
    ---@return integer[] view The window's top line and the cursor's screen row.
    local function reveal(lnum)
      vim.api.nvim_win_set_cursor(win, { lnum, 0 })
      window.reveal_cursor()
      return { vim.fn.line("w0"), vim.fn.winline() }
    end

    it("puts the cursor line 30% down the window", function()
      assert.same({ 95, 6 }, reveal(100))
    end)

    it("counts a closed fold above the cursor as one screen line", function()
      vim.cmd("90,98fold")

      assert.same({ 87, 6 }, reveal(100))
    end)

    it("keeps 'scrolloff' lines above the cursor when 30% is fewer", function()
      vim.wo[win].scrolloff = 8

      assert.same({ 92, 9 }, reveal(100))
    end)

    it("stops at the top of the buffer", function()
      assert.same({ 1, 3 }, reveal(3))
    end)

    it("scrolls without feeding keys, which on_key listeners would take for typing", function()
      local ns = vim.api.nvim_create_namespace("windows_spec")
      local keys = {}
      vim.on_key(function(key)
        table.insert(keys, key)
      end, ns)

      reveal(100)
      vim.on_key(nil, ns)

      assert.same({}, keys)
    end)
  end)

  describe("open", function()
    local columns

    before_each(function()
      columns = vim.o.columns
      vim.o.columns = 200
      vim.cmd("only")
    end)

    after_each(function()
      window.close()
      vim.cmd("only")
      vim.o.columns = columns
      require("changeset.config").setup()
    end)

    ---Widths of every window the sidebar does not occupy.
    ---@return integer[]
    local function others()
      local out = {}
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if win ~= window.win() then
          out[#out + 1] = vim.api.nvim_win_get_width(win)
        end
      end
      table.sort(out)
      return out
    end

    it("leaves the other windows even", function()
      vim.cmd("vsplit")
      vim.cmd("vsplit")

      window.open(vim.api.nvim_create_buf(false, true))

      local widths = others()
      assert.equal(3, #widths)
      assert.is_true(present(widths[3]) - present(widths[1]) <= 1)
    end)

    it("keeps its width while the other windows even out", function()
      local win = window.open(vim.api.nvim_create_buf(false, true))
      local width = vim.api.nvim_win_get_width(win)

      vim.cmd("vsplit")
      vim.cmd("wincmd =")

      assert.equal(width, vim.api.nvim_win_get_width(win))
    end)

    it("takes over the window a restored session left, instead of opening another", function()
      local stale = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_name(stale, "changeset://tree")
      local placeholder = vim.api.nvim_open_win(stale, false, { split = "right", win = -1, width = 44 })
      local before = #vim.api.nvim_tabpage_list_wins(0)
      local buf = vim.api.nvim_create_buf(false, true)

      window.open(buf)

      assert.equal(before, #vim.api.nvim_tabpage_list_wins(0))
      assert.equal(placeholder, window.win())
      assert.equal(buf, vim.api.nvim_win_get_buf(placeholder))
    end)

    it("opens past a leftover buffer holding the name its own buffer takes", function()
      local buf = vim.api.nvim_create_buf(false, true)
      local leftover = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_name(leftover, "changeset://" .. buf)

      local ok, err = pcall(window.open, buf)

      assert.is_true(ok, tostring(err))
      assert.equal(buf, vim.api.nvim_win_get_buf((present(window.win()))))
    end)

    it("does not take the sidebar it just opened for a leftover", function()
      window.open(vim.api.nvim_create_buf(false, true))

      assert.is_nil(window.placeholder())
    end)

    if vim.fn.has("nvim-0.13") == 1 then
      it("stands through :only from another window", function()
        local win = window.open(vim.api.nvim_create_buf(false, true))

        vim.cmd("only")

        assert.is_true(vim.api.nvim_win_is_valid(win))
      end)
    end

    it("opens along the bottom when the editor is too narrow to stand it beside the files", function()
      vim.o.columns = 100
      vim.cmd("vsplit")

      local win = window.open(vim.api.nvim_create_buf(false, true))

      assert.equal("bottom", edge(win))
    end)

    it("keeps the drawer's height while the other windows even out", function()
      vim.o.columns = 100
      local win = window.open(vim.api.nvim_create_buf(false, true))
      local height = vim.api.nvim_win_get_height(win)

      vim.cmd("split")
      vim.cmd("wincmd =")

      assert.equal(height, vim.api.nvim_win_get_height(win))
    end)

    it("opens along the bottom below a raised layout.min_file_width", function()
      vim.o.columns = 200
      require("changeset.config").setup({ layout = { min_file_width = 160 } })
      vim.cmd("vsplit")

      assert.equal("bottom", edge(window.open(vim.api.nvim_create_buf(false, true))))
    end)

    it("stands beside the files above a lowered layout.min_file_width", function()
      vim.o.columns = 120
      require("changeset.config").setup({ layout = { min_file_width = 60 } })
      vim.cmd("vsplit")

      assert.equal("right", edge(window.open(vim.api.nvim_create_buf(false, true))))
    end)

    it("moves along the bottom when the editor narrows, keeping its window", function()
      vim.cmd("vsplit")
      local win = window.open(vim.api.nvim_create_buf(false, true))

      vim.o.columns = 100
      window.relayout()

      assert.equal(win, window.win())
      assert.equal("bottom", edge(win))
    end)

    it("moves back beside the files at its own width when the editor widens", function()
      vim.cmd("vsplit")
      local width = vim.api.nvim_win_get_width(window.open(vim.api.nvim_create_buf(false, true)))
      window.close()
      vim.o.columns = 100
      local win = window.open(vim.api.nvim_create_buf(false, true))

      vim.o.columns = 200
      window.relayout()

      assert.equal("right", edge(win))
      assert.equal(width, vim.api.nvim_win_get_width(win))
      local widths = others()
      assert.is_true(present(widths[2]) - present(widths[1]) <= 1)
    end)

    it("stays put as the only window when the editor narrows", function()
      local outside = vim.api.nvim_get_current_win()
      window.open(vim.api.nvim_create_buf(false, true))
      vim.api.nvim_win_close(outside, true)

      vim.o.columns = 100

      assert.no_errors(window.relayout)
    end)

    it("comes back along the bottom from a session saved beside the files, when the editor is narrow", function()
      local stale = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_name(stale, "changeset://tree")
      local placeholder = vim.api.nvim_open_win(stale, false, { split = "right", win = -1, width = 44 })
      vim.o.columns = 100

      window.open(vim.api.nvim_create_buf(false, true))

      assert.equal("bottom", edge(placeholder))
    end)
  end)

  describe("what it reports about itself", function()
    after_each(function()
      window.close()
      vim.cmd("only")
    end)

    it("reports no window once the one it opened is closed by hand", function()
      window.open(vim.api.nvim_create_buf(false, true))
      vim.api.nvim_win_close(present(window.win()), true)

      assert.is_nil(window.win())
      assert.is_false(window.is_visible())
    end)

    it("reports nothing visible from a tabpage the sidebar is not in", function()
      window.open(vim.api.nvim_create_buf(false, true))
      vim.cmd("tabnew")
      local visible = window.is_visible()
      vim.cmd("tabclose")

      assert.is_false(visible)
    end)

    it("closes its window in the tabpage it stands in when closed from another", function()
      local first = vim.api.nvim_get_current_tabpage()
      local win = window.open(vim.api.nvim_create_buf(false, true))
      vim.cmd("tabnew")

      window.close()
      local seen = { valid = vim.api.nvim_win_is_valid(win), wins = #vim.api.nvim_tabpage_list_wins(first) }
      vim.cmd("tabclose")

      assert.same({ valid = false, wins = 1 }, seen)
    end)

    it("reports no window once another buffer replaced the tree in it", function()
      local win = window.open(vim.api.nvim_create_buf(false, true))
      vim.api.nvim_win_set_buf(win, vim.api.nvim_create_buf(true, false))

      assert.is_nil(window.win())
    end)

    it("leaves :only to close a window another buffer took from it", function()
      local win = window.open(vim.api.nvim_create_buf(false, true))
      vim.api.nvim_win_set_buf(win, vim.api.nvim_create_buf(true, false))
      window.close()

      vim.cmd("only")

      assert.is_false(vim.api.nvim_win_is_valid(win))
    end)

    it("leaves :only to close the window it hands back", function()
      vim.cmd("only")
      local outside = vim.api.nvim_get_current_win()
      local win = window.open(vim.api.nvim_create_buf(false, true))
      vim.api.nvim_win_close(outside, true)
      window.close()
      vim.cmd("split")

      vim.cmd("only")

      assert.is_false(vim.api.nvim_win_is_valid(win))
    end)

    it("hands its window an ordinary buffer when nothing is left to fall back to", function()
      vim.cmd("only")
      local outside = vim.api.nvim_get_current_win()
      local tree = vim.api.nvim_create_buf(false, true)
      local win = window.open(tree)
      vim.api.nvim_win_close(outside, true)

      window.close()

      assert.is_true(vim.api.nvim_win_is_valid(win))
      assert.not_equal(tree, vim.api.nvim_win_get_buf(win))
    end)

    it("gives the window it hands back the user's own options", function()
      vim.cmd("only")
      local number, signcolumn, wrap = vim.o.number, vim.o.signcolumn, vim.o.wrap
      vim.o.number, vim.o.signcolumn, vim.o.wrap = true, "auto", true
      local outside = vim.api.nvim_get_current_win()
      local win = window.open(vim.api.nvim_create_buf(false, true))
      vim.api.nvim_win_close(outside, true)

      window.close()
      vim.cmd.enew()
      local seen = {
        number = vim.wo[win].number,
        signcolumn = vim.wo[win].signcolumn,
        wrap = vim.wo[win].wrap,
        winfixwidth = vim.wo[win].winfixwidth,
      }
      vim.o.number, vim.o.signcolumn, vim.o.wrap = number, signcolumn, wrap

      assert.same({ number = true, signcolumn = "auto", wrap = true, winfixwidth = false }, seen)
    end)
  end)

  describe("previewing", function()
    local files ---@type string[]

    before_each(function()
      files = {}
      vim.cmd("only")
    end)

    after_each(function()
      -- `tabfirst` first: a failure that strands focus in the new tab would
      -- otherwise leave `tabonly` closing the one the sidebar is in.
      vim.cmd("silent! tabfirst")
      vim.cmd("silent! tabonly")
      window.close()
      vim.cmd("only")
      for _, path in ipairs(files) do
        vim.fn.delete(path)
      end
    end)

    ---@return string path
    local function fixture(text)
      local path = vim.fn.tempname()
      vim.fn.writefile({ text, text, text }, path)
      files[#files + 1] = path
      return path
    end

    ---The file a window is showing. Resolved, since opening a file by a path
    ---under a symlinked $TMPDIR names the buffer by its real location.
    ---@param win integer
    ---@return string
    local function showing(win)
      return vim.fn.resolve(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)))
    end

    ---Two side-by-side windows, focus in the right one, sidebar open.
    ---@return integer left, integer right, string shown_left, string shown_right
    local function staged()
      local one, two = fixture("one"), fixture("two")
      vim.cmd("edit " .. one)
      local left = vim.api.nvim_get_current_win()
      vim.cmd("vsplit " .. two)
      local right = vim.api.nvim_get_current_win()
      window.open(vim.api.nvim_create_buf(false, true))
      return left, right, one, two
    end

    it("follows the window the user moved to", function()
      local left, right, one, two = staged()
      window.preview(one, 2, BAND)

      vim.api.nvim_set_current_win(left)
      window.focus()
      window.preview(two, 3, BAND)

      assert.equal(vim.fn.resolve(two), showing(left))
      assert.equal(vim.fn.resolve(one), showing(right))
    end)

    it("marks the window a preview lands in with the path the sidebar named", function()
      local _, right, one = staged()
      window.focus()

      window.preview(one, 2, BAND)

      assert.is_true(vim.wo[right].winbar:find(BAND.path, 1, true) ~= nil)
    end)

    -- Previewing the file the window already shows, which is where the mark
    -- would otherwise outlive the sidebar: Neovim puts window options back with
    -- the buffer they belonged to, and here the buffer never changes.
    it("gives a borrowed window back the winbar it had", function()
      local _, right, _, two = staged()
      vim.wo[right].winbar = "mine"

      window.preview(two, 2, BAND)
      window.close()

      assert.equal("mine", vim.wo[right].winbar)
    end)

    it("gives back the winbar even when the buffer it displaced is gone", function()
      local _, right, one = staged()
      local displaced = vim.api.nvim_win_get_buf(right)
      vim.wo[right].winbar = "mine"

      window.preview(one, 2, BAND)
      vim.api.nvim_buf_delete(displaced, { force = true })
      window.close()

      assert.equal("mine", vim.wo[right].winbar)
    end)

    it("takes the mark off the window a commit claims", function()
      local _, right, one = staged()
      window.preview(one, 2, BAND)
      window.focus()

      window.commit({ path = one, lnum = 2, how = "reuse" })

      assert.equal("", vim.wo[right].winbar)
    end)

    -- Previewing the file the window already shows: a buffer round trip restores
    -- the cursor on its own, so only a preview that never changes the buffer can
    -- tell whether the sidebar put the position back itself.
    it("gives a borrowed window back the cursor it had", function()
      local _, right, _, two = staged()
      vim.api.nvim_win_set_cursor(right, { 3, 0 })

      window.preview(two, 1, BAND)
      window.close()

      assert.same({ 3, 0 }, vim.api.nvim_win_get_cursor(right))
    end)

    it("commits into a vertical split beside the window it came from", function()
      local _, right, one = staged()
      local before = #vim.api.nvim_tabpage_list_wins(0)

      window.commit({ path = one, lnum = 2, how = "vsplit" })

      local split = vim.api.nvim_get_current_win()
      assert.equal(before + 1, #vim.api.nvim_tabpage_list_wins(0))
      assert.equal(vim.api.nvim_win_get_position(right)[1], vim.api.nvim_win_get_position(split)[1])
      assert.not_equal(vim.api.nvim_win_get_position(right)[2], vim.api.nvim_win_get_position(split)[2])
    end)

    it("commits into a split above or below the window it came from", function()
      local _, right, one = staged()
      local before = #vim.api.nvim_tabpage_list_wins(0)

      window.commit({ path = one, lnum = 2, how = "split" })

      local split = vim.api.nvim_get_current_win()
      assert.equal(before + 1, #vim.api.nvim_tabpage_list_wins(0))
      assert.equal(vim.api.nvim_win_get_position(right)[2], vim.api.nvim_win_get_position(split)[2])
      assert.not_equal(vim.api.nvim_win_get_position(right)[1], vim.api.nvim_win_get_position(split)[1])
    end)

    it("opens a new tabpage for a commit that asks for one", function()
      local _, _, one = staged()
      local before = #vim.api.nvim_list_tabpages()

      window.commit({ path = one, lnum = 2, how = "tab" })

      assert.equal(before + 1, #vim.api.nvim_list_tabpages())
    end)

    -- Only `tab` can leak: `:tabnew` records the position it is standing on and
    -- lands on an empty buffer, whereas `split`/`vsplit` copy the jumplist across
    -- instead of adding to it.
    it("sends <C-o> from a new tab back to where the window stood, not the preview", function()
      local _, right, one, two = staged()
      local stood_lnum = vim.api.nvim_win_get_cursor(right)[1]
      local stood_buf = vim.api.nvim_win_get_buf(right)
      window.preview(two, 2, BAND)

      window.commit({ path = one, lnum = 2, how = "tab" })

      local jumps = vim.fn.getjumplist()[1]
      local lnums = {}
      for _, jump in ipairs(jumps) do
        if jump.bufnr == stood_buf then
          lnums[#lnums + 1] = jump.lnum
        end
      end
      assert.same({ stood_lnum }, lnums)
      assert.equal(stood_buf, jumps[#jumps].bufnr)
    end)

    -- A file the sidebar opened by itself, never `:edit`ed, so `bufadd` left it
    -- unlisted and the commit is the only thing that can promote it.
    it("lists the buffer a commit claims", function()
      staged()
      local three = fixture("three")

      window.commit({ path = three, lnum = 2, how = "reuse" })

      assert.is_true(vim.bo[vim.api.nvim_get_current_buf()].buflisted)
    end)

    -- Scrolling an unfocused window drags its cursor without focusing it, so a
    -- claim that re-revealed the cursor would jump the view as focus arrived.
    it("keeps the view of a preview the cursor moves into", function()
      local _, right = staged()
      local tall = vim.fn.tempname()
      vim.fn.writefile(vim.tbl_map(tostring, vim.fn.range(1, 300)), tall)
      files[#files + 1] = tall
      window.focus()
      window.preview(tall, 150, BAND)
      vim.api.nvim_win_call(right, function()
        vim.cmd("normal! 40" .. vim.keycode("<C-e>"))
      end)
      local scrolled = vim.api.nvim_win_call(right, vim.fn.winsaveview)

      vim.api.nvim_set_current_win(right)
      window.claim()

      local view = vim.fn.winsaveview()
      assert.equal(scrolled.topline, view.topline)
      assert.equal(scrolled.lnum, view.lnum)
    end)

    it("puts a borrowed window back without disturbing its jumplist", function()
      local _, right, one = staged()
      local before = vim.fn.getjumplist(right)[1]

      window.preview(one, 2, BAND)
      window.close()

      assert.same(before, vim.fn.getjumplist(right)[1])
    end)

    it("shows a notice as read-only text the buffer list never sees", function()
      local _, right = staged()
      window.focus()

      window.preview_notice("This file was deleted", BAND)

      local buf = vim.api.nvim_win_get_buf(right)
      assert.is_false(vim.bo[buf].buflisted)
      assert.is_false(vim.bo[buf].modifiable)
      assert.truthy(
        (table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"):find("This file was deleted", 1, true))
      )
    end)

    it("highlights a notice's text", function()
      local _, right = staged()

      window.preview_notice("This file was deleted", BAND)

      local buf = vim.api.nvim_win_get_buf(right)
      local ns = vim.api.nvim_get_namespaces()["changeset.stand_in"]
      local marks = vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, {})
      assert.equal(1, #marks)
      local mark = present(marks[1])
      local line = present(vim.api.nvim_buf_get_lines(buf, mark[2], mark[2] + 1, false)[1])
      assert.truthy((line:find("This file was deleted", 1, true)))
    end)

    it("previews a file into the window a notice is standing in", function()
      local _, right, one = staged()
      window.preview_notice("This file was deleted", BAND)
      local before = #vim.api.nvim_tabpage_list_wins(0)

      window.preview(one, 2, BAND)

      assert.equal(before, #vim.api.nvim_tabpage_list_wins(0))
      assert.equal(vim.fn.resolve(one), showing(right))
    end)

    it("shows a deleted file's lines as read-only text of its filetype, every line tinted as deleted", function()
      local _, right = staged()
      window.focus()

      window.preview_deleted("src/gone.lua", "local a = 1\n\nreturn a\n", BAND)

      local buf = vim.api.nvim_win_get_buf(right)
      assert.same({ "local a = 1", "", "return a" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
      assert.equal("lua", vim.bo[buf].filetype)
      assert.is_false(vim.bo[buf].modifiable)
      assert.is_false(vim.bo[buf].buflisted)
      for row = 0, 2 do
        local tints = vim.tbl_filter(function(mark)
          return present(mark[4]).line_hl_group == highlights.DIFF_DELETE_HL
        end, vim.api.nvim_buf_get_extmarks(buf, -1, { row, 0 }, { row, -1 }, { details = true, overlap = true }))
        assert.is_true(#tints > 0, ("line %d is not tinted as deleted"):format(row + 1))
      end
    end)

    it("previews a file into the window a deleted file's lines are standing in", function()
      local _, right, one = staged()
      window.preview_deleted("src/gone.lua", "local a = 1\n", BAND)
      local before = #vim.api.nvim_tabpage_list_wins(0)

      window.preview(one, 2, BAND)

      assert.equal(before, #vim.api.nvim_tabpage_list_wins(0))
      assert.equal(vim.fn.resolve(one), showing(right))
    end)

    it("shows one stand-in after another in the same window", function()
      local _, right = staged()
      window.preview_notice("This file was deleted", BAND)
      local before = #vim.api.nvim_tabpage_list_wins(0)

      window.preview_deleted("src/gone.lua", "local a = 1\n", BAND)

      assert.equal(before, #vim.api.nvim_tabpage_list_wins(0))
      assert.same({ "local a = 1" }, vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(right), 0, -1, false))
    end)

    it("lets go of a deleted file's lines once a preview replaces them", function()
      local _, right, one = staged()
      window.preview_deleted("src/gone.lua", "local a = 1\n", BAND)
      local stand_in = vim.api.nvim_win_get_buf(right)

      window.preview(one, 2, BAND)

      assert.is_false(vim.api.nvim_buf_is_valid(stand_in))
    end)

    it("leaves an older stand-in borrowed when the cursor moves into it", function()
      local left, right = staged()
      vim.api.nvim_set_current_win(left)
      window.focus()
      window.preview_deleted("src/a.lua", "local a = 1\n", BAND)
      local older = vim.api.nvim_win_get_buf(left)
      vim.api.nvim_set_current_win(right)
      window.focus()
      window.preview_deleted("src/b.lua", "local b = 2\n", BAND)

      vim.api.nvim_set_current_win(left)
      window.claim()

      assert.equal(older, vim.api.nvim_win_get_buf(left))
      assert.is_false(vim.bo[older].buflisted)
    end)

    it("leaves a notice borrowed when the cursor moves into it", function()
      local _, right, _, two = staged()
      window.focus()
      window.preview_notice("This file was deleted", BAND)
      local notice = vim.api.nvim_win_get_buf(right)

      vim.api.nvim_set_current_win(right)
      window.claim()

      assert.equal(notice, vim.api.nvim_win_get_buf(right))
      assert.is_false(vim.bo[notice].buflisted)
      window.close()
      assert.equal(vim.fn.resolve(two), showing(right))
    end)

    it("puts a borrowed window back after showing a notice in it", function()
      local _, right, _, two = staged()
      vim.wo[right].winbar = "mine"

      window.preview_notice("This file was deleted", BAND)
      window.close()

      assert.equal(vim.fn.resolve(two), showing(right))
      assert.equal("mine", vim.wo[right].winbar)
    end)

    it("gives a file a window above the drawer when the drawer is the only one", function()
      local columns = vim.o.columns
      vim.o.columns = 100
      local outside = vim.api.nvim_get_current_win()
      local win = window.open(vim.api.nvim_create_buf(false, true))
      vim.api.nvim_win_close(outside, true)

      window.preview(fixture("one"), 1, BAND)
      vim.o.columns = columns

      assert.equal("bottom", edge(win))
    end)

    it("gives the window a preview splits off a lone sidebar the user's own options", function()
      local number, signcolumn = vim.o.number, vim.o.signcolumn
      vim.o.number, vim.o.signcolumn = true, "auto"
      vim.cmd.enew()
      local outside = vim.api.nvim_get_current_win()
      local sidebar = window.open(vim.api.nvim_create_buf(false, true))
      vim.api.nvim_win_close(outside, true)

      window.preview(fixture("one"), 1, BAND)
      local split = vim.tbl_filter(function(win)
        return win ~= sidebar
      end, vim.api.nvim_tabpage_list_wins(0))[1]
      local seen = { number = vim.wo[split].number, signcolumn = vim.wo[split].signcolumn }
      vim.o.number, vim.o.signcolumn = number, signcolumn

      assert.same({ number = true, signcolumn = "auto" }, seen)
    end)

    it("closes the window a preview split off a lone sidebar along with the sidebar", function()
      vim.cmd.enew()
      local outside = vim.api.nvim_get_current_win()
      local sidebar = window.open(vim.api.nvim_create_buf(false, true))
      vim.wo[sidebar].winbar = "header"
      vim.api.nvim_win_close(outside, true)
      local one = fixture("one")
      window.preview(one, 1, BAND)

      window.close()

      local wins = vim.api.nvim_tabpage_list_wins(0)
      assert.same({ sidebar }, wins)
      assert.not_equal(vim.fn.resolve(one), showing(sidebar))
    end)

    ---A lone sidebar whose header is "header", previewing a file into a window split off it.
    ---@return integer sidebar
    ---@return integer split
    ---@return string path
    local function lone_preview()
      vim.cmd.enew()
      local outside = vim.api.nvim_get_current_win()
      local sidebar = window.open(vim.api.nvim_create_buf(false, true))
      vim.wo[sidebar].winbar = "header"
      vim.api.nvim_win_close(outside, true)
      local one = fixture("one")
      window.preview(one, 1, BAND)
      local split = vim.tbl_filter(function(win)
        return win ~= sidebar
      end, vim.api.nvim_tabpage_list_wins(0))[1]
      return sidebar, present(split), one
    end

    it("leaves the sidebar's header off a lone sidebar's split once the sidebar's window closes", function()
      local sidebar, split = lone_preview()

      vim.api.nvim_win_close(sidebar, true)
      window.close()

      assert.not_equal("header", vim.wo[split].winbar)
    end)

    it("leaves the sidebar's header off a lone sidebar's split once its preview is opened", function()
      local _, split, one = lone_preview()

      window.commit({ path = one, lnum = 1, how = "reuse" })

      assert.not_equal("header", vim.wo[split].winbar)
    end)

    it("leaves the window a commit claimed from a lone sidebar's split", function()
      vim.cmd.enew()
      local outside = vim.api.nvim_get_current_win()
      window.open(vim.api.nvim_create_buf(false, true))
      vim.api.nvim_win_close(outside, true)
      local one = fixture("one")
      window.preview(one, 1, BAND)
      window.commit({ path = one, lnum = 1, how = "reuse" })

      window.close()

      assert.equal(vim.fn.resolve(one), showing(vim.api.nvim_get_current_win()))
    end)

    it("previews into a window holding a modified buffer under 'nohidden', and puts that buffer back", function()
      local left, right = staged()
      local modified = vim.api.nvim_win_get_buf(right)
      vim.api.nvim_buf_set_lines(modified, 0, 0, false, { "unsaved" })
      vim.o.hidden = false

      local ok, err = pcall(window.preview, fixture("three"), 1, BAND)
      window.close()
      vim.o.hidden = true
      vim.bo[modified].modified = false

      assert.is_true(ok, tostring(err))
      assert.equal(modified, vim.api.nvim_win_get_buf(right))
      assert.is_true(vim.api.nvim_win_is_valid(left))
    end)

    it("previews past a window the user pinned with 'winfixbuf'", function()
      local left, right, one, two = staged()
      vim.wo[right].winfixbuf = true

      local ok, err = pcall(window.preview, fixture("three"), 1, BAND)
      vim.wo[right].winfixbuf = false

      assert.is_true(ok, tostring(err))
      assert.equal(vim.fn.resolve(two), showing(right))
      assert.not_equal(vim.fn.resolve(one), showing(left))
    end)

    it("previews past a float, into a window beside it", function()
      local _, right, one = staged()
      vim.api.nvim_set_current_win(right)
      local float = vim.api.nvim_open_win(vim.fn.bufadd(one), true, {
        relative = "editor",
        row = 0,
        col = 0,
        width = 20,
        height = 2,
      })

      window.preview(fixture("three"), 1, BAND)
      local floated = showing(float)
      vim.api.nvim_win_close(float, true)

      assert.equal(vim.fn.resolve(one), floated)
      assert.not_equal(vim.fn.resolve(one), showing(right))
    end)

    it("puts back every window it previewed into", function()
      local left, right, one, two = staged()
      window.preview(one, 2, BAND)
      vim.api.nvim_set_current_win(left)
      window.focus()
      window.preview(two, 3, BAND)

      window.close()

      assert.equal(vim.fn.resolve(one), showing(left))
      assert.equal(vim.fn.resolve(two), showing(right))
    end)

    describe("the body bar", function()
      local SPAN = { first = 1, last = 3, icon = "󰊕", icon_hl = "MiniIconsBlue" }
      local SPANNED = vim.tbl_extend("force", BAND, { span = SPAN }) --[[@as changeset.Band]]

      local unified_diff = require("changeset.unified_diff")
      local real_tinted_rows = unified_diff.tinted_rows
      after_each(function()
        unified_diff.tinted_rows = real_tinted_rows
      end)

      ---The bar `win` draws in `buf`: the row, glyph and group of each mark.
      ---@param win integer
      ---@param buf integer
      ---@return { row: integer, text: string, group: string }[]
      local function bar_in(win, buf)
        vim.cmd("redraw")
        local namespace = require("changeset.preview_bar")._namespace(win)
        local marks = vim.api.nvim_buf_get_extmarks(buf, namespace, 0, -1, { details = true })
        return vim.tbl_map(function(mark)
          -- Neovim pads a sign's text to its two cells, so the glyph is what is compared.
          local details = present(mark[4])
          return { row = mark[2], text = vim.trim(present(details.sign_text)), group = details.sign_hl_group }
        end, marks)
      end

      it(
        "marks each line of a symbol's span, the icon on the first and the bar below, in the window it borrows",
        function()
          local _, right, one = staged()
          window.focus()

          window.preview(one, 2, SPANNED)

          assert.same({
            { row = 0, text = SPAN.icon, group = SPAN.icon_hl },
            { row = 1, text = "┃", group = highlights.PREVIEW_BAR_HL },
            { row = 2, text = "┃", group = highlights.PREVIEW_BAR_HL },
          }, bar_in(right, vim.fn.bufnr(one)))
          assert.same({ right }, vim.api.nvim__ns_get(require("changeset.preview_bar")._namespace(right)).wins)
        end
      )

      it("draws no bar in the window the cursor is in", function()
        local _, right, one = staged()
        window.focus()
        window.preview(one, 2, SPANNED)
        assert.is_true(#bar_in(right, vim.fn.bufnr(one)) > 0)

        vim.api.nvim_set_current_win(right)
        window.preview(one, 2, SPANNED)

        assert.same({}, bar_in(right, vim.fn.bufnr(one)))
      end)

      it("moves the bar to the row it previews next", function()
        local _, right, one = staged()
        window.focus()
        window.preview(one, 2, SPANNED)

        local moved = { first = 2, last = 2, icon = SPAN.icon, icon_hl = SPAN.icon_hl }
        window.preview(one, 2, vim.tbl_extend("force", BAND, { span = moved }) --[[@as changeset.Band]])

        assert.same({ { row = 1, text = SPAN.icon, group = SPAN.icon_hl } }, bar_in(right, vim.fn.bufnr(one)))
      end)

      it("clears the last bar when the row previewed stands for no span", function()
        local _, right, one = staged()
        window.focus()
        window.preview(one, 2, SPANNED)
        assert.is_true(#bar_in(right, vim.fn.bufnr(one)) > 0)

        window.preview(one, 2, BAND)

        assert.same({}, bar_in(right, vim.fn.bufnr(one)))
      end)

      it("draws no bar on a notice, though it is given a span", function()
        local _, right, one = staged()
        window.focus()
        window.preview(one, 2, SPANNED)
        assert.is_true(#bar_in(right, vim.fn.bufnr(one)) > 0)

        window.preview_notice("Nothing to show", SPANNED)

        assert.same({}, bar_in(right, vim.api.nvim_win_get_buf(right)))
        assert.same({}, bar_in(right, vim.fn.bufnr(one)))
      end)

      it("clears the bar once a commit takes the file", function()
        local _, right, one = staged()
        window.focus()
        window.preview(one, 2, SPANNED)
        assert.is_true(#bar_in(right, vim.fn.bufnr(one)) > 0)

        window.commit({ path = one, lnum = 2, how = "reuse" })

        assert.same({}, bar_in(right, vim.fn.bufnr(one)))
      end)

      it("clears the bar once the cursor enters the previewed window", function()
        local _, right, one = staged()
        window.focus()
        window.preview(one, 2, SPANNED)
        assert.is_true(#bar_in(right, vim.fn.bufnr(one)) > 0)

        vim.api.nvim_set_current_win(right)
        window.claim()

        assert.same({}, bar_in(right, vim.fn.bufnr(one)))
      end)

      it("clears the bar once the band comes off the window the cursor is in", function()
        local _, right, one = staged()
        window.focus()
        window.preview(one, 2, SPANNED)
        assert.is_true(#bar_in(right, vim.fn.bufnr(one)) > 0)

        vim.api.nvim_set_current_win(right)
        window.unband()

        assert.same({}, bar_in(right, vim.fn.bufnr(one)))
      end)

      it("clears the bar when the sidebar closes", function()
        local _, right, one = staged()
        window.focus()
        window.preview(one, 2, SPANNED)
        assert.is_true(#bar_in(right, vim.fn.bufnr(one)) > 0)

        window.close()

        assert.same({}, bar_in(right, vim.fn.bufnr(one)))
      end)

      it("draws below a review comment bubble, whose default priority is 4096", function()
        local _, right, one = staged()
        window.focus()

        window.preview(one, 2, SPANNED)
        vim.cmd("redraw")

        local namespace = require("changeset.preview_bar")._namespace(right)
        local marks = vim.api.nvim_buf_get_extmarks(vim.fn.bufnr(one), namespace, 0, -1, { details = true })
        assert.is_true(#marks > 0)
        for _, mark in ipairs(marks) do
          assert.is_true(present(mark[4]).priority < 4096)
        end
      end)

      it("takes up a tint the unified diff lays after the preview, on the next redraw", function()
        local _, right, one = staged()
        window.focus()
        unified_diff.tinted_rows = function()
          return {}
        end
        window.preview(one, 2, SPANNED)
        -- The first paint, with nothing tinted: the repaint below has to change what it left.
        assert.equal(SPAN.icon_hl, present(bar_in(right, vim.fn.bufnr(one))[1]).group)

        unified_diff.tinted_rows = function()
          return { [0] = true }
        end
        -- A plain redraw skips a window nothing has changed, so the repaint needs a full one.
        vim.cmd("redraw!")

        assert.equal(highlights.PREVIEW_BAR_ICON_TINT_HL, present(bar_in(right, vim.fn.bufnr(one))[1]).group)
      end)

      it("draws under a diagnostic's sign, so a diagnostic on the body still shows", function()
        local _, right, one = staged()
        window.focus()

        window.preview(one, 2, SPANNED)
        vim.cmd.redraw()

        local namespace = require("changeset.preview_bar")._namespace(right)
        local marks = vim.api.nvim_buf_get_extmarks(vim.fn.bufnr(one), namespace, 0, -1, { details = true })
        assert.is_true(#marks > 0)
        -- Diagnostics' default sign priority.
        for _, mark in ipairs(marks) do
          assert.is_true(present(mark[4]).priority < 10)
        end
      end)

      it("draws the bar on the first line too when the span's icon is blank", function()
        local _, right, one = staged()
        window.focus()
        local blank_span = { first = 1, last = 2, icon = " ", icon_hl = "Normal" }
        local blank = vim.tbl_extend("force", BAND, { span = blank_span }) --[[@as changeset.Band]]

        window.preview(one, 2, blank)
        vim.cmd.redraw()

        assert.same({
          { row = 0, text = "┃", group = highlights.PREVIEW_BAR_HL },
          { row = 1, text = "┃", group = highlights.PREVIEW_BAR_HL },
        }, bar_in(right, vim.fn.bufnr(one)))
      end)

      it("sets no mark again on a redraw that changes none", function()
        local _, _, one = staged()
        window.focus()
        window.preview(one, 2, SPANNED)
        vim.cmd("redraw!")

        local set, real = 0, vim.api.nvim_buf_set_extmark
        vim.api.nvim_buf_set_extmark = function(...)
          set = set + 1
          return real(...)
        end
        vim.cmd("redraw!")
        vim.api.nvim_buf_set_extmark = real

        assert.equal(0, set)
      end)

      it("keeps the diff tint behind the bar on a line the unified diff tints", function()
        local _, right, one = staged()
        window.focus()
        -- Rows 0 and 2 are tinted, as the unified diff tints an added line.
        unified_diff.tinted_rows = function()
          return { [0] = true, [2] = true }
        end

        window.preview(one, 2, SPANNED)

        assert.same({
          { row = 0, text = SPAN.icon, group = highlights.PREVIEW_BAR_ICON_TINT_HL },
          { row = 1, text = "┃", group = highlights.PREVIEW_BAR_HL },
          { row = 2, text = "┃", group = highlights.PREVIEW_BAR_TINT_HL },
        }, bar_in(right, vim.fn.bufnr(one)))
        local tint = vim.api.nvim_get_hl(0, { name = highlights.PREVIEW_BAR_TINT_HL, link = false })
        local added = vim.api.nvim_get_hl(0, { name = highlights.DIFF_ADD_HL, link = false })
        assert.equal(added.bg, tint.bg)
      end)
    end)
  end)
end)
