// Objective-C++20 | HTML2Video (iOS arm64) | iOS 14.0+ | UIKit Native Application
#import <UIKit/UIKit.h>
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>

#import "ios/HtmlVideoExporter.h"
#include "ios/BuiltInTemplates.hpp"

#pragma mark - HTML Code Editor Modal

@interface HtmlCodeEditorController : UIViewController
@property (nonatomic, copy) NSString *initialCode;
@property (nonatomic, copy) void (^onApplyCode)(NSString *updatedCode);
@property (nonatomic, strong) UITextView *textView;
@end

@implementation HtmlCodeEditorController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Soạn / Dán Mã HTML";
    self.view.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.12 alpha:1.0];

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Đóng"
                                                                             style:UIBarButtonItemStylePlain
                                                                            target:self
                                                                            action:@selector(closeTapped)];
    UIBarButtonItem *pasteBtn = [[UIBarButtonItem alloc] initWithTitle:@"Dán"
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(pasteFromClipboard)];
    UIBarButtonItem *applyBtn = [[UIBarButtonItem alloc] initWithTitle:@"Áp dụng"
                                                                 style:UIBarButtonItemStyleDone
                                                                target:self
                                                                action:@selector(applyTapped)];
    self.navigationItem.rightBarButtonItems = @[applyBtn, pasteBtn];

    UITextView *tv = [[UITextView alloc] initWithFrame:CGRectZero];
    tv.translatesAutoresizingMaskIntoConstraints = NO;
    tv.backgroundColor = [UIColor colorWithRed:0.09 green:0.11 blue:0.18 alpha:1.0];
    tv.textColor = [UIColor colorWithRed:0.86 green:0.94 blue:1.0 alpha:1.0];
    tv.font = [UIFont monospacedSystemFontOfSize:13.0 weight:UIFontWeightRegular];
    tv.autocapitalizationType = UITextAutocapitalizationTypeNone;
    tv.autocorrectionType = UITextAutocorrectionTypeNo;
    tv.smartQuotesType = UITextSmartQuotesTypeNo;
    tv.smartDashesType = UITextSmartDashesTypeNo;
    tv.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    tv.layer.cornerRadius = 12.0;
    tv.textContainerInset = UIEdgeInsetsMake(12, 10, 12, 10);
    tv.text = self.initialCode ?: @"";
    [self.view addSubview:tv];
    self.textView = tv;

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [tv.topAnchor constraintEqualToAnchor:safe.topAnchor constant:10.0],
        [tv.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12.0],
        [tv.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12.0],
        [tv.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12.0]
    ]];
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)pasteFromClipboard {
    NSString *clip = [UIPasteboard generalPasteboard].string;
    if (clip.length > 0) {
        self.textView.text = clip;
    }
}

- (void)applyTapped {
    NSString *code = self.textView.text ?: @"";
    if (self.onApplyCode) {
        self.onApplyCode(code);
    }
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - Main View Controller

@interface MainViewController : UIViewController <UIDocumentPickerDelegate>
@property (nonatomic, strong) HtmlVideoExporter *exporter;
@property (nonatomic, assign) rebase::html2video::ExportConfig config;
@property (nonatomic, copy) NSString *lastEditedHtml;

@property (nonatomic, strong) UILabel *sourceTitleLabel;
@property (nonatomic, strong) UILabel *specBadgeLabel;

@property (nonatomic, strong) UISegmentedControl *aspectSegment;
@property (nonatomic, strong) UISegmentedControl *fpsSegment;
@property (nonatomic, strong) UISegmentedControl *viewportSegment;
@property (nonatomic, strong) UISegmentedControl *scrollSegment;
@property (nonatomic, strong) UISegmentedControl *timingSegment;
@property (nonatomic, strong) UILabel *durationValueLabel;
@property (nonatomic, strong) UISlider *durationSlider;

@property (nonatomic, strong) UIButton *exportButton;
@property (nonatomic, strong) UIButton *cancelButton;
@property (nonatomic, strong) UIProgressView *progressView;
@property (nonatomic, strong) UILabel *statusLabel;

@property (nonatomic, strong) UIStackView *recentExportsStack;
@end

@implementation MainViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.05 green:0.06 blue:0.11 alpha:1.0];

    self.exporter = [[HtmlVideoExporter alloc] init];
    rebase::html2video::ExportConfig defaultCfg;
    defaultCfg.pixelWidth = 1080;
    defaultCfg.pixelHeight = 1920;
    defaultCfg.fps = 30;
    defaultCfg.durationSeconds = 6.0;
    defaultCfg.qualityTier = 1;
    defaultCfg.scrollMode = rebase::html2video::ScrollMode::FixedViewport;
    defaultCfg.timingMode = rebase::html2video::TimingMode::DeterministicFrameStep;
    defaultCfg.viewportMode = rebase::html2video::ViewportScaleMode::MobileRetina;
    self.config = defaultCfg;

    int tplCount = 0;
    const auto *templates = rebase::html2video::getBuiltInTemplates(tplCount);
    self.lastEditedHtml = [NSString stringWithUTF8String:templates[0].htmlSource];

    [self buildInterface];
    [self syncConfigFromControls];
    [self.exporter loadRawHtmlString:self.lastEditedHtml title:@"Mẫu: Neon Cyber Intro"];
    self.sourceTitleLabel.text = self.exporter.currentSourceTitle;
    [self refreshRecentExportsList];
}

