-- Regression tests for CLPlacemark -> Lua table conversion.
-- Loaded by HSlocationTests.m via setUpWithRequire:@"test_location".
-- Each function below corresponds to an Objective-C test method of the same name.

require("hs.location")

-- Helper: count the number of keys in a table (non-recursive)
local function tableKeyCount(t)
    if type(t) ~= "table" then return -1 end
    local count = 0
    for _ in pairs(t) do count = count + 1 end
    return count
end

-- =====================================================================
-- testSparsePlacemark
-- Mock: all CLPlacemark properties return nil.
-- The push helper must NOT crash, and addressDictionary must be a valid
-- (possibly empty) table.
-- =====================================================================
function testSparsePlacemark()
    local pm = _testPlacemark
    _testPlacemark = nil

    -- The result must be a table
    assertIsEqual("table", type(pm))

    -- addressDictionary must always be a table, even when every field is nil
    assertIsEqual("table", type(pm.addressDictionary))
    assertIsEqual(0, tableKeyCount(pm.addressDictionary))

    -- All top-level address fields should be nil (reading nil must not crash)
    assertIsNil(pm.name)
    assertIsNil(pm.country)
    assertIsNil(pm.countryCode)
    assertIsNil(pm.postalCode)
    assertIsNil(pm.administrativeArea)
    assertIsNil(pm.subAdministrativeArea)
    assertIsNil(pm.locality)
    assertIsNil(pm.subLocality)
    assertIsNil(pm.thoroughfare)
    assertIsNil(pm.subThoroughfare)
    assertIsNil(pm.region)
    assertIsNil(pm.timeZone)
    assertIsNil(pm.inlandWater)
    assertIsNil(pm.ocean)
    assertIsNil(pm.location)

    -- areasOfInterest: nil is acceptable; an empty table is also fine
    assertTrue(pm.areasOfInterest == nil or type(pm.areasOfInterest) == "table")

    return success()
end

