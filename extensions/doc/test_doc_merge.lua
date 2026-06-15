-- Regression test for documentation registration merge behavior.
--
-- Verifies that when the same module or item appears in more than one JSON
-- documentation source, the registration system merges the data instead of
-- silently overwriting earlier entries.
--
-- Run from the Hammerspoon console:
--   dofile(hs.configdir .. "/../extensions/doc/test_doc_merge.lua")
-- or as part of the Hammerspoon test suite (functions named test* are
-- auto-discovered by the test runner).

local doc  = require("hs.doc")
local json = require("hs.json")

-- We need access to the raw C module to inspect the documentation tree and
-- to call the low-level help function that returns a plain string (not the
-- wrapper table that hs.doc.help returns for pretty-printing).
local libdoc = require("hs.libdoc")
local libdocMT = getmetatable(libdoc)

local function rawHelp(identifier)
    -- libdoc.help returns a plain NSString pushed onto the Lua stack
    return libdoc.help(identifier)
end

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local tmpDir  = os.tmpname() -- gives us a unique path; we'll use its directory
os.remove(tmpDir)            -- remove the file so we can use the name as a dir
os.execute("mkdir -p " .. tmpDir)

local jsonPath1 = tmpDir .. "/merge_test_core.json"
local jsonPath2 = tmpDir .. "/merge_test_ext.json"

local function writeFile(path, content)
    local f = assert(io.open(path, "w"))
    f:write(content)
    f:close()
end