- (NSURL *)exportsFolderURL {
    NSURL *docs = [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
    return [docs URLByAppendingPathComponent:@"Exports" isDirectory:YES];
}

- (UIView *)makeCardView {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithRed:0.09 green:0.11 blue:0.18 alpha:1.0];
    card.layer.cornerRadius = 16.0;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.09].CGColor;
    return card;
}

- (UILabel *)makeSectionTitle:(NSString *)text {
    UILabel *lbl = [[UILabel alloc] init];
    lbl.text = text;
    lbl.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold];
    lbl.textColor = [UIColor colorWithRed:0.42 green:0.82 blue:1.0 alpha:1.0];
    return lbl;
}

- (UIButton *)makeSourceActionButton:(NSString *)title subtitle:(NSString *)sub action:(SEL)sel {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.translatesAutoresizingMaskIntoConstraints = NO;
    btn.backgroundColor = [UIColor colorWithRed:0.13 green:0.16 blue:0.26 alpha:1.0];
    btn.layer.cornerRadius = 12.0;
    btn.layer.borderWidth = 1.0;
    btn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.10].CGColor;
    btn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    btn.contentEdgeInsets = UIEdgeInsetsMake(10, 12, 10, 12);

    NSString *full = [NSString stringWithFormat:@"%@\n%@", title, sub];
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:full];
    [attr addAttributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold],
        NSForegroundColorAttributeName: [UIColor whiteColor]
    } range:NSMakeRange(0, title.length)];
    [attr addAttributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular],
        NSForegroundColorAttributeName: [UIColor colorWithWhite:0.78 alpha:1.0]
    } range:NSMakeRange(title.length + 1, sub.length)];

    btn.titleLabel.numberOfLines = 2;
    [btn setAttributedTitle:attr forState:UIControlStateNormal];
    [btn addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (UISegmentedControl *)makeStyledSegmented:(NSArray<NSString *> *)items selected:(NSInteger)idx action:(SEL)sel {
    UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:items];
    seg.selectedSegmentIndex = idx;
    seg.backgroundColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.14 alpha:1.0];
    seg.selectedSegmentTintColor = [UIColor colorWithRed:0.18 green:0.46 blue:0.92 alpha:1.0];
    [seg setTitleTextAttributes:@{
        NSForegroundColorAttributeName: [UIColor colorWithWhite:0.82 alpha:1.0],
        NSFontAttributeName: [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold]
    } forState:UIControlStateNormal];
    [seg setTitleTextAttributes:@{
        NSForegroundColorAttributeName: [UIColor whiteColor],
        NSFontAttributeName: [UIFont systemFontOfSize:12.0 weight:UIFontWeightBold]
    } forState:UIControlStateSelected];
    [seg addTarget:self action:sel forControlEvents:UIControlEventValueChanged];
    return seg;
}

