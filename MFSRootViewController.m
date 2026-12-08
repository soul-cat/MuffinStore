#import "MFSRootViewController.h"
#import "MFSAppCatalog.h"
#import "MFSDownload.h"
#import "MFSSubmissionBanner.h"
#import "MFSVersionPickerViewController.h"

@interface MFSPasteButton : UIButton
@property (nonatomic, strong) CALayer *pillLayer;
@end

@implementation MFSPasteButton

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (!self.pillLayer) {
        self.pillLayer = [CALayer layer];
        [self.layer insertSublayer:self.pillLayer atIndex:0];
    }
    const CGFloat verticalInset = 7;
    CGRect pill = CGRectInset(self.bounds, 0, verticalInset);
    self.pillLayer.frame = pill;
    self.pillLayer.cornerRadius = CGRectGetHeight(pill) / 2;
    self.pillLayer.backgroundColor = [UIColor.systemBlueColor resolvedColorWithTraitCollection:self.traitCollection].CGColor;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsLayout];
}

@end

@interface MFSRootViewController () <UISearchResultsUpdating, UITextFieldDelegate>
@property NSArray<MFSInstalledApp *> *apps;
@property NSArray<MFSInstalledApp *> *visibleApps;
@property UITextField *linkField;
@property BOOL isResolving;
@property BOOL isSubmitting;
@property UIView *feedback;
@property (nonatomic, copy) NSString *submittedAppKey;
@property (nonatomic, copy) NSString *submittedVersionLabel;
@end

@implementation MFSRootViewController

- (instancetype)init
{
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"MuffinStore";
    self.view.tintColor = [UIColor systemBlueColor];
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    UISearchController *search = [[UISearchController alloc] initWithSearchResultsController:nil];
    search.searchBar.placeholder = @"搜索已安装的 App";
    search.searchResultsUpdater = self;
    search.obscuresBackgroundDuringPresentation = NO;
    self.navigationItem.searchController = search;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"info.circle"] style:UIBarButtonItemStylePlain
        target:self action:@selector(handleAbout)];
    self.navigationItem.rightBarButtonItem.accessibilityLabel = @"关于";
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshApps)
        name:UIApplicationWillEnterForegroundNotification object:nil];
    [self refreshApps];
}

- (void)refreshApps
{
    [MFSAppCatalog loadInstalledApps:^(NSArray<MFSInstalledApp *> *apps) {
        self.apps = apps;
        [self updateSearchResultsForSearchController:self.navigationItem.searchController];
    }];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)search
{
    NSString *query = [search.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    self.visibleApps = query.length ? [self.apps filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:
        ^BOOL(MFSInstalledApp *app, NSDictionary *bindings) {
            return [app.name localizedCaseInsensitiveContainsString:query] ||
                [app.bundleIdentifier localizedCaseInsensitiveContainsString:query];
        }]] : self.apps;
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return section == 0 ? !self.navigationItem.searchController.isActive : MAX(1, self.visibleApps.count);
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section
{
    if (section == 0 || !self.apps) { return nil; }
    UILabel *title = [self makeHomeCaption:@"已安装"];
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UILabel *count = [self makeHomeCaption:[NSString stringWithFormat:@"%lu 个", (unsigned long)self.visibleApps.count]];
    count.textAlignment = NSTextAlignmentRight;
    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[title, count]];
    header.layoutMarginsRelativeArrangement = YES;
    header.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(10, 20, 6, 20);
    return header;
}

- (UILabel *)makeHomeCaption:(NSString *)text
{
    UILabel *caption = [UILabel new];
    caption.text = text;
    caption.textColor = UIColor.secondaryLabelColor;
    caption.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    caption.adjustsFontForContentSizeCategory = YES;
    caption.numberOfLines = 0;
    return caption;
}

- (UIButton *)makePasteButton
{
    UIButton *button = [MFSPasteButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"粘贴" forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.contentEdgeInsets = UIEdgeInsetsMake(13, 12, 13, 12);
    return button;
}

- (UITableViewCell *)makeLinkCell
{
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UILabel *hint = [self makeHomeCaption:@"也可以直接输入数字 ID，例如 284882215"];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[[self makeLinkTitle], [self makeLinkInput], hint]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:stack];
    UILayoutGuide *margins = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[[stack.topAnchor constraintEqualToAnchor:margins.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:margins.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor]]];
    return cell;
}

