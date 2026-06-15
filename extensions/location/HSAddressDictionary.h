#import <Foundation/Foundation.h>

// Builds the equivalent of the (now deprecated) -[CLPlacemark addressDictionary] from a placemark's
// individual properties.
//
// We assemble this ourselves -- rather than calling the deprecated property -- so the module no
// longer depends on API that Apple may remove. Just as importantly, it is assembled nil-safely:
// a reverse-geocode result is frequently sparse (a missing house number, an unknown country, an
// ocean fix with almost nothing populated), and an Objective-C dictionary/array literal throws as
// soon as any value is nil. Here, every component is checked first, so:
//
//   * a missing component is simply omitted from the dictionary (it never appears as nil/NSNull,
//     and never as the literal text "(null)"), and
//   * the returned dictionary is always safe to hand to -[LuaSkin pushNSObject:] -- it contains no
//     nil or NSNull values -- so converting it to a Lua table can never crash.
//
// The keys mirror those the old addressDictionary provided (City, Country, CountryCode,
// FormattedAddressLines, Name, State, Street, SubAdministrativeArea, SubLocality, SubThoroughfare,
// Thoroughfare, ZIP) so existing Lua scripts keep working; only the keys whose values are actually
// present are included.
//
// Composite fields are assembled with one explicit, region-independent rule each, so the shape of
// the result is predictable rather than "however the format string happened to render":
//
//   * "Street"                -- subThoroughfare (house number) and thoroughfare (street name)
//                                joined by a single space, each part included only when present.
//                                This yields "123 Main Street", "123", or "Main Street" -- never
//                                "(null) Main Street", "123 (null)", nor a stray leading/trailing
//                                space.
//   * "FormattedAddressLines" -- the ordered list [Name, City/locality, ZIP/postalCode,
//                                State/administrativeArea], with each line included only when
//                                present. Same ordering regardless of which lines are missing.
static inline NSDictionary *HSAddressDictionaryFromPlacemarkComponents(NSString *name,
                                                                       NSString *subThoroughfare,
                                                                       NSString *thoroughfare,
                                                                       NSString *locality,
                                                                       NSString *subLocality,
                                                                       NSString *administrativeArea,
                                                                       NSString *subAdministrativeArea,
                                                                       NSString *country,
                                                                       NSString *ISOcountryCode,
                                                                       NSString *postalCode) {
    NSMutableDictionary *addressDictionary = [NSMutableDictionary dictionary] ;

    // Only ever store a key when its value is a non-empty string. This single rule is what keeps a
    // sparse placemark from either crashing or polluting the table with empty/"(null)" values.
    void (^setIfPresent)(NSString *, NSString *) = ^(NSString *key, NSString *value) {
        if (value.length > 0) addressDictionary[key] = value ;
    } ;

    setIfPresent(@"Name", name) ;
    setIfPresent(@"City", locality) ;
    setIfPresent(@"SubLocality", subLocality) ;
    setIfPresent(@"State", administrativeArea) ;
    setIfPresent(@"SubAdministrativeArea", subAdministrativeArea) ;
    setIfPresent(@"Country", country) ;
    setIfPresent(@"CountryCode", ISOcountryCode) ;
    setIfPresent(@"ZIP", postalCode) ;
    setIfPresent(@"SubThoroughfare", subThoroughfare) ;
    setIfPresent(@"Thoroughfare", thoroughfare) ;

    // Composite: "Street" == house number + street name, each included only when present.
    NSMutableArray *streetParts = [NSMutableArray array] ;
    if (subThoroughfare.length > 0) [streetParts addObject:subThoroughfare] ;
    if (thoroughfare.length > 0)    [streetParts addObject:thoroughfare] ;
    if (streetParts.count > 0) {
        addressDictionary[@"Street"] = [streetParts componentsJoinedByString:@" "] ;
    }

    // Composite: "FormattedAddressLines" == ordered, present-only [Name, City, ZIP, State].
    NSMutableArray *formattedAddressLines = [NSMutableArray array] ;
    if (name.length > 0)               [formattedAddressLines addObject:name] ;
    if (locality.length > 0)           [formattedAddressLines addObject:locality] ;
    if (postalCode.length > 0)         [formattedAddressLines addObject:postalCode] ;
    if (administrativeArea.length > 0) [formattedAddressLines addObject:administrativeArea] ;
    if (formattedAddressLines.count > 0) {
        addressDictionary[@"FormattedAddressLines"] = formattedAddressLines ;
    }

    return addressDictionary ;
}