- (void)buildInterface {
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:scroll];

    UIStackView *rootStack = [[UIStackView alloc] init];
    rootStack.translatesAutoresizingMaskIntoConstraints = NO;
    rootStack.axis = UILayoutConstraintAxisVertical;
    rootStack.spacing = 14.0;
    [scroll addSubview:rootStack];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [rootStack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:12.0],
        [rootStack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:14.0],
        [rootStack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-14.0],
        [rootStack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-28.0],
        [rootStack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-28.0]
    ]];

    // Header
    UIView *headerRow = [[UIView alloc] init];
    UILabel *appTitle = [[UILabel alloc] init];
    appTitle.translatesAutoresizingMaskIntoConstraints = NO;
    appTitle.text = @"HTML → Video MP4";
    appTitle.font = [UIFont systemFontOfSize:24.0 weight:UIFontWeightHeavy];
    appTitle.textColor = [UIColor whiteColor];

    UILabel *appSub = [[UILabel alloc] init];
    appSub.translatesAutoresizingMaskIntoConstraints = NO;
    appSub.text = @"Chuyển đổi tệp .html / .zip / mã CSS & JS sang MP4 sắc nét";
    appSub.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    appSub.textColor = [UIColor colorWithWhite:0.70 alpha:1.0];

    [headerRow addSubview:appTitle];
    [headerRow addSubview:appSub];
    [NSLayoutConstraint activateConstraints:@[
        [appTitle.topAnchor constraintEqualToAnchor:headerRow.topAnchor],
        [appTitle.leadingAnchor constraintEqualToAnchor:headerRow.leadingAnchor],
        [appTitle.trailingAnchor constraintEqualToAnchor:headerRow.trailingAnchor],
        [appSub.topAnchor constraintEqualToAnchor:appTitle.bottomAnchor constant:3.0],
        [appSub.leadingAnchor constraintEqualToAnchor:headerRow.leadingAnchor],
        [appSub.trailingAnchor constraintEqualToAnchor:headerRow.trailingAnchor],
        [appSub.bottomAnchor constraintEqualToAnchor:headerRow.bottomAnchor]
    ]];
    [rootStack addArrangedSubview:headerRow];

    // 1. Live Preview Card
    UIView *previewCard = [self makeCardView];
    UIStackView *previewStack = [[UIStackView alloc] init];
    previewStack.translatesAutoresizingMaskIntoConstraints = NO;
    previewStack.axis = UILayoutConstraintAxisVertical;
    previewStack.spacing = 10.0;
    [previewCard addSubview:previewStack];

    UIStackView *previewTopBar = [[UIStackView alloc] init];
    previewTopBar.axis = UILayoutConstraintAxisHorizontal;
    previewTopBar.alignment = UIStackViewAlignmentCenter;
    previewTopBar.distribution = UIStackViewDistributionFill;

    self.sourceTitleLabel = [[UILabel alloc] init];
    self.sourceTitleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.sourceTitleLabel.textColor = [UIColor whiteColor];
    self.sourceTitleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self.sourceTitleLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UIButton *reloadBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [reloadBtn setTitle:@"↻ Tải lại" forState:UIControlStateNormal];
    reloadBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
    [reloadBtn setTitleColor:[UIColor colorWithRed:0.42 green:0.84 blue:1.0 alpha:1.0] forState:UIControlStateNormal];
    [reloadBtn addTarget:self action:@selector(reloadPreviewTapped) forControlEvents:UIControlEventTouchUpInside];

    [previewTopBar addArrangedSubview:self.sourceTitleLabel];
    [previewTopBar addArrangedSubview:reloadBtn];
    [previewStack addArrangedSubview:previewTopBar];

    UIView *stageView = self.exporter.previewContainerView;
    stageView.translatesAutoresizingMaskIntoConstraints = NO;
    [stageView.heightAnchor constraintEqualToConstant:230.0].active = YES;
    [previewStack addArrangedSubview:stageView];

    self.specBadgeLabel = [[UILabel alloc] init];
    self.specBadgeLabel.font = [UIFont monospacedDigitSystemFontOfSize:12.0 weight:UIFontWeightMedium];
    self.specBadgeLabel.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
    self.specBadgeLabel.textAlignment = NSTextAlignmentCenter;
    [previewStack addArrangedSubview:self.specBadgeLabel];

    [NSLayoutConstraint activateConstraints:@[
        [previewStack.topAnchor constraintEqualToAnchor:previewCard.topAnchor constant:12.0],
        [previewStack.leadingAnchor constraintEqualToAnchor:previewCard.leadingAnchor constant:12.0],
        [previewStack.trailingAnchor constraintEqualToAnchor:previewCard.trailingAnchor constant:-12.0],
        [previewStack.bottomAnchor constraintEqualToAnchor:previewCard.bottomAnchor constant:-12.0]
    ]];
    [rootStack addArrangedSubview:previewCard];

    // 2. HTML Input Card
    UIView *sourceCard = [self makeCardView];
    UIStackView *sourceStack = [[UIStackView alloc] init];
    sourceStack.translatesAutoresizingMaskIntoConstraints = NO;
    sourceStack.axis = UILayoutConstraintAxisVertical;
    sourceStack.spacing = 10.0;
    [sourceCard addSubview:sourceStack];

    [sourceStack addArrangedSubview:[self makeSectionTitle:@"1. NGUỒN NỘI DUNG HTML"]];

    UIStackView *row1 = [[UIStackView alloc] init];
    row1.axis = UILayoutConstraintAxisHorizontal;
    row1.distribution = UIStackViewDistributionFillEqually;
    row1.spacing = 8.0;
    [row1 addArrangedSubview:[self makeSourceActionButton:@"📂 Mở Tệp" subtitle:@".html hoặc .zip" action:@selector(pickFileTapped)]];
    [row1 addArrangedSubview:[self makeSourceActionButton:@"📝 Dán / Sửa" subtitle:@"Trình sửa HTML" action:@selector(openEditorTapped)]];

    UIStackView *row2 = [[UIStackView alloc] init];
    row2.axis = UILayoutConstraintAxisHorizontal;
    row2.distribution = UIStackViewDistributionFillEqually;
    row2.spacing = 8.0;
    [row2 addArrangedSubview:[self makeSourceActionButton:@"🌐 Nhập URL" subtitle:@"Trang web online" action:@selector(enterUrlTapped)]];
    [row2 addArrangedSubview:[self makeSourceActionButton:@"✨ Mẫu Thử" subtitle:@"4 cảnh HTML động" action:@selector(chooseTemplateTapped:)]];

    [sourceStack addArrangedSubview:row1];
    [sourceStack addArrangedSubview:row2];

    [NSLayoutConstraint activateConstraints:@[
        [sourceStack.topAnchor constraintEqualToAnchor:sourceCard.topAnchor constant:12.0],
        [sourceStack.leadingAnchor constraintEqualToAnchor:sourceCard.leadingAnchor constant:12.0],
        [sourceStack.trailingAnchor constraintEqualToAnchor:sourceCard.trailingAnchor constant:-12.0],
        [sourceStack.bottomAnchor constraintEqualToAnchor:sourceCard.bottomAnchor constant:-12.0]
    ]];
    [rootStack addArrangedSubview:sourceCard];

    // 3. Video Parameters Card
    UIView *cfgCard = [self makeCardView];
    UIStackView *cfgStack = [[UIStackView alloc] init];
    cfgStack.translatesAutoresizingMaskIntoConstraints = NO;
    cfgStack.axis = UILayoutConstraintAxisVertical;
    cfgStack.spacing = 11.0;
    [cfgCard addSubview:cfgStack];

    [cfgStack addArrangedSubview:[self makeSectionTitle:@"2. THÔNG SỐ VIDEO MP4"]];

    self.aspectSegment = [self makeStyledSegmented:@[@"9:16 Dọc", @"16:9 Ngang", @"1:1 Vuông", @"720p Nhanh"]
                                          selected:0
                                            action:@selector(configControlsChanged)];
    [cfgStack addArrangedSubview:self.aspectSegment];

    self.fpsSegment = [self makeStyledSegmented:@[@"24 FPS", @"30 FPS", @"60 FPS"]
                                       selected:1
                                         action:@selector(configControlsChanged)];
    [cfgStack addArrangedSubview:self.fpsSegment];

    self.viewportSegment = [self makeStyledSegmented:@[@"Khung Mobile (Sắc nét)", @"Khung PC 1:1 Pixel"]
                                            selected:0
                                              action:@selector(configControlsChanged)];
    [cfgStack addArrangedSubview:self.viewportSegment];

    self.scrollSegment = [self makeStyledSegmented:@[@"Giữ khung cố định", @"Cuộn mượt đầu → cuối"]
                                          selected:0
                                            action:@selector(configControlsChanged)];
    [cfgStack addArrangedSubview:self.scrollSegment];

    self.timingSegment = [self makeStyledSegmented:@[@"Khóa từng Frame (Mượt)", @"Thời gian thực (Live)"]
                                          selected:0
                                            action:@selector(configControlsChanged)];
    [cfgStack addArrangedSubview:self.timingSegment];

    // Duration Slider + Custom Input button
    UIStackView *durHeader = [[UIStackView alloc] init];
    durHeader.axis = UILayoutConstraintAxisHorizontal;
    durHeader.distribution = UIStackViewDistributionEqualSpacing;

    self.durationValueLabel = [[UILabel alloc] init];
    self.durationValueLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.5 weight:UIFontWeightSemibold];
    self.durationValueLabel.textColor = [UIColor whiteColor];

    UIButton *customDurBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [customDurBtn setTitle:@"Nhập số giây..." forState:UIControlStateNormal];
    customDurBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    [customDurBtn setTitleColor:[UIColor colorWithRed:0.45 green:0.84 blue:1.0 alpha:1.0] forState:UIControlStateNormal];
    [customDurBtn addTarget:self action:@selector(customDurationTapped) forControlEvents:UIControlEventTouchUpInside];

    [durHeader addArrangedSubview:self.durationValueLabel];
    [durHeader addArrangedSubview:customDurBtn];
    [cfgStack addArrangedSubview:durHeader];

    self.durationSlider = [[UISlider alloc] init];
    self.durationSlider.minimumValue = 1.0f;
    self.durationSlider.maximumValue = 60.0f;
    self.durationSlider.value = 6.0f;
    self.durationSlider.minimumTrackTintColor = [UIColor colorWithRed:0.22 green:0.65 blue:1.0 alpha:1.0];
    [self.durationSlider addTarget:self action:@selector(durationSliderMoved:) forControlEvents:UIControlEventValueChanged];
    [cfgStack addArrangedSubview:self.durationSlider];

    [NSLayoutConstraint activateConstraints:@[
        [cfgStack.topAnchor constraintEqualToAnchor:cfgCard.topAnchor constant:12.0],
        [cfgStack.leadingAnchor constraintEqualToAnchor:cfgCard.leadingAnchor constant:12.0],
        [cfgStack.trailingAnchor constraintEqualToAnchor:cfgCard.trailingAnchor constant:-12.0],
        [cfgStack.bottomAnchor constraintEqualToAnchor:cfgCard.bottomAnchor constant:-12.0]
    ]];
    [rootStack addArrangedSubview:cfgCard];

    // 4. Export Action Card
    UIView *exportCard = [self makeCardView];
    UIStackView *exportStack = [[UIStackView alloc] init];
    exportStack.translatesAutoresizingMaskIntoConstraints = NO;
    exportStack.axis = UILayoutConstraintAxisVertical;
    exportStack.spacing = 10.0;
    [exportCard addSubview:exportStack];

    self.exportButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.exportButton.backgroundColor = [UIColor colorWithRed:0.14 green:0.52 blue:0.98 alpha:1.0];
    [self.exportButton setTitle:@"🎬 Bắt Đầu Xuất Video MP4" forState:UIControlStateNormal];
    [self.exportButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.exportButton.titleLabel.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightHeavy];
    self.exportButton.layer.cornerRadius = 14.0;
    [self.exportButton.heightAnchor constraintEqualToConstant:52.0].active = YES;
    [self.exportButton addTarget:self action:@selector(startExportTapped) forControlEvents:UIControlEventTouchUpInside];
    [exportStack addArrangedSubview:self.exportButton];

    self.cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.cancelButton.backgroundColor = [UIColor colorWithRed:0.75 green:0.18 blue:0.24 alpha:1.0];
    [self.cancelButton setTitle:@"Dừng / Hủy Xuất" forState:UIControlStateNormal];
    [self.cancelButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.cancelButton.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightBold];
    self.cancelButton.layer.cornerRadius = 11.0;
    [self.cancelButton.heightAnchor constraintEqualToConstant:40.0].active = YES;
    self.cancelButton.hidden = YES;
    [self.cancelButton addTarget:self action:@selector(cancelExportTapped) forControlEvents:UIControlEventTouchUpInside];
    [exportStack addArrangedSubview:self.cancelButton];

    self.progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.progressView.progressTintColor = [UIColor colorWithRed:0.20 green:0.88 blue:0.65 alpha:1.0];
    self.progressView.trackTintColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    self.progressView.hidden = YES;
    [exportStack addArrangedSubview:self.progressView];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.font = [UIFont monospacedDigitSystemFontOfSize:12.5 weight:UIFontWeightMedium];
    self.statusLabel.textColor = [UIColor colorWithWhite:0.78 alpha:1.0];
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    self.statusLabel.text = @"Sẵn sàng chuyển đổi HTML sang MP4.";
    [exportStack addArrangedSubview:self.statusLabel];

    [NSLayoutConstraint activateConstraints:@[
        [exportStack.topAnchor constraintEqualToAnchor:exportCard.topAnchor constant:12.0],
        [exportStack.leadingAnchor constraintEqualToAnchor:exportCard.leadingAnchor constant:12.0],
        [exportStack.trailingAnchor constraintEqualToAnchor:exportCard.trailingAnchor constant:-12.0],
        [exportStack.bottomAnchor constraintEqualToAnchor:exportCard.bottomAnchor constant:-12.0]
    ]];
    [rootStack addArrangedSubview:exportCard];

    // 5. Recent Exported Videos Card
    UIView *historyCard = [self makeCardView];
    UIStackView *historyWrap = [[UIStackView alloc] init];
    historyWrap.translatesAutoresizingMaskIntoConstraints = NO;
    historyWrap.axis = UILayoutConstraintAxisVertical;
    historyWrap.spacing = 10.0;
    [historyCard addSubview:historyWrap];

    [historyWrap addArrangedSubview:[self makeSectionTitle:@"3. VIDEO MP4 ĐÃ XUẤT GẦN ĐÂY"]];

    self.recentExportsStack = [[UIStackView alloc] init];
    self.recentExportsStack.axis = UILayoutConstraintAxisVertical;
    self.recentExportsStack.spacing = 8.0;
    [historyWrap addArrangedSubview:self.recentExportsStack];

    [NSLayoutConstraint activateConstraints:@[
        [historyWrap.topAnchor constraintEqualToAnchor:historyCard.topAnchor constant:12.0],
        [historyWrap.leadingAnchor constraintEqualToAnchor:historyCard.leadingAnchor constant:12.0],
        [historyWrap.trailingAnchor constraintEqualToAnchor:historyCard.trailingAnchor constant:-12.0],
        [historyWrap.bottomAnchor constraintEqualToAnchor:historyCard.bottomAnchor constant:-12.0]
    ]];
    [rootStack addArrangedSubview:historyCard];
}

