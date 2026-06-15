// Standalone regression test for HSAddressDictionaryFromPlacemarkComponents (see HSAddressDictionary.h).
//
// This guards the fix that replaced the deprecated -[CLPlacemark addressDictionary] with our own
// nil-safe assembly. The earlier candidate code built the dictionary with @{...}/@[...] literals,
// which crash the instant any placemark field is nil -- exactly what happens with real, sparse
// reverse-geocode results. These cases feed deliberately sparse component sets and assert that:
//
//   * assembly never crashes,
//   * the returned dictionary is always safe to convert to a Lua table (no nil / NSNull values),
//   * composite fields ("Street", "FormattedAddressLines") follow one predictable rule regardless
//     of which parts are missing, and
//   * the fields that ARE present remain usable (correct values, expected keys).
//
// It depends only on Foundation, so it can be built and run without LuaSkin/CoreLocation/network:
//
//   clang -fobjc-arc -framework Foundation \
//       extensions/location/test_addressDictionary.m -o /tmp/test_addressDictionary
//   /tmp/test_addressDictionary

#import <Foundation/Foundation.h>
#import "HSAddressDictionary.h"

static int failures = 0 ;

#define CHECK(cond, ...) do { \
        if (cond) { \
            printf("    ok   - "); printf(__VA_ARGS__); printf("\n"); \
        } else { \
            printf("    FAIL - "); printf(__VA_ARGS__); printf("\n"); \
            failures++ ; \
        } \
    } while (0)

// Recursively verify there is nothing in the structure that would be unsafe to hand to
// -[LuaSkin pushNSObject:] -- i.e. no nil and no NSNull anywhere (the whole point of the fix).
static BOOL objectIsLuaSafe(id obj) {
    if (obj == nil) return NO ;
    if ([obj isKindOfClass:[NSNull class]]) return NO ;
    if ([obj isKindOfClass:[NSArray class]]) {
        for (id element in (NSArray *)obj) {
            if (!objectIsLuaSafe(element)) return NO ;
        }
    } else if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj ;
        for (id key in dict) {
            if (!objectIsLuaSafe(key) || !objectIsLuaSafe(dict[key])) return NO ;
        }
    }
    return YES ;
}