local function cleanup()
    -- Unregister our test files (ignore errors if they weren't registered)
    pcall(doc.unregisterJSONFile, jsonPath1)
    pcall(doc.unregisterJSONFile, jsonPath2)
    os.remove(jsonPath1)
    os.remove(jsonPath2)
    os.remove(tmpDir)
end

-- ---------------------------------------------------------------------------
-- Test data
-- ---------------------------------------------------------------------------

-- File 1: "core" documentation
local coreJSON = json.encode({
    {
        name  = "hs._testmergemod",
        type  = "Module",
        desc  = "Original description",
        doc   = "Original doc text for merge test module.",
        items = {
            {
                name = "originalFunc",
                type = "Function",
                def  = "hs._testmergemod.originalFunc()",
                desc = "Only in core",
                doc  = "This function exists only in the core docs.",
            },
            {
                name      = "sharedFunc",
                type      = "Function",
                def       = "hs._testmergemod.sharedFunc()",
                desc      = "Shared function original desc",
                doc       = "Shared function original doc.",
                returns   = { "original_return_value" },
            },
        },
    },
})

-- File 2: "extension" documentation — supplements and overlaps with file 1
local extJSON = json.encode({
    {
        name  = "hs._testmergemod",
        type  = "Module",
        desc  = "",                           -- empty — should NOT overwrite
        doc   = "",                           -- empty — should NOT overwrite
        submodules = { "watcher" },           -- new field — should be filled in
        items = {
            {
                name = "newFunc",
                type = "Function",
                def  = "hs._testmergemod.newFunc()",
                desc = "Only in extension",
                doc  = "This function exists only in the extension docs.",
            },
            {
                name  = "sharedFunc",
                type  = "Function",
                def   = "hs._testmergemod.sharedFunc()",
                desc  = "",                   -- empty — should NOT overwrite
                doc   = "",                   -- empty — should NOT overwrite
                notes = { "Supplementary note from extension." },
            },
        },
    },
})

-- ---------------------------------------------------------------------------
-- Test functions
-- ---------------------------------------------------------------------------

function testMergeSetup()
    writeFile(jsonPath1, coreJSON)
    writeFile(jsonPath2, extJSON)

    local ok1, msg1 = doc.registerJSONFile(jsonPath1)
    assertTrue(ok1, "registerJSONFile for core should succeed: " .. tostring(msg1))

    local ok2, msg2 = doc.registerJSONFile(jsonPath2)
    assertTrue(ok2, "registerJSONFile for ext should succeed: " .. tostring(msg2))

    -- Trigger loading of registered files
    doc.help("") -- forces findUnloadedDocumentationFiles

    return success()
end

-- 1. Module-level: existing non-empty fields must NOT be overwritten by empty values
function testMergeModuleFieldsPreserved()
    local tree = libdocMT._documentationTreeObject()
    assertIsTable(tree, "documentation tree should be a table")

    local mod = tree["hs"]["_testmergemod"]
    assertIsTable(mod, "hs._testmergemod should exist in tree")
    assertIsTable(mod["__json__"], "module should have __json__")

    local j = mod["__json__"]
    assertIsEqual("Original description", j["desc"])
    assertIsEqual("Original doc text for merge test module.", j["doc"])

    return success()
end

-- 2. Module-level: missing fields should be filled in from the supplement
function testMergeModuleFieldsSupplemented()
    local tree = libdocMT._documentationTreeObject()
    local j = tree["hs"]["_testmergemod"]["__json__"]

    -- submodules was only in the extension file — should be present after merge
    assertIsTable(j["submodules"], "submodules should be filled in from extension")
    assertTrue(#j["submodules"] > 0, "submodules should not be empty")

    local found = false
    for _, v in ipairs(j["submodules"]) do
        if v == "watcher" then found = true end
    end
    assertTrue(found, "submodules should contain 'watcher'")

    return success()
end

-- 3. Item-level: original-only items must still be present (not dropped)
function testMergeOriginalItemPreserved()
    local helpText = rawHelp("hs._testmergemod.originalFunc")
    assertIsString(helpText, "help for originalFunc should return a string")
    assertTrue(helpText:find("Only in core") ~= nil,
        "originalFunc doc should contain 'Only in core', got: " .. helpText)

    return success()
end

-- 4. Item-level: new items from extension must be appended (not replacing originals)
function testMergeNewItemAppended()
    local helpText = rawHelp("hs._testmergemod.newFunc")
    assertIsString(helpText, "help for newFunc should return a string")
    assertTrue(helpText:find("Only in extension") ~= nil,
        "newFunc doc should contain 'Only in extension', got: " .. helpText)

    return success()
end

-- 5. Item-level: shared item should keep original desc/doc and gain supplementary notes
function testMergeSharedItemMerged()
    local tree = libdocMT._documentationTreeObject()
    local itemNode = tree["hs"]["_testmergemod"]["sharedFunc"]
    assertIsTable(itemNode, "sharedFunc node should exist in tree")
    local j = itemNode["__json__"]
    assertIsTable(j, "sharedFunc should have __json__")

    -- Original non-empty fields preserved
    assertIsEqual("Shared function original desc", j["desc"])
    assertIsEqual("Shared function original doc.",  j["doc"])

    -- Supplementary field filled in
    assertIsTable(j["notes"], "sharedFunc should have notes after merge")
    assertTrue(#j["notes"] > 0, "notes should not be empty")

    local found = false
    for _, v in ipairs(j["notes"]) do
        if type(v) == "string" and v:find("Supplementary note") then found = true end
    end
    assertTrue(found, "notes should contain 'Supplementary note from extension.'")

    -- Original returns preserved
    assertIsTable(j["returns"], "sharedFunc should have returns")
    assertTrue(#j["returns"] > 0, "returns should not be empty")

    return success()
end

-- 6. Module-level: the items array inside __json__ should contain all merged items
function testMergeItemsArrayComplete()
    local tree = libdocMT._documentationTreeObject()
    local j = tree["hs"]["_testmergemod"]["__json__"]
    local items = j["items"]
    assertIsTable(items, "items array should exist")

    local names = {}
    for _, item in ipairs(items) do
        if type(item) == "table" and item["name"] then
            names[item["name"]] = true
        end
    end

    assertTrue(names["originalFunc"], "items should include originalFunc")
    assertTrue(names["sharedFunc"],   "items should include sharedFunc")
    assertTrue(names["newFunc"],      "items should include newFunc")

    return success()
end

-- 7. Malformed entry tolerance: a bad entry in one file must not break the rest
function testMergeMalformedEntryTolerance()
    -- Write a third file with a malformed entry mixed in
    local badPath = tmpDir .. "/merge_test_bad.json"
    local badJSON = json.encode({
        "not_a_dict",                         -- malformed: not a dict
        { name = "hs._testmergeother",       -- valid module
          type = "Module",
          desc = "Other module",
          doc  = "Other module doc.",
          items = {} },
        { no_name_key = true },               -- malformed: missing name
    })
    writeFile(badPath, badJSON)

    local ok, msg = doc.registerJSONFile(badPath)
    assertTrue(ok, "registerJSONFile for bad file should succeed (registration is lazy): " .. tostring(msg))

    -- Force load
    doc.help("")

    -- The valid module should still be registered
    local tree = libdocMT._documentationTreeObject()
    local other = tree["hs"]["_testmergeother"]
    assertIsTable(other, "hs._testmergeother should exist despite malformed siblings")
    assertIsEqual("Other module doc.", other["__json__"]["doc"])

    -- Cleanup
    pcall(doc.unregisterJSONFile, badPath)
    os.remove(badPath)

    return success()
end

-- 8. Cleanup test (runs last alphabetically — cleanup and verify no residue)
function testZMergeCleanup()
    cleanup()
    return success()
end
