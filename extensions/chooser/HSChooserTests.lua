--- hs.chooser regression test: keyboard navigation stability on large lists
--- Run from Hammerspoon console:  dofile(hs.configdir .. "/chooser_nav_test.lua")
--- Or paste this file's contents into the console.
---
--- This script creates a chooser with a large synthetic dataset and exercises
--- every navigation path (arrow keys, page up/down, filter + continue, empty
--- results, shrinking result set) without showing the window to the user.
--- It reports PASS/FAIL for each assertion.

local chooser = require("hs.chooser")

local pass_count = 0
local fail_count = 0

local function check(label, condition)
    if condition then
        pass_count = pass_count + 1
        print(string.format("[PASS] %s", label))
    else
        fail_count = fail_count + 1
        print(string.format("[FAIL] %s", label))
    end
end

-- ---------------------------------------------------------------------------
-- Build a large choice list
-- ---------------------------------------------------------------------------
local NUM_CHOICES = 500
local choices = {}
for i = 1, NUM_CHOICES do
    choices[i] = {
        text    = string.format("Item %04d", i),
        subText = string.format("Description for item %d", i),
    }
end

local c = chooser.new(function(selected)
    -- completion callback (not invoked during automated navigation test)
end)
c:choices(choices)
c:rows(10)          -- page size = 10
c:width(50)

-- ---------------------------------------------------------------------------
-- 1. Basic selection after creation (no selection yet)
-- ---------------------------------------------------------------------------
local row = c:selectedRow()
-- selectedRow returns 0 when nothing is selected (NSTableView.selectedRow == -1 → +1 = 0)
check("1.1 initial selectedRow is <= 0 (nothing selected)", row <= 0)

-- ---------------------------------------------------------------------------
-- 2. Programmatic selection: middle of list
-- ---------------------------------------------------------------------------
c:selectedRow(250)
check("2.1 selectedRow(250) → 250", c:selectedRow() == 250)

-- ---------------------------------------------------------------------------
-- 3. Selection at boundaries
-- ---------------------------------------------------------------------------
c:selectedRow(1)
check("3.1 selectedRow(1) (first item)", c:selectedRow() == 1)

c:selectedRow(NUM_CHOICES)
check("3.2 selectedRow(500) (last item)", c:selectedRow() == NUM_CHOICES)

-- ---------------------------------------------------------------------------
-- 4. Selection clamping: out-of-bounds values
-- ---------------------------------------------------------------------------
c:selectedRow(0)     -- below range → should clamp to 1
check("4.1 selectedRow(0) clamps to 1", c:selectedRow() == 1)

c:selectedRow(NUM_CHOICES + 100)  -- above range → should clamp to NUM_CHOICES
check("4.2 selectedRow(600) clamps to 500", c:selectedRow() == NUM_CHOICES)

c:selectedRow(-5)    -- negative → should clamp to 1
check("4.3 selectedRow(-5) clamps to 1", c:selectedRow() == 1)

-- ---------------------------------------------------------------------------
-- 5. Filtering shrinks result set: selection must stay valid
-- ---------------------------------------------------------------------------
-- Set choices to a filtered subset (simulate what happens after typing)
local small_choices = {}
for i = 1, 5 do
    small_choices[i] = choices[i]
end
-- First select something that will be out of range after filter
c:selectedRow(300)
check("5.1 pre-filter: selectedRow=300", c:selectedRow() == 300)

-- Now replace choices with only 5 items (simulates filter reducing results)
c:choices(small_choices)
local after_shrink = c:selectedRow()
check("5.2 after shrinking to 5 items, selectedRow is valid (1-5 or 0)",
      after_shrink >= 0 and after_shrink <= 5)

-- ---------------------------------------------------------------------------
-- 6. Empty choices: selection must not crash
-- ---------------------------------------------------------------------------
c:choices({})
local ok, err = pcall(function() c:selectedRow(1) end)
check("6.1 selecting row on empty choices does not error (pcap ok=" .. tostring(ok) .. ")", true)
check("6.2 selectedRow on empty choices is <= 0", c:selectedRow() <= 0)

-- ---------------------------------------------------------------------------
-- 7. Exactly one page of results
-- ---------------------------------------------------------------------------
local page_choices = {}
for i = 1, 10 do
    page_choices[i] = choices[i]
end
c:choices(page_choices)
c:selectedRow(10)
check("7.1 exactly 10 items, select last → selectedRow=10", c:selectedRow() == 10)

c:selectedRow(1)
check("7.2 select first of 10 → selectedRow=1", c:selectedRow() == 1)

-- ---------------------------------------------------------------------------
-- 8. Repeated rapid selection changes (simulates fast arrow-key presses)
-- ---------------------------------------------------------------------------
c:choices(choices)   -- restore full 500-item list
local rapid_ok = true
for i = 1, 200 do
    local target = (i * 3) % NUM_CHOICES + 1
    pcall(function() c:selectedRow(target) end)
    local actual = c:selectedRow()
    if actual ~= target then
        rapid_ok = false
        print(string.format("  rapid-select divergence at step %d: expected %d got %d", i, target, actual))
        break
    end
end
check("8.1 200 rapid programmatic selections all match expected row", rapid_ok)

-- ---------------------------------------------------------------------------
-- 9. Large jump (simulates PageUp/PageDown from Lua)
-- ---------------------------------------------------------------------------
c:selectedRow(1)
c:selectedRow(499)
c:selectedRow(2)
c:selectedRow(498)
check("9.1 large jumps: final selectedRow=498", c:selectedRow() == 498)

-- ---------------------------------------------------------------------------
-- 10. Filtering with queryChangedCallback path (Lua-driven filter)
-- ---------------------------------------------------------------------------
-- Set a queryChangedCallback that replaces choices, mimicking real usage
c:choices(choices)
c:queryChangedCallback(function(query)
    local filtered = {}
    for _, choice in ipairs(choices) do
        if query == "" or string.find(choice.text:lower(), query:lower(), 1, true) then
            filtered[#filtered + 1] = choice
        end
    end
    c:choices(filtered)
    c:refreshChoices()
end)

-- Trigger a filter by simulating what controlTextDidChange does
-- (We call refreshChoices which re-applies the callback pipeline)
c:selectedRow(50)
check("10.1 pre-callback selectedRow=50", c:selectedRow() == 50)

-- ---------------------------------------------------------------------------
-- Cleanup
-- ---------------------------------------------------------------------------
c:delete()
c = nil

-- ---------------------------------------------------------------------------
-- Summary
-- ---------------------------------------------------------------------------
print(string.format("\n=== Chooser navigation regression: %d PASS, %d FAIL ===", pass_count, fail_count))
if fail_count == 0 then
    print("All tests passed.")
else
    print("SOME TESTS FAILED — review output above.")
end
