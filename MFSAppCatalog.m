#import "MFSAppCatalog.h"
#import "CoreServices.h"
#import <limits.h>

@interface LSApplicationProxy (MFSCatalogMetadata)
- (NSString *)shortVersionString;
- (NSNumber *)externalVersionIdentifier;
- (NSNumber *)itemID;
@end

@interface UIImage (MFSCatalogIcon)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)identifier format:(int)format scale:(CGFloat)scale;
@end

static NSString *const MFS_LOOKUP_URL = @"https://itunes.apple.com/lookup";
static NSString *const MFS_HISTORY_URL = @"https://apis.bilin.eu.org/history/";
static const NSUInteger MFS_USER_APPLICATION_TYPE = 0;
static const int MFS_SMALL_ICON_FORMAT = 2;
static const NSUInteger MFS_ICON_CACHE_LIMIT = 128;

typedef NS_ENUM(NSInteger, MFSCatalogErrorCode) {
    MFSCatalogErrorRequest = 1,
    MFSCatalogErrorInvalidResponse,
    MFSCatalogErrorNoResults,
    MFSCatalogErrorInvalidInput,
};

@implementation MFSInstalledApp
@end

static long long MFSParsePositiveID(NSString *digits)
{
    long long value = 0;
    for (NSUInteger index = 0; index < digits.length; index++) {
        unichar character = [digits characterAtIndex:index];
        if (character < '0' || character > '9') return 0;
        int digit = character - '0';
        if (value > (LLONG_MAX - digit) / 10) return 0;
        value = value * 10 + digit;
    }
    return value;
}

static long long MFSReadPositiveID(id value)
{
    if ([value isKindOfClass:NSNumber.class]) {
        if (CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return 0;
        return MFSParsePositiveID([value stringValue]);
    }
    return [value isKindOfClass:NSString.class] ? MFSParsePositiveID(value) : 0;
}

static MFSInstalledApp *MFSReadInstalledApp(LSApplicationProxy *proxy)
{
    NSString *bundleIdentifier = proxy.bundleIdentifier;
    if (!bundleIdentifier.length || !proxy.isInstalled || proxy.isPlaceholder) return nil;
    MFSInstalledApp *app = [MFSInstalledApp new];
    app.bundleIdentifier = bundleIdentifier;
    app.name = proxy.localizedName.length ? proxy.localizedName : bundleIdentifier;
    if ([(id)proxy respondsToSelector:@selector(shortVersionString)]) {
        app.installedVersion = [proxy shortVersionString];
    }
    if (!app.installedVersion.length && proxy.bundleURL.isFileURL) {
        NSURL *plistURL = [proxy.bundleURL URLByAppendingPathComponent:@"Info.plist"];
        id version = [NSDictionary dictionaryWithContentsOfURL:plistURL][@"CFBundleShortVersionString"];
        if ([version isKindOfClass:NSString.class]) app.installedVersion = version;
    }
    if ([(id)proxy respondsToSelector:@selector(externalVersionIdentifier)]) {
        long long versionID = MFSReadPositiveID([proxy externalVersionIdentifier]);
        if (versionID > 0) app.installedVersionID = @(versionID);
    }
    if ([(id)proxy respondsToSelector:@selector(itemID)]) {
        app.storeID = MFSReadPositiveID([proxy itemID]);
    }
    return app;
}

static NSError *MFSCatalogError(MFSCatalogErrorCode code, NSString *message, NSError *underlying)
{
    NSMutableDictionary *details = [@{NSLocalizedDescriptionKey: message} mutableCopy];
    if (underlying) details[NSUnderlyingErrorKey] = underlying;
    return [NSError errorWithDomain:@"MFSAppCatalog" code:code userInfo:details];
}

static void MFSLoadJSON(NSURL *url, void (^completion)(NSDictionary *, NSError *))
{
    NSURLSessionDataTask *task = [NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
        if (error || !http || http.statusCode < 200 || http.statusCode >= 300) {
            NSString *message = error || !http ? @"商店查询失败，请检查网络连接后重试。" : [NSString stringWithFormat:@"商店查询失败（HTTP %ld）。", (long)http.statusCode];
            completion(nil, MFSCatalogError(MFSCatalogErrorRequest, message, error));
            return;
        }
        NSError *jsonError = nil;
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError] : nil;
        if (![json isKindOfClass:NSDictionary.class]) {
            completion(nil, MFSCatalogError(MFSCatalogErrorInvalidResponse, @"服务器返回的数据格式有误。", jsonError));
            return;
        }
        completion(json, nil);
    }];
    [task resume];
}

static long long MFSLookupStoreID(id results, NSString *bundleIdentifier)
{
    if (![results isKindOfClass:NSArray.class]) return 0;
    for (id entry in results) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        if (![bundleIdentifier isEqual:entry[@"bundleId"]]) continue;
        long long storeID = MFSReadPositiveID(entry[@"trackId"]);
        if (storeID > 0) return storeID;
    }
    return 0;
}

