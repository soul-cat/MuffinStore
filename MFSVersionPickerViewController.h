#import <UIKit/UIKit.h>

typedef void (^MFSVersionPickerCompletion)(NSDictionary *selectedVersion);

@interface MFSVersionPickerViewController : UITableViewController

@property (nonatomic, copy) void (^onRetry)(void);

- (instancetype)initWithAppName:(NSString *)appName
               installedVersion:(NSString *)installedVersion
             installedVersionID:(NSString *)installedVersionID
                      completion:(MFSVersionPickerCompletion)completion;
- (void)updateVersions:(NSArray *)versions;
- (void)showLoadingError:(NSString *)message;

@end
