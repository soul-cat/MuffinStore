#import "MFSVersionPickerViewController.h"

static NSString *const VERSION_KEY = @"bundle_version";
static NSString *const ID_KEY = @"external_identifier";
static NSString *const DATE_KEY = @"created_at";
static NSString *const SIZE_KEY = @"size";
static NSString *const UNKNOWN_YEAR = @"记录年份未知";
static NSString *const CELL_IDENTIFIER = @"VersionCell";

typedef NS_ENUM(NSUInteger, MFSVersionPickerState) {
    MFSVersionPickerLoading,
    MFSVersionPickerLoaded,
    MFSVersionPickerFailed,
};

static NSString *MFSStringValue(id value)
{
    if ([value isKindOfClass:NSString.class]) return value;
    if ([value isKindOfClass:NSNumber.class]) return [value stringValue];
    return @"";
}

static NSNumber *MFSPositiveInteger(NSString *text)
{
    NSScanner *scanner = [NSScanner scannerWithString:text];
    scanner.charactersToBeSkipped = nil;
    long long value;
    if ([text rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location != NSNotFound) return nil;
    if (![scanner scanLongLong:&value] || !scanner.isAtEnd || value <= 0) return nil;
    NSNumber *number = @(value);
    return [number.stringValue isEqualToString:text] ? number : nil;
}

@interface MFSVersionPickerViewController () <UISearchResultsUpdating, UIPopoverPresentationControllerDelegate>
@property (nonatomic, copy) MFSVersionPickerCompletion completionHandler;
@property (nonatomic, copy) NSString *appName;
@property (nonatomic, copy) NSString *installedVersion;
@property (nonatomic, copy) NSString *installedVersionID;
@property (nonatomic, copy) NSString *loadingError;
@property (nonatomic) MFSVersionPickerState state;
@property (nonatomic, copy) NSArray<NSDictionary *> *versions;
@property (nonatomic, copy) NSArray<NSString *> *years;
@property (nonatomic, copy) NSDictionary<NSString *, NSArray<NSDictionary *> *> *groups;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) UILabel *countLabel;
@end

@implementation MFSVersionPickerViewController

- (instancetype)initWithAppName:(NSString *)appName
               installedVersion:(NSString *)installedVersion
             installedVersionID:(NSString *)installedVersionID
                      completion:(MFSVersionPickerCompletion)completion
{
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _appName = [appName copy];
        _installedVersion = [installedVersion copy];
        _installedVersionID = [installedVersionID copy];
        _completionHandler = [completion copy];
        _state = MFSVersionPickerLoading;
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    [self configureTitle];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"取消" style:UIBarButtonItemStylePlain target:self action:@selector(handleClose)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"输入 ID" style:UIBarButtonItemStylePlain target:self action:@selector(handleManualEntry)];
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.hidesNavigationBarDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"搜索版本号或版本 ID";
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    [self refreshVersions];
}

- (void)configureTitle
{
    UILabel *name = [UILabel new];
    name.text = self.appName.length ? self.appName : @"应用";
    name.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    name.adjustsFontForContentSizeCategory = YES;
    name.textAlignment = NSTextAlignmentCenter;
    name.accessibilityTraits |= UIAccessibilityTraitHeader;
    self.countLabel = [UILabel new];
    self.countLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    self.countLabel.adjustsFontForContentSizeCategory = YES;
    self.countLabel.textColor = UIColor.secondaryLabelColor;
    self.countLabel.textAlignment = NSTextAlignmentCenter;
    UIStackView *titleView = [[UIStackView alloc] initWithArrangedSubviews:@[name, self.countLabel]];
    titleView.axis = UILayoutConstraintAxisVertical;
    self.navigationItem.titleView = titleView;
}

- (void)updateVersions:(NSArray *)versions
{
    self.versions = versions;
    self.state = MFSVersionPickerLoaded;
    if (self.isViewLoaded) [self refreshVersions];
}