- (UIView *)makeLinkTitle
{
    UILabel *title = [UILabel new];
    title.text = @"从 App Store 链接下载";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    title.adjustsFontForContentSizeCategory = YES;
    title.numberOfLines = 0;
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"link"]];
    icon.tintColor = UIColor.systemBlueColor;
    [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *heading = [[UIStackView alloc] initWithArrangedSubviews:@[icon, title]];
    heading.alignment = UIStackViewAlignmentCenter;
    heading.spacing = 8;
    return heading;
}

- (UIView *)makeLinkInput
{
    if (!self.linkField) { self.linkField = [self makeLinkField]; }
    UIButton *paste = [self makePasteButton];
    [paste addTarget:self action:@selector(handlePaste) forControlEvents:UIControlEventTouchUpInside];
    [paste setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [paste.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    UIStackView *input = [[UIStackView alloc] initWithArrangedSubviews:@[self.linkField, paste]];
    input.alignment = UIStackViewAlignmentCenter;
    input.spacing = 8;
    input.layoutMarginsRelativeArrangement = YES;
    input.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(4, 10, 4, 4);
    input.backgroundColor = UIColor.tertiarySystemFillColor;
    input.layer.cornerRadius = 12;
    return input;
}

- (UITextField *)makeLinkField
{
    UITextField *field = [UITextField new];
    field.placeholder = @"apps.apple.com/app/id…";
    field.accessibilityLabel = @"App Store 链接或数字 ID";
    [field setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    field.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    field.adjustsFontForContentSizeCategory = YES;
    field.keyboardType = UIKeyboardTypeURL;
    field.returnKeyType = UIReturnKeyGo;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    field.delegate = self;
    return field;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.section == 0) { return [self makeLinkCell]; }
    if (self.visibleApps.count == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.textLabel.text = !self.apps ? @"正在读取已安装的 App…" :
            (self.apps.count ? @"没有匹配的 App" : @"没有找到已安装的 App");
        cell.textLabel.textColor = UIColor.secondaryLabelColor;
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.adjustsFontForContentSizeCategory = YES;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    return [self appCellAtIndexPath:indexPath];
}

- (UITableViewCell *)appCellAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [self.tableView dequeueReusableCellWithIdentifier:@"App"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"App"];
    MFSInstalledApp *app = self.visibleApps[indexPath.row];
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = app.name;
    BOOL isSubmitted = self.submittedVersionLabel.length && [app.bundleIdentifier isEqualToString:self.submittedAppKey];
    content.secondaryText = isSubmitted ? [NSString stringWithFormat:@"%@ → %@", app.installedVersion ?: @"—", self.submittedVersionLabel] : app.installedVersion;
    content.image = [UIImage systemImageNamed:@"app.fill"];
    content.imageProperties.reservedLayoutSize = CGSizeMake(40, 40);
    content.imageProperties.maximumSize = CGSizeMake(40, 40);
    content.imageProperties.cornerRadius = 9;
    cell.contentConfiguration = content;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.accessibilityHint = @"查看历史版本";
    [MFSAppCatalog loadIconForApp:app completion:^(UIImage *icon) {
        NSIndexPath *current = [self.tableView indexPathForCell:cell];
        if (!icon || current.section != 1 || current.row >= self.visibleApps.count || self.visibleApps[current.row] != app) { return; }
        content.image = icon;
        cell.contentConfiguration = content;
    }];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1 || indexPath.row >= self.visibleApps.count || self.isResolving || self.isSubmitting) { return; }
    MFSInstalledApp *app = self.visibleApps[indexPath.row];
    [self openPickerForApp:app storeID:app.storeID];
}

- (void)handlePaste
{
    NSString *text = UIPasteboard.generalPasteboard.string;
    if (!text.length) { [self showMessage:@"剪贴板里没有文本" title:@"粘贴链接"]; return; }
    self.linkField.text = text;
    [self textFieldShouldReturn:self.linkField];
}

- (BOOL)textFieldShouldReturn:(UITextField *)field
{
    if (self.isResolving || self.isSubmitting) { return NO; }
    long long storeID = [MFSAppCatalog storeIDFromInput:field.text];
    if (storeID <= 0) {
        [self showMessage:@"请输入 App Store 链接或有效的数字 ID。" title:@"链接或 ID 无效"];
        return NO;
    }
    [field resignFirstResponder];
    [self openPickerForApp:nil storeID:storeID];
    return YES;
}

- (void)handleAbout
{
    NSString *version = NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"];
    [self showMessage:[NSString stringWithFormat:@"版本 %@\n由 Mineek 开发\n图标由 Carmen 设计\ngithub.com/mineek/MuffinStore", version ?: @""]
                title:@"MuffinStore"];
}

- (UIViewController *)activePresenter
{
    UIViewController *presenter = self.navigationController ?: self;
    while (presenter.presentedViewController && !presenter.presentedViewController.isBeingDismissed) {
        presenter = presenter.presentedViewController;
    }
    return presenter;
}

- (void)showMessage:(NSString *)message title:(NSString *)title
{
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [[self activePresenter] presentViewController:alert animated:YES completion:nil];
}

- (void)openPickerForApp:(MFSInstalledApp *)app storeID:(long long)storeID
{
    self.isResolving = YES;
    NSString *name = app.name ?: [NSString stringWithFormat:@"App %lld", storeID];
    __block long long resolvedID = storeID;
    __weak typeof(self) weakSelf = self;
    MFSVersionPickerViewController *picker = [[MFSVersionPickerViewController alloc]
        initWithAppName:name installedVersion:app.installedVersion installedVersionID:app.installedVersionID.stringValue
        completion:^(NSDictionary *selected) {
            [weakSelf submitStoreID:resolvedID version:selected app:app];
        }];
    __weak MFSVersionPickerViewController *weakPicker = picker;
    void (^load)(void) = ^{
        if (resolvedID > 0) { [weakSelf loadVersionsForPicker:weakPicker storeID:resolvedID]; return; }
        [MFSAppCatalog resolveStoreIDForApp:app completion:^(long long identifier, NSError *error) {
            resolvedID = identifier;
            if (error) { [weakPicker showLoadingError:error.localizedDescription]; return; }
            [weakSelf loadVersionsForPicker:weakPicker storeID:resolvedID];
        }];
    };
    picker.onRetry = load;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    if (@available(iOS 15.0, *)) { nav.sheetPresentationController.prefersGrabberVisible = YES; }
    [[self activePresenter] presentViewController:nav animated:YES completion:^{
        self.isResolving = NO;
        load();
    }];
}

- (void)loadVersionsForPicker:(MFSVersionPickerViewController *)picker storeID:(long long)storeID
{
    [MFSAppCatalog loadVersionsForStoreID:storeID completion:^(NSArray *versions, NSError *error) {
        if (error) { [picker showLoadingError:error.localizedDescription]; return; }
        [picker updateVersions:versions];
    }];
}

- (void)submitStoreID:(long long)storeID version:(NSDictionary *)version app:(MFSInstalledApp *)app
{
    long long versionID = [version[@"external_identifier"] longLongValue];
    if (self.isSubmitting || storeID <= 0 || versionID <= 0) {
        [self showMessage:@"请确认应用和版本 ID 后再试。" title:@"无法提交下载"];
        return;
    }
    self.isSubmitting = YES;
    BOOL dispatched = MFSSubmitDownload(storeID, versionID);
    self.isSubmitting = NO;
    if (!dispatched) {
        [self showMessage:@"系统下载服务当前不可用。" title:@"无法提交下载"];
        return;
    }
    NSString *target = version[@"bundle_version"] ?: [NSString stringWithFormat:@"ID %lld", versionID];
    self.submittedAppKey = app.bundleIdentifier;
    self.submittedVersionLabel = target;
    [self.tableView reloadData];
    [self.feedback removeFromSuperview];
    NSString *name = app.name ?: [NSString stringWithFormat:@"App %lld", storeID];
    self.feedback = MFSShowSubmissionBanner(self.navigationController.view, name, target);
}

@end