int main(void) {
    @autoreleasepool {
        // 1. Fully sparse placemark (every field nil) -- the worst case for the old literal code.
        printf("case: fully sparse placemark (all fields nil)\n");
        {
            NSDictionary *d = HSAddressDictionaryFromPlacemarkComponents(nil, nil, nil, nil, nil,
                                                                         nil, nil, nil, nil, nil) ;
            CHECK(d != nil, "returns a dictionary instead of crashing");
            CHECK([d isKindOfClass:[NSDictionary class]], "result is an NSDictionary");
            CHECK(d.count == 0, "no keys are present when no components exist");
            CHECK(objectIsLuaSafe(d), "safe to convert to a Lua table (no nil/NSNull)");
        }

        // 2. Missing country / region info, but street-level data present.
        printf("case: missing country and country code\n");
        {
            NSDictionary *d = HSAddressDictionaryFromPlacemarkComponents(@"Ferry Building", @"1",
                                                                         @"Market Street",
                                                                         @"San Francisco", nil,
                                                                         @"CA", nil,
                                                                         nil, nil, @"94111") ;
            CHECK(objectIsLuaSafe(d), "safe to convert to a Lua table (no nil/NSNull)");
            CHECK(d[@"Country"] == nil, "Country key omitted when country is nil");
            CHECK(d[@"CountryCode"] == nil, "CountryCode key omitted when ISO code is nil");
            CHECK([d[@"City"] isEqualToString:@"San Francisco"], "City still usable");
            CHECK([d[@"ZIP"] isEqualToString:@"94111"], "ZIP still usable");
            CHECK([d[@"Street"] isEqualToString:@"1 Market Street"], "Street assembled from number + name");
        }

        // 3. Empty house number (empty string, not nil) with a street name present.
        printf("case: empty street number, street name present\n");
        {
            NSDictionary *d = HSAddressDictionaryFromPlacemarkComponents(nil, @"", @"Main Street",
                                                                         nil, nil, nil, nil,
                                                                         nil, nil, nil) ;
            CHECK(objectIsLuaSafe(d), "safe to convert to a Lua table (no nil/NSNull)");
            CHECK([d[@"Street"] isEqualToString:@"Main Street"],
                  "Street is the name alone -- no leading space, no \"(null)\"");
            CHECK(d[@"SubThoroughfare"] == nil, "empty house number is omitted, not stored as \"\"");
        }

        // 4. Nil house number with a street name present (same expected Street as case 3).
        printf("case: nil street number, street name present\n");
        {
            NSDictionary *d = HSAddressDictionaryFromPlacemarkComponents(nil, nil, @"Main Street",
                                                                         nil, nil, nil, nil,
                                                                         nil, nil, nil) ;
            CHECK([d[@"Street"] isEqualToString:@"Main Street"], "Street is the street name alone");
        }

        // 5. House number present but no street name -- Street is the number alone.
        printf("case: house number present, no street name\n");
        {
            NSDictionary *d = HSAddressDictionaryFromPlacemarkComponents(nil, @"123", nil,
                                                                         nil, nil, nil, nil,
                                                                         nil, nil, nil) ;
            CHECK([d[@"Street"] isEqualToString:@"123"], "Street is the house number alone");
        }

        // 6. Neither street component -- no Street key at all (not "" and not "(null) (null)").
        printf("case: no street components at all\n");
        {
            NSDictionary *d = HSAddressDictionaryFromPlacemarkComponents(@"Pacific Ocean", nil, nil,
                                                                         nil, nil, nil, nil,
                                                                         nil, nil, nil) ;
            CHECK(objectIsLuaSafe(d), "safe to convert to a Lua table (no nil/NSNull)");
            CHECK(d[@"Street"] == nil, "Street key omitted entirely when no street parts exist");
            CHECK([d[@"Name"] isEqualToString:@"Pacific Ocean"], "Name still usable");
        }

        // 7. FormattedAddressLines keeps its order and skips only the missing lines.
        printf("case: partial FormattedAddressLines (locality missing)\n");
        {
            NSDictionary *d = HSAddressDictionaryFromPlacemarkComponents(@"Statue", nil, nil,
                                                                         nil /* locality */, nil,
                                                                         @"NY", nil,
                                                                         nil, nil, @"10004") ;
            NSArray *expected = @[ @"Statue", @"10004", @"NY" ] ; // Name, ZIP, State -- City skipped
            CHECK([d[@"FormattedAddressLines"] isEqualToArray:expected],
                  "FormattedAddressLines keeps order and drops only the missing line");
            CHECK(objectIsLuaSafe(d), "safe to convert to a Lua table (no nil/NSNull)");
        }

        // 8. Fully populated placemark -- everything present and correct.
        printf("case: fully populated placemark\n");
        {
            NSDictionary *d = HSAddressDictionaryFromPlacemarkComponents(@"Apple Park Visitor Center",
                                                                         @"10600", @"N Tantau Ave",
                                                                         @"Cupertino", @"Santa Clara County",
                                                                         @"CA", @"Santa Clara",
                                                                         @"United States", @"US", @"95014") ;
            CHECK(objectIsLuaSafe(d), "safe to convert to a Lua table (no nil/NSNull)");
            CHECK([d[@"Name"] isEqualToString:@"Apple Park Visitor Center"], "Name correct");
            CHECK([d[@"City"] isEqualToString:@"Cupertino"], "City correct");
            CHECK([d[@"State"] isEqualToString:@"CA"], "State correct");
            CHECK([d[@"Country"] isEqualToString:@"United States"], "Country correct");
            CHECK([d[@"CountryCode"] isEqualToString:@"US"], "CountryCode correct");
            CHECK([d[@"ZIP"] isEqualToString:@"95014"], "ZIP correct");
            CHECK([d[@"Street"] isEqualToString:@"10600 N Tantau Ave"], "Street correct (number + name)");
            NSArray *expected = @[ @"Apple Park Visitor Center", @"Cupertino", @"95014", @"CA" ] ;
            CHECK([d[@"FormattedAddressLines"] isEqualToArray:expected], "FormattedAddressLines correct");
        }

        printf("\n");
        if (failures == 0) {
            printf("ALL CHECKS PASSED\n");
        } else {
            printf("%d CHECK(S) FAILED\n", failures);
        }
    }
    return failures == 0 ? 0 : 1 ;
}
