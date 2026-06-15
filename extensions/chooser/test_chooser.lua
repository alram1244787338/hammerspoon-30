hs.chooser = require("hs.chooser")

-- These tests exercise the selection model that the smooth keyboard-scrolling
-- relies on. The actual viewport scrolling is handled in Obj-C
-- (-[HSChooser ensureRowVisible:] only moves when the selected row would be off
-- screen, and clamps to the document bounds) and is not observable from Lua, so
-- here we pin the invariants that guarantee it never overshoots:
--   * in a large list the selected row is always tracked exactly and never runs
--     past the first/last row, no matter how far out of range we ask for;
--   * when the result set shrinks, the selection re-clamps into the new range
--     instead of pointing past the end;
--   * an empty result set is safe to select into;
--   * selecting/cancelling still fires the completion callback.

local function makeChoices(count, prefix)
  local choices = {}
  for i = 1, count do
    choices[i] = { ["text"] = string.format("%s %03d", prefix, i), ["uuid"] = i }
  end
  return choices
end

-- A large list: setting the row to anything (including values past either end)
-- must leave the selection tracked exactly and clamped into [1, count].
function testSelectedRowStaysInRangeForLargeList()
  local c = hs.chooser.new(function() end)
  c:rows(10)
  c:choices(makeChoices(100, "Item"))
  c:show()

  -- A normal mid-list selection round-trips exactly.
  c:selectedRow(50)
  assertIsEqual(50, c:selectedRow())
  assertIsEqual("Item 050", c:selectedRowContents().text)

  -- The first and last rows are reachable.
  c:selectedRow(1)
  assertIsEqual(1, c:selectedRow())
  c:selectedRow(100)
  assertIsEqual(100, c:selectedRow())
  assertIsEqual("Item 100", c:selectedRowContents().text)

  -- Overshooting past the end clamps to the last row (no scrolling into space).
  c:selectedRow(100000)
  assertIsEqual(100, c:selectedRow())
  assertIsEqual("Item 100", c:selectedRowContents().text)

  -- Undershooting below the first row clamps to the first row.
  c:selectedRow(0)
  assertIsEqual(1, c:selectedRow())
  c:selectedRow(-25)
  assertIsEqual(1, c:selectedRow())

  c:hide()
  return success()
end

-- When the result set shrinks (e.g. filtering removes most rows, including the
-- one currently selected), the selection must not keep pointing past the new
-- end of the list.
function testSelectionReclampsWhenResultsShrink()
  local c = hs.chooser.new(function() end)
  c:rows(10)
  c:choices(makeChoices(100, "Item"))
  c:show()

  c:selectedRow(80)
  assertIsEqual(80, c:selectedRow())

  -- Replace with a much smaller set; the old selection (80) is now out of range.
  c:choices(makeChoices(5, "Small"))

  -- The selection must be inside the new, smaller range.
  local afterShrink = c:selectedRow()
  assertGreaterThanOrEqualTo(0, afterShrink)
  assertLessThanOrEqualTo(5, afterShrink)

  -- Asking for a far-past-the-end row clamps to the new last row, not the old one.
  c:selectedRow(99999)
  assertIsEqual(5, c:selectedRow())
  assertIsEqual("Small 005", c:selectedRowContents().text)

  c:hide()
  return success()
end

-- An empty result set must be safe to select into and must report no selection.
function testEmptyResultsAreSafe()
  local c = hs.chooser.new(function() end)
  c:rows(10)
  c:choices({})
  c:show()

  -- Selecting into an empty list must not error and must leave nothing selected.
  c:selectedRow(5)
  assertIsEqual(0, c:selectedRow())

  local contents = c:selectedRowContents()
  assertIsTable(contents)
  assertIsEqual(0, #contents)

  c:hide()
  return success()
end

-- Selecting a row must still fire the completion callback with the chosen item,
-- and cancelling must still fire it with nil.
function testSelectionAndCancelCallbacksStillFire()
  local selected = nil
  local selectFired = false
  local c = hs.chooser.new(function(choice)
    selectFired = true
    selected = choice
  end)
  c:choices(makeChoices(10, "Item"))
  c:show()

  c:selectedRow(2)
  c:select()
  assertTrue(selectFired)
  assertIsNotNil(selected)
  assertIsEqual("Item 002", selected.text)

  local cancelled = nil
  local cancelFired = false
  local c2 = hs.chooser.new(function(choice)
    cancelFired = true
    cancelled = choice
  end)
  c2:choices(makeChoices(10, "Item"))
  c2:show()
  c2:cancel()
  assertTrue(cancelFired)
  assertIsNil(cancelled)

  return success()
end