#pragma mark - Control Sync

- (void)durationSliderMoved:(UISlider *)slider {
    double rounded = std::round(slider.value * 2.0) / 2.0;
    auto cfg = self.config;
    cfg.durationSeconds = rounded;
    self.config = cfg;
    [self updateSummaryLabels];
}

- (void)configControlsChanged {
    [self syncConfigFromControls];
}

- (void)syncConfigFromControls {
    auto cfg = self.config;
    switch (self.aspectSegment.selectedSegmentIndex) {
        case 0: cfg.pixelWidth = 1080; cfg.pixelHeight = 1920; break;
        case 1: cfg.pixelWidth = 1920; cfg.pixelHeight = 1080; break;
        case 2: cfg.pixelWidth = 1080; cfg.pixelHeight = 1080; break;
        default: cfg.pixelWidth = 720; cfg.pixelHeight = 1280; break;
    }

    switch (self.fpsSegment.selectedSegmentIndex) {
        case 0: cfg.fps = 24; break;
        case 1: cfg.fps = 30; break;
        default: cfg.fps = 60; break;
    }

    cfg.viewportMode = (self.viewportSegment.selectedSegmentIndex == 0)
        ? rebase::html2video::ViewportScaleMode::MobileRetina
        : rebase::html2video::ViewportScaleMode::Desktop1To1;

    cfg.scrollMode = (self.scrollSegment.selectedSegmentIndex == 0)
        ? rebase::html2video::ScrollMode::FixedViewport
        : rebase::html2video::ScrollMode::AutoScrollSmooth;

    cfg.timingMode = (self.timingSegment.selectedSegmentIndex == 0)
        ? rebase::html2video::TimingMode::DeterministicFrameStep
        : rebase::html2video::TimingMode::LiveRealTime;

    self.config = cfg;
    [self.exporter applyViewportForConfig:cfg];
    [self updateSummaryLabels];
}