- (void)showLoadingError:(NSString *)message
{
    self.loadingError = message;
    self.state = MFSVersionPickerFailed;
    if (self.isViewLoaded) [self refreshVersions];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController
{
    [self refreshVersions];
}

- (NSString *)recordDateForVersion:(NSDictionary *)version
{
    return MFSStringValue(version[DATE_KEY]);
}

- (NSString *)recordYearForVersion:(NSDictionary *)version
{
    NSString *date = [self recordDateForVersion:version];
    NSRange yearRange = [date rangeOfString:@"^[0-9]{4}(?=[-/])" options:NSRegularExpressionSearch];
    return yearRange.location == NSNotFound ? UNKNOWN_YEAR : [date substringWithRange:yearRange];
}

- (void)refreshVersions
{
    NSString *query = [self.searchController.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableDictionary<NSString *, NSMutableArray<NSDictionary *> *> *groups = [NSMutableDictionary dictionary];
    NSUInteger total = 0;
    if (self.state == MFSVersionPickerLoaded) {
        for (NSDictionary *version in self.versions) {
            if (![version isKindOfClass:NSDictionary.class]) continue;
            NSString *externalID = MFSStringValue(version[ID_KEY]);
            NSString *versionLabel = MFSStringValue(version[VERSION_KEY]);
            if (!MFSPositiveInteger(externalID)) continue;
            total++;
            if (query.length && ![externalID localizedCaseInsensitiveContainsString:query] &&
                ![versionLabel localizedCaseInsensitiveContainsString:query]) continue;
            NSString *year = [self recordYearForVersion:version];
            if (!groups[year]) groups[year] = [NSMutableArray array];
            [groups[year] addObject:version];
        }
    }
    NSMutableArray *years = [NSMutableArray arrayWithArray:groups.allKeys];
    [years removeObject:UNKNOWN_YEAR];
    [years sortUsingComparator:^NSComparisonResult(NSString *first, NSString *second) {
        return [second compare:first];
    }];
    if (groups[UNKNOWN_YEAR]) [years addObject:UNKNOWN_YEAR];
    self.countLabel.hidden = self.state != MFSVersionPickerLoaded;
    self.countLabel.text = [NSString stringWithFormat:@"共 %lu 个版本", (unsigned long)total];
    self.groups = groups;
    self.years = years;
    [self.tableView reloadData];
}

- (BOOL)isInstalledVersion:(NSDictionary *)version
{
    if (self.installedVersionID.length) return [self.installedVersionID isEqualToString:MFSStringValue(version[ID_KEY])];
    return self.installedVersion.length && [self.installedVersion isEqualToString:MFSStringValue(version[VERSION_KEY])];
}

- (void)configureStatus:(UIListContentConfiguration *)content forCell:(UITableViewCell *)cell
{
    content.textProperties.color = UIColor.secondaryLabelColor;
    if (self.state == MFSVersionPickerLoading) {
        content.text = @"正在加载历史版本…";
        UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        [spinner startAnimating];
        cell.accessoryView = spinner;
    } else if (self.state == MFSVersionPickerFailed) {
        content.text = self.onRetry ? @"重试加载" : @"历史版本加载失败";
        content.secondaryText = self.loadingError.length ? self.loadingError : @"暂时无法获取历史版本。";
        if (self.onRetry) {
            content.textProperties.color = self.view.tintColor;
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            cell.accessibilityTraits |= UIAccessibilityTraitButton;
        }
    } else {
        content.text = self.searchController.searchBar.text.length ? @"没有匹配的历史版本" : @"暂无历史版本记录";
        content.secondaryText = @"可以手动输入版本 ID。";
    }
}

- (void)configureVersion:(NSDictionary *)version content:(UIListContentConfiguration *)content
{
    NSString *versionLabel = MFSStringValue(version[VERSION_KEY]);
    NSString *date = [self recordDateForVersion:version];
    NSNumber *bytes = MFSPositiveInteger(MFSStringValue(version[SIZE_KEY]));
    NSString *size = bytes ? [NSByteCountFormatter stringFromByteCount:bytes.longLongValue countStyle:NSByteCountFormatterCountStyleFile] : @"未知";
    content.text = versionLabel.length ? versionLabel : [NSString stringWithFormat:@"版本 ID %@", MFSStringValue(version[ID_KEY])];
    content.textProperties.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    content.secondaryText = [NSString stringWithFormat:@"%@  %@", date.length ? date : @"日期未知", size];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return MAX((NSUInteger)1, self.years.count);
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return self.years.count ? self.groups[self.years[section]].count : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section
{
    if (!self.years.count) return nil;
    NSString *year = self.years[section];
    return [year isEqualToString:UNKNOWN_YEAR] ? year : [year stringByAppendingString:@" 年"];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:CELL_IDENTIFIER];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:CELL_IDENTIFIER];
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.secondaryTextProperties.numberOfLines = 0;
    cell.accessoryView = nil;
    cell.selectedBackgroundView = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.accessibilityTraits &= ~UIAccessibilityTraitButton;
    if (self.years.count) {
        NSDictionary *version = self.groups[self.years[indexPath.section]][indexPath.row];
        [self configureVersion:version content:content];
        if ([self isInstalledVersion:version]) cell.accessoryView = [self installedBadge];
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.accessibilityTraits |= UIAccessibilityTraitButton;
        cell.selectedBackgroundView = [UIView new];
        cell.selectedBackgroundView.backgroundColor = [self.view.tintColor colorWithAlphaComponent:0.16];
    } else {
        [self configureStatus:content forCell:cell];
    }
    cell.contentConfiguration = content;
    return cell;
}

- (UILabel *)installedBadge
{
    UILabel *badge = [UILabel new];
    badge.text = @"  已安装  ";
    badge.accessibilityLabel = @"已安装";
    badge.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    badge.textColor = self.view.tintColor;
    badge.backgroundColor = [self.view.tintColor colorWithAlphaComponent:0.12];
    badge.layer.cornerRadius = 5;
    badge.clipsToBounds = YES;
    [badge sizeToFit];
    return badge;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (self.years.count) {
        NSDictionary *version = self.groups[self.years[indexPath.section]][indexPath.row];
        [self confirmVersion:version fromCell:[tableView cellForRowAtIndexPath:indexPath]];
        return;
    }
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.state == MFSVersionPickerFailed && self.onRetry) {
        self.state = MFSVersionPickerLoading;
        [self refreshVersions];
        self.onRetry();
    }
}