static NSArray<NSDictionary *> *MFSReadVersions(id data)
{
    if (![data isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSDictionary *> *versions = [NSMutableArray array];
    for (id entry in data) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        if (MFSReadPositiveID(entry[@"external_identifier"]) == 0) continue;
        [versions addObject:entry];
    }
    return [versions copy];
}

@implementation MFSAppCatalog

+ (void)loadInstalledApps:(void (^)(NSArray<MFSInstalledApp *> *))completion
{
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableArray<MFSInstalledApp *> *apps = [NSMutableArray array];
        LSApplicationWorkspace *workspace = [LSApplicationWorkspace defaultWorkspace];
        if ([workspace respondsToSelector:@selector(enumerateApplicationsOfType:block:)]) {
            [workspace enumerateApplicationsOfType:MFS_USER_APPLICATION_TYPE block:^(LSApplicationProxy *proxy) {
                MFSInstalledApp *app = MFSReadInstalledApp(proxy);
                if (app) [apps addObject:app];
            }];
        }
        NSArray<MFSInstalledApp *> *sortedApps = [apps sortedArrayUsingComparator:^NSComparisonResult(MFSInstalledApp *first, MFSInstalledApp *second) {
            NSComparisonResult nameOrder = [first.name localizedStandardCompare:second.name];
            return nameOrder == NSOrderedSame ? [first.bundleIdentifier compare:second.bundleIdentifier] : nameOrder;
        }];
        dispatch_async(dispatch_get_main_queue(), ^{ completion(sortedApps); });
    });
}

+ (void)loadIconForApp:(MFSInstalledApp *)app completion:(void (^)(UIImage *))completion
{
    NSString *identifier = app.bundleIdentifier;
    dispatch_async(dispatch_get_main_queue(), ^{
        static NSCache<NSString *, UIImage *> *iconCache;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            iconCache = [NSCache new];
            iconCache.countLimit = MFS_ICON_CACHE_LIMIT;
        });
        if (!identifier.length || ![UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) {
            completion(nil);
            return;
        }
        UIImage *icon = [iconCache objectForKey:identifier];
        if (!icon) {
            icon = [UIImage _applicationIconImageForBundleIdentifier:identifier format:MFS_SMALL_ICON_FORMAT scale:UIScreen.mainScreen.scale];
            if (icon) [iconCache setObject:icon forKey:identifier];
        }
        completion(icon);
    });
}

+ (void)resolveStoreIDForApp:(MFSInstalledApp *)app completion:(void (^)(long long, NSError *))completion
{
    if (app.storeID > 0) {
        long long storeID = app.storeID;
        dispatch_async(dispatch_get_main_queue(), ^{ completion(storeID, nil); });
        return;
    }
    NSString *bundleIdentifier = app.bundleIdentifier;
    if (!bundleIdentifier.length) {
        NSError *error = MFSCatalogError(MFSCatalogErrorInvalidInput, @"应用缺少包标识符。", nil);
        dispatch_async(dispatch_get_main_queue(), ^{ completion(0, error); });
        return;
    }
    NSURLComponents *lookup = [NSURLComponents componentsWithString:MFS_LOOKUP_URL];
    lookup.queryItems = @[[NSURLQueryItem queryItemWithName:@"bundleId" value:bundleIdentifier],
                          [NSURLQueryItem queryItemWithName:@"limit" value:@"1"],
                          [NSURLQueryItem queryItemWithName:@"media" value:@"software"]];
    MFSLoadJSON(lookup.URL, ^(NSDictionary *json, NSError *requestError) {
        long long storeID = MFSLookupStoreID(json[@"results"], bundleIdentifier);
        NSError *error = requestError;
        if (storeID == 0 && !error) {
            error = MFSCatalogError(MFSCatalogErrorNoResults, @"在 App Store 中未找到这个应用。", nil);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (storeID > 0) app.storeID = storeID;
            completion(storeID, error);
        });
    });
}

+ (void)loadVersionsForStoreID:(long long)storeID completion:(void (^)(NSArray<NSDictionary *> *, NSError *))completion
{
    if (storeID <= 0) {
        NSError *error = MFSCatalogError(MFSCatalogErrorInvalidInput, @"请输入有效的 App Store 编号。", nil);
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, error); });
        return;
    }
    NSURL *url = [NSURL URLWithString:[MFS_HISTORY_URL stringByAppendingFormat:@"%lld", storeID]];
    MFSLoadJSON(url, ^(NSDictionary *json, NSError *requestError) {
        NSArray<NSDictionary *> *versions = MFSReadVersions(json[@"data"]);
        NSError *error = requestError;
        if (versions.count == 0 && !error) {
            error = MFSCatalogError(MFSCatalogErrorNoResults, @"未找到这个应用的历史版本。", nil);
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(error ? nil : versions, error); });
    });
}

+ (long long)storeIDFromInput:(NSString *)input
{
    NSString *trimmed = [input stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    long long numericID = MFSParsePositiveID(trimmed);
    if (numericID > 0) return numericID;
    if ([trimmed rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound ||
        [trimmed containsString:@"\\"]) return 0;
    NSURLComponents *link = [NSURLComponents componentsWithString:trimmed];
    if (!link || link.user || link.password || link.port) return 0;
    NSString *scheme = link.scheme.lowercaseString;
    NSString *host = link.percentEncodedHost.lowercaseString;
    if (![scheme isEqualToString:@"https"] && ![scheme isEqualToString:@"http"]) return 0;
    if (![host isEqualToString:@"apps.apple.com"] && ![host isEqualToString:@"itunes.apple.com"]) return 0;
    NSString *path = link.percentEncodedPath;
    NSString *pattern = @"\\A/(?:[A-Za-z]{2}/)?app/(?:[^/]+/)?id([0-9]+)\\z";
    NSRegularExpression *appPath = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
    NSTextCheckingResult *match = [appPath firstMatchInString:path options:0 range:NSMakeRange(0, path.length)];
    return match ? MFSParsePositiveID([path substringWithRange:[match rangeAtIndex:1]]) : 0;
}

@end
