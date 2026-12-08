#import "MFSSubmissionBanner.h"

static UILabel *MakeLabel(NSString *text, UIFontTextStyle style, UIColor *color)
{
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont preferredFontForTextStyle:style];
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

static UIStackView *MakeBanner(NSString *title, NSString *detail)
{
    UIStackView *labels = [[UIStackView alloc] initWithArrangedSubviews:@[
        MakeLabel(title, UIFontTextStyleHeadline, UIColor.whiteColor),
        MakeLabel(detail, UIFontTextStyleSubheadline, [UIColor colorWithWhite:0.82 alpha:1])]];
    labels.axis = UILayoutConstraintAxisVertical;
    labels.spacing = 2;
    UIImageSymbolConfiguration *symbol = [UIImageSymbolConfiguration configurationWithPointSize:26];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill" withConfiguration:symbol]];
    icon.tintColor = UIColor.systemGreenColor;
    [icon setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *banner = [[UIStackView alloc] initWithArrangedSubviews:@[icon, labels]];
    banner.alignment = UIStackViewAlignmentCenter;
    banner.spacing = 12;
    banner.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.95];
    banner.layer.cornerRadius = 16;
    banner.layoutMargins = UIEdgeInsetsMake(12, 14, 12, 14);
    banner.layoutMarginsRelativeArrangement = YES;
    return banner;
}

UIView *MFSShowSubmissionBanner(UIView *host, NSString *appName, NSString *version)
{
    NSString *title = @"已提交下载请求";
    NSString *detail = [NSString stringWithFormat:@"%@ %@", appName, version];
    UIStackView *banner = MakeBanner(title, detail);
    banner.translatesAutoresizingMaskIntoConstraints = NO;
    [host addSubview:banner];
    UILayoutGuide *safe = host.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [banner.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [banner.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [banner.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8]]];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, [NSString stringWithFormat:@"%@，%@", title, detail]);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [banner removeFromSuperview];
    });
    return banner;
}