- (void)updateSummaryLabels {
    const auto &cfg = self.config;
    const int totalFrames = rebase::html2video::computeTotalFrames(cfg.durationSeconds, cfg.fps);
    self.durationValueLabel.text = [NSString stringWithFormat:@"Thời lượng: %.1f giây (%d frames)",
                                    cfg.durationSeconds, totalFrames];
    self.specBadgeLabel.text = [NSString stringWithFormat:@"Đầu ra: %d×%d px • %d FPS • H.264 MP4",
                                cfg.pixelWidth, cfg.pixelHeight, cfg.fps];
}

#pragma mark - Input Actions

- (void)reloadPreviewTapped {
    [self.exporter reloadCurrentSource];
}

- (void)pickFileTapped {
    if (self.exporter.isExporting) return;
    NSArray<UTType *> *types = @[UTTypeHTML, UTTypeZIP, UTTypePlainText, UTTypeData];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *first = urls.firstObject;
    if (!first) return;
    [self handleIncomingFileURL:first];
}

- (void)handleIncomingFileURL:(NSURL *)url {
    NSString *err = nil;
    if ([self.exporter loadLocalFileOrZipURL:url errorMessage:&err]) {
        self.sourceTitleLabel.text = self.exporter.currentSourceTitle;
        self.statusLabel.text = [NSString stringWithFormat:@"Đã nạp: %@", self.exporter.currentSourceTitle];
        if ([url.pathExtension.lowercaseString isEqualToString:@"html"] ||
            [url.pathExtension.lowercaseString isEqualToString:@"htm"]) {
            NSString *txt = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
            if (txt.length > 0) self.lastEditedHtml = txt;
        }
    } else {
        [self showSimpleAlert:@"Không thể mở tệp" message:err ?: @"Định dạng không hỗ trợ."];
    }
}

