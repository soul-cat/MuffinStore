#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFSInstalledApp : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy, nullable) NSString *installedVersion;
@property (nonatomic, strong, nullable) NSNumber *installedVersionID;
@property (nonatomic) long long storeID;
@end

@interface MFSAppCatalog : NSObject
+ (void)loadInstalledApps:(void (^)(NSArray<MFSInstalledApp *> *apps))completion;
+ (void)loadIconForApp:(MFSInstalledApp *)app completion:(void (^)(UIImage * _Nullable icon))completion;
+ (void)resolveStoreIDForApp:(MFSInstalledApp *)app completion:(void (^)(long long storeID, NSError * _Nullable error))completion;
+ (void)loadVersionsForStoreID:(long long)storeID completion:(void (^)(NSArray<NSDictionary *> * _Nullable versions, NSError * _Nullable error))completion;
+ (long long)storeIDFromInput:(NSString *)input;
@end

NS_ASSUME_NONNULL_END