- (void)handleClose
{
    UIViewController *presenter = self.navigationController.presentingViewController ?: self.presentingViewController;
    [presenter dismissViewControllerAnimated:YES completion:nil];
}

- (void)finishWithVersion:(NSDictionary *)version
{
    UIViewController *presenter = self.navigationController.presentingViewController ?: self.presentingViewController;
    MFSVersionPickerCompletion completion = self.completionHandler;
    [presenter dismissViewControllerAnimated:YES completion:^{
        if (completion) completion(version);
    }];
}

- (void)presentPickerAlert:(UIAlertController *)alert
{
    UIViewController *presenter = self.searchController.presentingViewController ? self.searchController : self;
    [presenter presentViewController:alert animated:YES completion:nil];
}

- (void)clearSelectedVersion
{
    NSIndexPath *selection = self.tableView.indexPathForSelectedRow;
    if (selection) [self.tableView deselectRowAtIndexPath:selection animated:YES];
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController
{
    [self clearSelectedVersion];
}

- (void)confirmVersion:(NSDictionary *)version fromCell:(UITableViewCell *)cell
{
    NSString *label = MFSStringValue(version[VERSION_KEY]);
    if (!label.length) label = [NSString stringWithFormat:@"版本 ID %@", MFSStringValue(version[ID_KEY])];
    NSString *current = self.installedVersion;
    if (!current.length && self.installedVersionID.length) current = [NSString stringWithFormat:@"版本 ID %@", self.installedVersionID];
    NSString *message = current.length ? [NSString stringWithFormat:@"会覆盖当前安装的 %@。下载将在后台进行。", current] : @"当前安装版本未知。下载将在后台进行。";
    NSString *title = [NSString stringWithFormat:@"安装 %@ %@？", self.appName.length ? self.appName : @"应用", label];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleActionSheet];
    NSString *downloadTitle = [NSString stringWithFormat:@"下载 %@", label];
    [alert addAction:[UIAlertAction actionWithTitle:downloadTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction * __unused action) {
        [self finishWithVersion:version];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:^(UIAlertAction * __unused action) {
        [self clearSelectedVersion];
    }]];
    UIPopoverPresentationController *popover = alert.popoverPresentationController;
    popover.sourceView = cell;
    popover.sourceRect = cell.bounds;
    popover.delegate = self;
    [self presentPickerAlert:alert];
}

- (void)handleManualEntry
{
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"手动输入版本 ID" message:@"输入大于 0 的数字 ID，确认后下载对应版本。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"版本 ID";
        field.keyboardType = UIKeyboardTypeNumberPad;
    }];
    __weak UITextField *field = alert.textFields.firstObject;
    UIAlertAction *confirm = [UIAlertAction actionWithTitle:@"确认下载" style:UIAlertActionStyleDefault handler:^(UIAlertAction * __unused action) {
        NSNumber *externalID = MFSPositiveInteger(field.text ?: @"");
        if (externalID) [self finishWithVersion:@{ID_KEY: externalID}];
    }];
    confirm.enabled = NO;
    [field addAction:[UIAction actionWithHandler:^(UIAction * __unused action) {
        confirm.enabled = MFSPositiveInteger(field.text ?: @"") != nil;
    }] forControlEvents:UIControlEventEditingChanged];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:confirm];
    [self presentPickerAlert:alert];
}

@end
