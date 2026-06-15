//
//  HSlocationTests.m
//  Hammerspoon Tests
//
//  Regression tests for CLPlacemark -> Lua table conversion in hs.location.
//  Verifies that sparse/nil placemark fields do not crash the push helper
//  and that the synthesized addressDictionary is always a valid table.
//

#import "HSTestCase.h"
@import CoreLocation;

#pragma mark - Mock CLPlacemark Subclasses

// All properties return nil — simulates a placemark with no data at all.
@interface SparsePlacemark : CLPlacemark @end
@implementation SparsePlacemark
- (NSString *)name                   { return nil; }
- (NSString *)locality               { return nil; }
- (NSString *)country                { return nil; }
- (NSString *)ISOcountryCode         { return nil; }
- (NSString *)administrativeArea     { return nil; }
- (NSString *)subAdministrativeArea  { return nil; }
- (NSString *)subLocality            { return nil; }
- (NSString *)thoroughfare           { return nil; }
- (NSString *)subThoroughfare        { return nil; }
- (NSString *)postalCode             { return nil; }
- (CLLocation *)location             { return nil; }
- (CLRegion *)region                 { return nil; }
- (NSTimeZone *)timeZone             { return nil; }
- (NSString *)inlandWater            { return nil; }
- (NSString *)ocean                  { return nil; }
- (NSArray *)areasOfInterest         { return nil; }
@end

// All commonly-used properties are populated.
@interface FullPlacemark : CLPlacemark @end
@implementation FullPlacemark
- (NSString *)name                   { return @"Apple Park"; }
- (NSString *)locality               { return @"Cupertino"; }
- (NSString *)country                { return @"United States"; }
- (NSString *)ISOcountryCode         { return @"US"; }
- (NSString *)administrativeArea     { return @"CA"; }
- (NSString *)subAdministrativeArea  { return @"Santa Clara County"; }
- (NSString *)subLocality            { return nil; } // intentionally nil — realistic
- (NSString *)thoroughfare           { return @"Infinite Loop"; }
- (NSString *)subThoroughfare        { return @"1"; }
- (NSString *)postalCode             { return @"95014"; }
- (CLLocation *)location             { return nil; } // CLLocation requires designated init
- (CLRegion *)region                 { return nil; }
- (NSTimeZone *)timeZone             { return [NSTimeZone timeZoneWithName:@"America/Los_Angeles"]; }
- (NSString *)inlandWater            { return nil; }
- (NSString *)ocean                  { return nil; }
- (NSArray *)areasOfInterest         { return @[@"Apple Park"]; }
@end

// Only subThoroughfare (street number) set, no thoroughfare (street name).
// Also has country but no locality, no postal code, no admin area.
@interface PartialStreetPlacemark : CLPlacemark @end
@implementation PartialStreetPlacemark
- (NSString *)name                   { return @"Some Place"; }
- (NSString *)locality               { return nil; }
- (NSString *)country                { return @"United Kingdom"; }
- (NSString *)ISOcountryCode         { return @"GB"; }
- (NSString *)administrativeArea     { return nil; }
- (NSString *)subAdministrativeArea  { return nil; }
- (NSString *)subLocality            { return nil; }
- (NSString *)thoroughfare           { return nil; }
- (NSString *)subThoroughfare        { return @"42"; }
- (NSString *)postalCode             { return nil; }
- (CLLocation *)location             { return nil; }
- (CLRegion *)region                 { return nil; }
- (NSTimeZone *)timeZone             { return nil; }
- (NSString *)inlandWater            { return nil; }
- (NSString *)ocean                  { return nil; }
- (NSArray *)areasOfInterest         { return nil; }
@end

// Only thoroughfare (street name) set, no subThoroughfare (street number).
@interface StreetNameOnlyPlacemark : CLPlacemark @end
@implementation StreetNameOnlyPlacemark
- (NSString *)name                   { return nil; }
- (NSString *)locality               { return @"Berlin"; }
- (NSString *)country                { return @"Germany"; }
- (NSString *)ISOcountryCode         { return @"DE"; }
- (NSString *)administrativeArea     { return @"Berlin"; }
- (NSString *)subAdministrativeArea  { return nil; }
- (NSString *)subLocality            { return nil; }
- (NSString *)thoroughfare           { return @"Unter den Linden"; }
- (NSString *)subThoroughfare        { return nil; }
- (NSString *)postalCode             { return @"10117"; }
- (CLLocation *)location             { return nil; }
- (CLRegion *)region                 { return nil; }
- (NSTimeZone *)timeZone             { return nil; }
- (NSString *)inlandWater            { return nil; }
- (NSString *)ocean                  { return nil; }
- (NSArray *)areasOfInterest         { return nil; }
@end

#pragma mark - Test Class

@interface HSlocationTests : HSTestCase
@end

@implementation HSlocationTests

- (void)setUp {
    // Load test_location.lua which also requires hs.location, ensuring
    // pushCLPlacemark is registered with LuaSkin before our tests run.
    [super setUpWithRequire:@"test_location"];
}

- (void)tearDown {
    [super tearDown];
}

// Helper: push a mock CLPlacemark to Lua as a global variable
- (void)pushMockPlacemark:(CLPlacemark *)placemark asGlobal:(const char *)globalName {
    LuaSkin *skin = [LuaSkin sharedWithState:NULL];
    [skin pushNSObject:placemark];
    lua_setglobal(skin.L, globalName);
}

- (void)testSparsePlacemark {
    SparsePlacemark *placemark = [[SparsePlacemark alloc] init];
    [self pushMockPlacemark:placemark asGlobal:"_testPlacemark"];
    RUN_LUA_TEST();
}

- (void)testFullPlacemark {
    FullPlacemark *placemark = [[FullPlacemark alloc] init];
    [self pushMockPlacemark:placemark asGlobal:"_testPlacemark"];
    RUN_LUA_TEST();
}

- (void)testPartialStreetPlacemark {
    PartialStreetPlacemark *placemark = [[PartialStreetPlacemark alloc] init];
    [self pushMockPlacemark:placemark asGlobal:"_testPlacemark"];
    RUN_LUA_TEST();
}

- (void)testStreetNameOnlyPlacemark {
    StreetNameOnlyPlacemark *placemark = [[StreetNameOnlyPlacemark alloc] init];
    [self pushMockPlacemark:placemark asGlobal:"_testPlacemark"];
    RUN_LUA_TEST();
}

@end