- (void)openEditorTapped {
    if (self.exporter.isExporting) return;
    HtmlCodeEditorController *editor = [[HtmlCodeEditorController alloc] init];
    editor.initialCode = self.lastEditedHtml;
    __weak __typeof__(self) weakSelf = self;
    editor.onApplyCode = ^(NSString *updatedCode) {
        __strong __typeof__(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.lastEditedHtml = updatedCode;
        [strongSelf.exporter loadRawHtmlString:updatedCode title:@"Mã HTML tự soạn"];
        strongSelf.sourceTitleLabel.text = strongSelf.exporter.currentSourceTitle;
        strongSelf.statusLabel.text = @"Đã cập nhật bản xem trước từ mã HTML.";
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    UINavigationBarAppearance *navApp = [[UINavigationBarAppearance alloc] init];
    [navApp configureWithOpaqueBackground];
    navApp.backgroundColor = [UIColor colorWithRed:0.08 green:0.09 blue:0.15 alpha:1.0];
    navApp.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor]};
    nav.navigationBar.standardAppearance = navApp;
    nav.navigationBar.scrollEdgeAppearance = navApp;
    nav.navigationBar.tintColor = [UIColor colorWithRed:0.42 green:0.84 blue:1.0 alpha:1.0];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)enterUrlTapped {
    if (self.exporter.isExporting) return;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Nhập địa chỉ trang web"
                                                                message:@"Hỗ trợ trang HTML trực tuyến để quay chuyển động hoặc cuộn trang"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"https://example.com";
        tf.keyboardType = UIKeyboardTypeURL;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    __weak __typeof__(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Tải trang" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *act) {
        NSString *raw = [ac.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (raw.length == 0) return;
        if (![raw hasPrefix:@"http://"] && ![raw hasPrefix:@"https://"]) {
            raw = [@"https://" stringByAppendingString:raw];
        }
        NSURL *u = [NSURL URLWithString:raw];
        if (!u) {
            [weakSelf showSimpleAlert:@"URL không hợp lệ" message:@"Vui lòng kiểm tra lại đường dẫn."];
            return;
        }
        [weakSelf.exporter loadRemoteURL:u];
        weakSelf.sourceTitleLabel.text = weakSelf.exporter.currentSourceTitle;
        weakSelf.statusLabel.text = [NSString stringWithFormat:@"Đang xem: %@", raw];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)chooseTemplateTapped:(UIButton *)sender {
    if (self.exporter.isExporting) return;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Chọn Mẫu HTML Động"
                                                                   message:@"Áp dụng ngay mã HTML & thông số khuyến nghị"
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    int count = 0;
    const auto *items = rebase::html2video::getBuiltInTemplates(count);
    __weak __typeof__(self) weakSelf = self;

    for (int i = 0; i < count; ++i) {
        NSString *title = [NSString stringWithUTF8String:items[i].title];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            __strong __typeof__(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            const auto &tpl = items[i];
            NSString *html = [NSString stringWithUTF8String:tpl.htmlSource];
            strongSelf.lastEditedHtml = html;

            if (tpl.recommendedWidth == 1080 && tpl.recommendedHeight == 1080) {
                strongSelf.aspectSegment.selectedSegmentIndex = 2;
            } else if (tpl.recommendedWidth > tpl.recommendedHeight) {
                strongSelf.aspectSegment.selectedSegmentIndex = 1;
            } else {
                strongSelf.aspectSegment.selectedSegmentIndex = 0;
            }
            strongSelf.fpsSegment.selectedSegmentIndex = (tpl.recommendedFps >= 60) ? 2 : 1;
            strongSelf.scrollSegment.selectedSegmentIndex = tpl.autoScroll ? 1 : 0;

            auto cfg = strongSelf.config;
            cfg.durationSeconds = tpl.recommendedDuration;
            strongSelf.config = cfg;
            strongSelf.durationSlider.value = (float)tpl.recommendedDuration;

            [strongSelf syncConfigFromControls];
            [strongSelf.exporter loadRawHtmlString:html title:title];
            strongSelf.sourceTitleLabel.text = strongSelf.exporter.currentSourceTitle;
            strongSelf.statusLabel.text = [NSString stringWithUTF8String:tpl.subtitle];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = sender;
        sheet.popoverPresentationController.sourceRect = sender.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)customDurationTapped {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Nhập Thời Lượng Video (Giây)"
                                                                message:@"Cho phép từ 1 đến 300 giây"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.keyboardType = UIKeyboardTypeDecimalPad;
        tf.text = [NSString stringWithFormat:@"%.1f", self.config.durationSeconds];
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    __weak __typeof__(self) weakSelf = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"Xác nhận" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        double v = [ac.textFields.firstObject.text doubleValue];
        if (!std::isfinite(v) || v < 1.0) v = 1.0;
        if (v > 300.0) v = 300.0;
        auto cfg = weakSelf.config;
        cfg.durationSeconds = v;
        weakSelf.config = cfg;
        weakSelf.durationSlider.value = (float)MIN(60.0, v);
        [weakSelf updateSummaryLabels];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - Export Execution

- (void)startExportTapped {
    if (self.exporter.isExporting) return;

    self.exportButton.enabled = NO;
    self.exportButton.alpha = 0.5;
    self.cancelButton.hidden = NO;
    self.progressView.hidden = NO;
    self.progressView.progress = 0.0f;
    self.statusLabel.text = @"Đang khởi tạo trang HTML và bộ nén H.264...";

    __weak __typeof__(self) weakSelf = self;
    [self.exporter startExportWithConfig:self.config
                            outputFolder:[self exportsFolderURL]
                                progress:^(int currentFrame, int totalFrames, double elapsedSeconds) {
        __strong __typeof__(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        const float pct = (totalFrames > 0) ? ((float)currentFrame / (float)totalFrames) : 0.0f;
        strongSelf.progressView.progress = pct;
        strongSelf.statusLabel.text = [NSString stringWithFormat:@"Đang kết xuất Frame %d/%d (%.0f%%) • %.1fs",
                                       currentFrame, totalFrames, pct * 100.0f, elapsedSeconds];
    } completion:^(BOOL success, NSURL * _Nullable outputVideoURL, NSString * _Nullable errorMessage) {
        __strong __typeof__(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.exportButton.enabled = YES;
        strongSelf.exportButton.alpha = 1.0;
        strongSelf.cancelButton.hidden = YES;

        if (success && outputVideoURL) {
            strongSelf.progressView.progress = 1.0f;
            strongSelf.statusLabel.text = [NSString stringWithFormat:@"✅ Xuất thành công: %@", outputVideoURL.lastPathComponent];
            [strongSelf refreshRecentExportsList];
            [strongSelf presentCompletedVideoSheet:outputVideoURL sourceView:strongSelf.exportButton];
        } else {
            strongSelf.progressView.hidden = YES;
            strongSelf.statusLabel.text = [NSString stringWithFormat:@"⚠️ %@", errorMessage ?: @"Không thể xuất video."];
        }
    }];
}

- (void)cancelExportTapped {
    [self.exporter cancelExport];
    self.statusLabel.text = @"Đang dừng tiến trình xuất video...";
}

#pragma mark - Post-Export Actions & History

- (void)presentCompletedVideoSheet:(NSURL *)videoURL sourceView:(UIView *)sourceView {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Video MP4 Đã Sẵn Sàng"
                                                                   message:videoURL.lastPathComponent
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak __typeof__(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"▶️ Xem thử ngay" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf playVideoURL:videoURL];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"💾 Lưu vào Thư viện Ảnh (Photos)" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf saveVideoToPhotos:videoURL];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"📤 Chia sẻ / Lưu vào Tệp" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf shareVideoURL:videoURL fromView:sourceView];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];

    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = sourceView;
        sheet.popoverPresentationController.sourceRect = sourceView.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)playVideoURL:(NSURL *)videoURL {
    AVPlayerViewController *playerVC = [[AVPlayerViewController alloc] init];
    playerVC.player = [AVPlayer playerWithURL:videoURL];
    [self presentViewController:playerVC animated:YES completion:^{
        [playerVC.player play];
    }];
}

- (void)saveVideoToPhotos:(NSURL *)videoURL {
    [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
        [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:videoURL];
    } completionHandler:^(BOOL success, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (success) {
                [self showSimpleAlert:@"Đã Lưu Vào Ảnh" message:@"Video MP4 đã nằm trong Thư viện Ảnh của bạn."];
            } else {
                [self showSimpleAlert:@"Không Thể Lưu Vào Ảnh"
                              message:error.localizedDescription ?: @"Vui lòng cấp quyền Thư viện Ảnh trong Cài đặt hoặc dùng nút Chia sẻ."];
            }
        });
    }];
}

- (void)shareVideoURL:(NSURL *)videoURL fromView:(UIView *)sourceView {
    UIActivityViewController *act = [[UIActivityViewController alloc] initWithActivityItems:@[videoURL] applicationActivities:nil];
    if (act.popoverPresentationController) {
        act.popoverPresentationController.sourceView = sourceView;
        act.popoverPresentationController.sourceRect = sourceView.bounds;
    }
    [self presentViewController:act animated:YES completion:nil];
}

- (void)refreshRecentExportsList {
    for (UIView *sub in [self.recentExportsStack.arrangedSubviews copy]) {
        [self.recentExportsStack removeArrangedSubview:sub];
        [sub removeFromSuperview];
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSURL *> *files = [fm contentsOfDirectoryAtURL:[self exportsFolderURL]
                                includingPropertiesForKeys:@[NSURLCreationDateKey, NSURLFileSizeKey]
                                                   options:NSDirectoryEnumerationSkipsHiddenFiles
                                                     error:nil];
    NSMutableArray<NSURL *> *mp4s = [NSMutableArray array];
    for (NSURL *u in files) {
        if ([u.pathExtension.lowercaseString isEqualToString:@"mp4"]) {
            [mp4s addObject:u];
        }
    }
    [mp4s sortUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
        NSDate *da = nil; [a getResourceValue:&da forKey:NSURLCreationDateKey error:nil];
        NSDate *db = nil; [b getResourceValue:&db forKey:NSURLCreationDateKey error:nil];
        return [db ?: [NSDate distantPast] compare:da ?: [NSDate distantPast]];
    }];

    if (mp4s.count == 0) {
        UILabel *empty = [[UILabel alloc] init];
        empty.text = @"Chưa có video nào được xuất.";
        empty.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
        empty.textColor = [UIColor colorWithWhite:0.55 alpha:1.0];
        [self.recentExportsStack addArrangedSubview:empty];
        return;
    }

    const NSUInteger limit = MIN((NSUInteger)8, mp4s.count);
    for (NSUInteger i = 0; i < limit; ++i) {
        NSURL *fileURL = mp4s[i];
        NSNumber *fsize = nil;
        [fileURL getResourceValue:&fsize forKey:NSURLFileSizeKey error:nil];
        const double mb = fsize.doubleValue / (1024.0 * 1024.0);

        UIView *itemRow = [[UIView alloc] init];
        itemRow.backgroundColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.14 alpha:1.0];
        itemRow.layer.cornerRadius = 10.0;

        UILabel *nameLbl = [[UILabel alloc] init];
        nameLbl.translatesAutoresizingMaskIntoConstraints = NO;
        nameLbl.text = [NSString stringWithFormat:@"%@ (%.2f MB)", fileURL.lastPathComponent, mb];
        nameLbl.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
        nameLbl.textColor = [UIColor colorWithWhite:0.90 alpha:1.0];
        nameLbl.lineBreakMode = NSLineBreakByTruncatingMiddle;

        UIButton *actionBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        actionBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [actionBtn setTitle:@"Mở / Lưu" forState:UIControlStateNormal];
        actionBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
        [actionBtn setTitleColor:[UIColor colorWithRed:0.40 green:0.84 blue:1.0 alpha:1.0] forState:UIControlStateNormal];
        actionBtn.tag = (NSInteger)i;
        [actionBtn addTarget:self action:@selector(recentVideoRowTapped:) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(actionBtn, "videoURL", fileURL, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

        [itemRow addSubview:nameLbl];
        [itemRow addSubview:actionBtn];
        [NSLayoutConstraint activateConstraints:@[
            [nameLbl.leadingAnchor constraintEqualToAnchor:itemRow.leadingAnchor constant:10.0],
            [nameLbl.centerYAnchor constraintEqualToAnchor:itemRow.centerYAnchor],
            [nameLbl.trailingAnchor constraintLessThanOrEqualToAnchor:actionBtn.leadingAnchor constant:-8.0],
            [actionBtn.trailingAnchor constraintEqualToAnchor:itemRow.trailingAnchor constant:-10.0],
            [actionBtn.topAnchor constraintEqualToAnchor:itemRow.topAnchor constant:8.0],
            [actionBtn.bottomAnchor constraintEqualToAnchor:itemRow.bottomAnchor constant:-8.0]
        ]];
        [self.recentExportsStack addArrangedSubview:itemRow];
    }
}

- (void)recentVideoRowTapped:(UIButton *)sender {
    NSURL *videoURL = objc_getAssociatedObject(sender, "videoURL");
    if (videoURL) {
        [self presentCompletedVideoSheet:videoURL sourceView:sender];
    }
}

- (void)showSimpleAlert:(NSString *)title message:(NSString *)msg {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title
                                                                message:msg
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end

#pragma mark - AppDelegate & Entry Point

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) MainViewController *mainVC;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.mainVC = [[MainViewController alloc] init];
    self.window.rootViewController = self.mainVC;
    [self.window makeKeyAndVisible];
    return YES;
}

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary<UIApplicationOpenURLOptionsKey,id> *)options {
    if (url && self.mainVC) {
        [self.mainVC handleIncomingFileURL:url];
        return YES;
    }
    return NO;
}

@end

int main(int argc, char * argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