-- =====================================================================
-- testFullPlacemark
-- Mock: all commonly-used properties populated.
-- Verifies the addressDictionary mirrors the legacy key names and that
-- Street / FormattedAddressLines are synthesized correctly.
-- =====================================================================
function testFullPlacemark()
    local pm = _testPlacemark
    _testPlacemark = nil

    assertIsEqual("table", type(pm))

    -- Top-level fields
    assertIsEqual("Apple Park",          pm.name)
    assertIsEqual("Cupertino",           pm.locality)
    assertIsEqual("United States",       pm.country)
    assertIsEqual("US",                  pm.countryCode)
    assertIsEqual("CA",                  pm.administrativeArea)
    assertIsEqual("Santa Clara County",  pm.subAdministrativeArea)
    assertIsEqual("Infinite Loop",       pm.thoroughfare)
    assertIsEqual("1",                   pm.subThoroughfare)
    assertIsEqual("95014",               pm.postalCode)

    -- addressDictionary: legacy key names
    local addr = pm.addressDictionary
    assertIsEqual("table", type(addr))
    assertIsEqual("Apple Park",          addr.Name)
    assertIsEqual("Cupertino",           addr.City)
    assertIsEqual("United States",       addr.Country)
    assertIsEqual("US",                  addr.CountryCode)
    assertIsEqual("CA",                  addr.State)
    assertIsEqual("Santa Clara County",  addr.SubAdministrativeArea)
    assertIsEqual("Infinite Loop",       addr.Thoroughfare)
    assertIsEqual("1",                   addr.SubThoroughfare)
    assertIsEqual("95014",               addr.ZIP)

    -- Street = subThoroughfare + " " + thoroughfare
    assertIsEqual("1 Infinite Loop", addr.Street)

    -- FormattedAddressLines: non-empty array of non-nil components
    assertIsEqual("table", type(addr.FormattedAddressLines))
    assertTrue(#addr.FormattedAddressLines > 0)

    -- The first entry should be the placemark name
    assertIsEqual("Apple Park", addr.FormattedAddressLines[1])

    return success()
end

-- =====================================================================
-- testPartialStreetPlacemark
-- Mock: subThoroughfare = "42", thoroughfare = nil, locality = nil,
--       postalCode = nil, administrativeArea = nil.
-- Street should be "42" (no trailing space, no "(null)").
-- =====================================================================
function testPartialStreetPlacemark()
    local pm = _testPlacemark
    _testPlacemark = nil

    assertIsEqual("table", type(pm))

    -- Fields that should be present
    assertIsEqual("Some Place",      pm.name)
    assertIsEqual("United Kingdom",  pm.country)
    assertIsEqual("GB",              pm.countryCode)
    assertIsEqual("42",              pm.subThoroughfare)

    -- Fields that should be nil
    assertIsNil(pm.thoroughfare)
    assertIsNil(pm.locality)
    assertIsNil(pm.postalCode)
    assertIsNil(pm.administrativeArea)

    local addr = pm.addressDictionary
    assertIsEqual("table", type(addr))

    -- Street: only subThoroughfare, no thoroughfare — must be "42" exactly
    assertIsEqual("42", addr.Street)
    assertIsEqual("42", addr.SubThoroughfare)

    -- Keys whose source was nil must be absent
    assertIsNil(addr.Thoroughfare)
    assertIsNil(addr.City)
    assertIsNil(addr.State)
    assertIsNil(addr.ZIP)

    -- FormattedAddressLines should contain only the name (locality,
    -- postalCode, and administrativeArea are all nil)
    assertIsEqual("table", type(addr.FormattedAddressLines))
    assertIsEqual(1, #addr.FormattedAddressLines)
    assertIsEqual("Some Place", addr.FormattedAddressLines[1])

    return success()
end

-- =====================================================================
-- testStreetNameOnlyPlacemark
-- Mock: thoroughfare = "Unter den Linden", subThoroughfare = nil,
--       name = nil, locality = "Berlin", postalCode = "10117",
--       administrativeArea = "Berlin".
-- Street should be "Unter den Linden" (no leading space, no "(null)").
-- =====================================================================
function testStreetNameOnlyPlacemark()
    local pm = _testPlacemark
    _testPlacemark = nil

    assertIsEqual("table", type(pm))

    -- name is nil for this mock
    assertIsNil(pm.name)

    assertIsEqual("Berlin",              pm.locality)
    assertIsEqual("Germany",             pm.country)
    assertIsEqual("DE",                  pm.countryCode)
    assertIsEqual("Berlin",              pm.administrativeArea)
    assertIsEqual("Unter den Linden",    pm.thoroughfare)
    assertIsEqual("10117",               pm.postalCode)
    assertIsNil(pm.subThoroughfare)

    local addr = pm.addressDictionary
    assertIsEqual("table", type(addr))

    -- Street: only thoroughfare, no subThoroughfare
    assertIsEqual("Unter den Linden", addr.Street)
    assertIsEqual("Unter den Linden", addr.Thoroughfare)
    assertIsNil(addr.SubThoroughfare)

    -- Name was nil, so it must not appear in addressDictionary
    assertIsNil(addr.Name)

    assertIsEqual("Berlin", addr.City)
    assertIsEqual("Berlin", addr.State)
    assertIsEqual("10117",  addr.ZIP)

    -- FormattedAddressLines: name is nil so excluded;
    -- should have locality, postalCode, administrativeArea
    assertIsEqual("table", type(addr.FormattedAddressLines))
    assertIsEqual(3, #addr.FormattedAddressLines)
    assertIsEqual("Berlin",  addr.FormattedAddressLines[1])
    assertIsEqual("10117",   addr.FormattedAddressLines[2])
    assertIsEqual("Berlin",  addr.FormattedAddressLines[3])

    return success()
end
