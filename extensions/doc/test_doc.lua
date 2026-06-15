-- Regression tests for hs.doc's handling of documentation that is split across
-- more than one registered JSON source. The registration flow must merge such
-- sources rather than letting a later file silently overwrite data already
-- registered by an earlier one.

local function stringContains(haystack, needle)
  return string.find(haystack, needle, 1, true) ~= nil
end

local function buildItem(modName, itemName, doc)
  local signature = modName .. "." .. itemName .. "()"
  return {
    name      = itemName,
    type      = "Function",
    def       = signature,
    signature = signature,
    doc       = doc,
  }
end

-- Wrap a single module (with its items) in the top-level array shape that a
-- docs.json file is expected to have.
local function buildModuleFile(name, desc, doc, items)
  return { {
    name  = name,
    type  = "Module",
    desc  = desc,
    doc   = doc,
    items = items,
  } }
end

-- Registering then immediately requesting help forces the just-registered file
-- to be parsed into the documentation tree. Doing this between registrations
-- gives a deterministic load order (the first file is in the tree before the
-- second is merged in), regardless of dictionary iteration order internally.
local function registerAndLoad(rawPath, moduleName)
  assertTrue(hs.doc.registerJSONFile(rawPath))
  tostring(hs.doc.help(moduleName))
end

local function cleanupDocFiles(rawPaths)
  for _, raw in ipairs(rawPaths) do
    local resolved = hs.fs.pathToAbsolute(raw) or raw
    hs.doc.unregisterJSONFile(resolved)
    os.remove(raw)
  end
end

-- A module and its items are declared in two separate files. The second file
-- leaves some fields empty and adds a new item. Nothing from the first file may
-- be lost, and the new item must be picked up.
function testRegistrationMergesSupplementalDocs()
  local mod = "_hsdocmergetest"
  local rawA, rawB = "/tmp/hsdocmergeA.json", "/tmp/hsdocmergeB.json"

  local fileA = buildModuleFile(mod, "A module desc", "A module doc body", {
    buildItem(mod, "alpha", "alpha doc A"),
    buildItem(mod, "gamma", "gamma doc"),
  })
  -- Same module, but empty description/doc and a different (and overlapping) set
  -- of items -- i.e. a supplemental source, not a replacement.
  local fileB = buildModuleFile(mod, "", "", {
    buildItem(mod, "alpha", ""),
    buildItem(mod, "beta", "beta doc"),
  })

  assertTrue(hs.json.write(fileA, rawA, false, true))
  assertTrue(hs.json.write(fileB, rawB, false, true))

  registerAndLoad(rawA, mod)
  registerAndLoad(rawB, mod)

  local moduleHelp = tostring(hs.doc.help(mod))
  -- the first source's module doc must survive the second source re-declaring
  -- the module with an empty body
  assertTrue(stringContains(moduleHelp, "A module doc body"))
  -- items from BOTH sources must be present (accumulated, not overwritten)
  assertTrue(stringContains(moduleHelp, mod .. ".alpha"))
  assertTrue(stringContains(moduleHelp, mod .. ".beta"))
  assertTrue(stringContains(moduleHelp, mod .. ".gamma"))
  -- a duplicate item must keep the documentation supplied by the first source
  -- even though the second source provided the same item with an empty doc
  assertTrue(stringContains(tostring(hs.doc.help(mod .. ".alpha")), "alpha doc A"))
  assertTrue(stringContains(tostring(hs.doc.help(mod .. ".beta")), "beta doc"))
  assertTrue(stringContains(tostring(hs.doc.help(mod .. ".gamma")), "gamma doc"))

  cleanupDocFiles({ rawA, rawB })
  return success()
end

-- When two sources genuinely disagree on a field, the first-registered value is
-- kept rather than being silently clobbered by the later source.
function testRegistrationKeepsFirstValueOnConflict()
  local mod = "_hsdocconflicttest"
  local rawA, rawB = "/tmp/hsdocconflictA.json", "/tmp/hsdocconflictB.json"

  local fileA = buildModuleFile(mod, "A desc", "A wins module doc", {
    buildItem(mod, "alpha", "A wins alpha doc"),
  })
  local fileB = buildModuleFile(mod, "B desc", "B loses module doc", {
    buildItem(mod, "alpha", "B loses alpha doc"),
  })

  assertTrue(hs.json.write(fileA, rawA, false, true))
  assertTrue(hs.json.write(fileB, rawB, false, true))

  registerAndLoad(rawA, mod)
  registerAndLoad(rawB, mod)

  local moduleHelp = tostring(hs.doc.help(mod))
  assertTrue(stringContains(moduleHelp, "A wins module doc"))
  assertFalse(stringContains(moduleHelp, "B loses module doc"))

  local alphaHelp = tostring(hs.doc.help(mod .. ".alpha"))
  assertTrue(stringContains(alphaHelp, "A wins alpha doc"))
  assertFalse(stringContains(alphaHelp, "B loses alpha doc"))

  cleanupDocFiles({ rawA, rawB })
  return success()
end
