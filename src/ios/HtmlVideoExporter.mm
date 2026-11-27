// Objective-C++20 | HTML2Video (iOS arm64) | iOS 14.0+ | WKWebView + AVAssetWriter
#import "ios/HtmlVideoExporter.h"

#import <AVFoundation/AVFoundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <QuartzCore/QuartzCore.h>

#include "core/DeterministicClockJS.hpp"
#include "core/ZipUnpacker.hpp"

enum class SourceKind {
    StagedLocalFile = 0,
    RemoteWebURL = 1
};

@interface HtmlVideoExporter () <WKNavigationDelegate>
@property (nonatomic, strong) UIView *previewHostView;
@property (nonatomic, strong) WKWebView *webView;
@property (nonatomic, assign) BOOL exporting;
@property (nonatomic, assign) BOOL cancelRequested;
@property (nonatomic, copy) NSString *sourceTitle;

@property (nonatomic, assign) SourceKind sourceKind;
@property (nonatomic, strong, nullable) NSURL *stagedHtmlFileURL;
@property (nonatomic, strong, nullable) NSURL *stagedReadAccessDirURL;
@property (nonatomic, strong, nullable) NSURL *remoteWebURL;

@property (nonatomic, assign) CGSize logicalViewportSize;
@property (nonatomic, assign) rebase::html2video::ExportConfig activeConfig;

@property (nonatomic, copy, nullable) void (^pendingNavigationReadyBlock)(NSError * _Nullable error);

@property (nonatomic, strong, nullable) AVAssetWriter *assetWriter;
@property (nonatomic, strong, nullable) AVAssetWriterInput *videoWriterInput;
@property (nonatomic, strong, nullable) AVAssetWriterInputPixelBufferAdaptor *pixelBufferAdaptor;
@property (nonatomic, strong, nullable) NSURL *activeOutputURL;
@property (nonatomic, copy, nullable) HtmlExportProgressBlock progressHandler;
@property (nonatomic, copy, nullable) HtmlExportCompletionBlock completionHandler;

@property (nonatomic, assign) int totalFramesToRender;
@property (nonatomic, assign) int currentFrameIndex;
@property (nonatomic, assign) CFAbsoluteTime exportStartWallTime;
@property (nonatomic, assign) int64_t lastAppendedLiveTick;
@end

@interface PreviewStageContainerView : UIView
@property (nonatomic, copy, nullable) void (^onLayoutBlock)(void);
@end

@implementation PreviewStageContainerView
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.onLayoutBlock) {
        self.onLayoutBlock();
    }
}
@end

@implementation HtmlVideoExporter

- (instancetype)init {
    self = [super init];
    if (self) {
        _logicalViewportSize = CGSizeMake(390.0, 693.0);
        _sourceTitle = @"Mẫu mặc định";
        _sourceKind = SourceKind::StagedLocalFile;

        PreviewStageContainerView *stage = [[PreviewStageContainerView alloc] initWithFrame:CGRectMake(0, 0, 320, 220)];
        stage.backgroundColor = [UIColor colorWithRed:0.04 green:0.05 blue:0.09 alpha:1.0];
        stage.clipsToBounds = YES;
        stage.layer.cornerRadius = 14.0;
        stage.layer.borderWidth = 1.0;
        stage.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;

        __weak __typeof__(self) weakSelf = self;
        stage.onLayoutBlock = ^{
            [weakSelf layoutWebViewInStage];
        };
        _previewHostView = stage;

        [self rebuildWebViewWithDeterministicClock:NO];
    }
    return self;
}

- (UIView *)previewContainerView {
    return self.previewHostView;
}

- (BOOL)isExporting {
    return self.exporting;
}

- (NSString *)currentSourceTitle {
    return self.sourceTitle ?: @"HTML";
}

- (void)rebuildWebViewWithDeterministicClock:(BOOL)enableDeterministic {
    if (self.webView) {
        self.webView.navigationDelegate = nil;
        [self.webView stopLoading];
        [self.webView removeFromSuperview];
        self.webView = nil;
    }

    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    cfg.allowsInlineMediaPlayback = YES;
    cfg.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;

    WKUserContentController *ucc = [[WKUserContentController alloc] init];
    if (enableDeterministic) {
        NSString *jsSource = [NSString stringWithUTF8String:rebase::html2video::kDeterministicClockBootstrapJS];
        WKUserScript *clockScript = [[WKUserScript alloc] initWithSource:jsSource
                                                           injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                                        forMainFrameOnly:NO];
        [ucc addUserScript:clockScript];
    }
    cfg.userContentController = ucc;

    WKWebView *wv = [[WKWebView alloc] initWithFrame:CGRectMake(0, 0, self.logicalViewportSize.width, self.logicalViewportSize.height)
                                       configuration:cfg];
    wv.navigationDelegate = self;
    wv.opaque = YES;
    wv.backgroundColor = [UIColor blackColor];
    wv.scrollView.backgroundColor = [UIColor blackColor];
    wv.scrollView.showsVerticalScrollIndicator = NO;
    wv.scrollView.showsHorizontalScrollIndicator = NO;
    wv.scrollView.bounces = NO;
    wv.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;

    self.webView = wv;
    [self.previewHostView addSubview:wv];
    [self layoutWebViewInStage];
}

- (void)layoutWebViewInStage {
    if (!self.webView) return;
    const CGRect hostBounds = self.previewHostView.bounds;
    if (hostBounds.size.width < 4.0 || hostBounds.size.height < 4.0) return;

    const CGFloat lw = MAX(128.0, self.logicalViewportSize.width);
    const CGFloat lh = MAX(128.0, self.logicalViewportSize.height);

    const CGFloat pad = 8.0;
    const CGFloat availW = MAX(16.0, hostBounds.size.width - pad * 2.0);
    const CGFloat availH = MAX(16.0, hostBounds.size.height - pad * 2.0);
    const CGFloat scale = MIN(availW / lw, availH / lh);

    self.webView.transform = CGAffineTransformIdentity;
    self.webView.bounds = CGRectMake(0.0, 0.0, lw, lh);
    self.webView.center = CGPointMake(hostBounds.size.width * 0.5, hostBounds.size.height * 0.5);
    self.webView.transform = CGAffineTransformMakeScale(scale, scale);
}

- (void)applyViewportForConfig:(const rebase::html2video::ExportConfig &)config {
    auto [lw, lh] = rebase::html2video::computeLogicalViewport(
        config.pixelWidth,
        config.pixelHeight,
        config.viewportMode
    );
    self.logicalViewportSize = CGSizeMake(lw, lh);
    [self layoutWebViewInStage];
}

- (NSURL *)freshStagingFolderWithSubname:(NSString *)subname {
    NSString *tmpRoot = [NSTemporaryDirectory() stringByAppendingPathComponent:@"rebase_html_stage"];
    NSString *folderPath = [tmpRoot stringByAppendingPathComponent:subname];
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:folderPath error:nil];
    [fm createDirectoryAtPath:folderPath withIntermediateDirectories:YES attributes:nil error:nil];
    return [NSURL fileURLWithPath:folderPath isDirectory:YES];
}

- (void)loadRawHtmlString:(NSString *)htmlString title:(NSString *)title {
    if (self.exporting) return;
    NSURL *stageDir = [self freshStagingFolderWithSubname:@"raw_editor"];
    NSURL *indexURL = [stageDir URLByAppendingPathComponent:@"index.html"];
    NSData *utf8 = [(htmlString ?: @"") dataUsingEncoding:NSUTF8StringEncoding];
    [utf8 writeToURL:indexURL atomically:YES];

    self.sourceKind = SourceKind::StagedLocalFile;
    self.stagedHtmlFileURL = indexURL;
    self.stagedReadAccessDirURL = stageDir;
    self.remoteWebURL = nil;
    self.sourceTitle = title.length > 0 ? title : @"Mã HTML trực tiếp";

    [self rebuildWebViewWithDeterministicClock:NO];
    [self.webView loadFileURL:indexURL allowingReadAccessToURL:stageDir];
}

- (BOOL)loadLocalFileOrZipURL:(NSURL *)fileURL errorMessage:(NSString * _Nullable * _Nullable)outError {
    if (self.exporting) {
        if (outError) *outError = @"Đang xuất video, vui lòng đợi hoặc bấm Hủy trước.";
        return NO;
    }
    if (!fileURL) {
        if (outError) *outError = @"Đường dẫn tệp không hợp lệ.";
        return NO;
    }

    const BOOL scoped = [fileURL startAccessingSecurityScopedResource];
    NSString *ext = fileURL.pathExtension.lowercaseString ?: @"";
    NSString *fileName = fileURL.lastPathComponent ?: @"input.html";
    NSFileManager *fm = [NSFileManager defaultManager];

    if ([ext isEqualToString:@"zip"]) {
        NSURL *stageDir = [self freshStagingFolderWithSubname:@"zip_bundle"];
        NSURL *tmpRootURL = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
        NSURL *copiedZip = [tmpRootURL URLByAppendingPathComponent:@"incoming_bundle.zip"];
        [fm removeItemAtURL:copiedZip error:nil];
        NSError *copyErr = nil;
        if (![fm copyItemAtURL:fileURL toURL:copiedZip error:&copyErr]) {
            if (scoped) [fileURL stopAccessingSecurityScopedResource];
            if (outError) *outError = [NSString stringWithFormat:@"Không đọc được file ZIP: %@", copyErr.localizedDescription];
            return NO;
        }
        if (scoped) [fileURL stopAccessingSecurityScopedResource];

        auto zipRes = rebase::html2video::extractZipFileToDirectory(
            copiedZip.path.UTF8String,
            stageDir.path.UTF8String
        );
        [fm removeItemAtURL:copiedZip error:nil];

        if (!zipRes.ok) {
            if (outError) *outError = [NSString stringWithUTF8String:zipRes.errorMessage.c_str()];
            return NO;
        }

        NSString *relHtml = [NSString stringWithUTF8String:zipRes.primaryHtmlRelativePath.c_str()];
        NSURL *entryURL = [stageDir URLByAppendingPathComponent:relHtml];

        self.sourceKind = SourceKind::StagedLocalFile;
        self.stagedHtmlFileURL = entryURL;
        self.stagedReadAccessDirURL = stageDir;
        self.remoteWebURL = nil;
        self.sourceTitle = [NSString stringWithFormat:@"%@ (%@)", fileName, relHtml];

        [self rebuildWebViewWithDeterministicClock:NO];
        [self.webView loadFileURL:entryURL allowingReadAccessToURL:stageDir];
        return YES;
    }

    // Single HTML / HTM / text file
    NSURL *stageDir = [self freshStagingFolderWithSubname:@"single_file"];
    NSString *safeName = ([ext isEqualToString:@"html"] || [ext isEqualToString:@"htm"])
        ? fileName
        : @"index.html";
    NSURL *destURL = [stageDir URLByAppendingPathComponent:safeName];
    NSError *copyErr = nil;
    if (![fm copyItemAtURL:fileURL toURL:destURL error:&copyErr]) {
        NSData *rawData = [NSData dataWithContentsOfURL:fileURL];
        if (!rawData || ![rawData writeToURL:destURL atomically:YES]) {
            if (scoped) [fileURL stopAccessingSecurityScopedResource];
            if (outError) *outError = [NSString stringWithFormat:@"Không thể mở tệp HTML: %@", copyErr.localizedDescription];
            return NO;
        }
    }
    if (scoped) [fileURL stopAccessingSecurityScopedResource];

    self.sourceKind = SourceKind::StagedLocalFile;
    self.stagedHtmlFileURL = destURL;
    self.stagedReadAccessDirURL = stageDir;
    self.remoteWebURL = nil;
    self.sourceTitle = fileName;

    [self rebuildWebViewWithDeterministicClock:NO];
    [self.webView loadFileURL:destURL allowingReadAccessToURL:stageDir];
    return YES;
}

- (void)loadRemoteURL:(NSURL *)remoteURL {
    if (self.exporting || !remoteURL) return;
    self.sourceKind = SourceKind::RemoteWebURL;
    self.remoteWebURL = remoteURL;
    self.stagedHtmlFileURL = nil;
    self.stagedReadAccessDirURL = nil;
    self.sourceTitle = remoteURL.host ?: remoteURL.absoluteString;

    [self rebuildWebViewWithDeterministicClock:NO];
    NSURLRequest *req = [NSURLRequest requestWithURL:remoteURL
                                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                     timeoutInterval:25.0];
    [self.webView loadRequest:req];
}

- (void)reloadCurrentSource {
    if (self.exporting) return;
    [self triggerNavigationOnCurrentWebView];
}

- (void)triggerNavigationOnCurrentWebView {
    if (self.sourceKind == SourceKind::RemoteWebURL && self.remoteWebURL) {
        NSURLRequest *req = [NSURLRequest requestWithURL:self.remoteWebURL
                                             cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                         timeoutInterval:25.0];
        [self.webView loadRequest:req];
    } else if (self.stagedHtmlFileURL && self.stagedReadAccessDirURL) {
        [self.webView loadFileURL:self.stagedHtmlFileURL allowingReadAccessToURL:self.stagedReadAccessDirURL];
    }
}

#pragma mark - WKNavigationDelegate

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (webView != self.webView) return;
    if (self.pendingNavigationReadyBlock) {
        auto cb = self.pendingNavigationReadyBlock;
        self.pendingNavigationReadyBlock = nil;
        cb(nil);
    }
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (webView != self.webView) return;
    if (error.code == NSURLErrorCancelled) return;
    if (self.pendingNavigationReadyBlock) {
        auto cb = self.pendingNavigationReadyBlock;
        self.pendingNavigationReadyBlock = nil;
        cb(error);
    }
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (webView != self.webView) return;
    if (error.code == NSURLErrorCancelled) return;
    if (self.pendingNavigationReadyBlock) {
        auto cb = self.pendingNavigationReadyBlock;
        self.pendingNavigationReadyBlock = nil;
        cb(error);
    }
}

#pragma mark - Video Export Pipeline

- (void)startExportWithConfig:(const rebase::html2video::ExportConfig &)rawConfig
                 outputFolder:(NSURL *)outputFolderURL
                     progress:(HtmlExportProgressBlock)progressBlock
                   completion:(HtmlExportCompletionBlock)completionBlock {
    if (self.exporting) {
        completionBlock(NO, nil, @"Một tiến trình xuất video khác đang chạy.");
        return;
    }
    if (self.sourceKind == SourceKind::StagedLocalFile && !self.stagedHtmlFileURL) {
        completionBlock(NO, nil, @"Chưa có nội dung HTML để chuyển đổi.");
        return;
    }

    rebase::html2video::ExportConfig cfg = rawConfig;
    auto [pw, ph] = rebase::html2video::sanitizeDimensions(cfg.pixelWidth, cfg.pixelHeight);
    cfg.pixelWidth = pw;
    cfg.pixelHeight = ph;
    cfg.fps = rebase::html2video::sanitizeFps(cfg.fps);

    self.activeConfig = cfg;
    self.totalFramesToRender = rebase::html2video::computeTotalFrames(cfg.durationSeconds, cfg.fps);
    self.currentFrameIndex = 0;
    self.lastAppendedLiveTick = -1;
    self.cancelRequested = NO;
    self.exporting = YES;
    self.progressHandler = progressBlock;
    self.completionHandler = completionBlock;

    dispatch_async(dispatch_get_main_queue(), ^{
        [UIApplication sharedApplication].idleTimerDisabled = YES;
    });

    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtURL:outputFolderURL withIntermediateDirectories:YES attributes:nil error:nil];

    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"yyyyMMdd_HHmmss";
    NSString *stamp = [df stringFromDate:[NSDate date]];
    NSString *outFileName = [NSString stringWithFormat:@"HTML2Video_%@_%dx%d_%dfps.mp4",
                             stamp, cfg.pixelWidth, cfg.pixelHeight, cfg.fps];
    NSURL *outURL = [outputFolderURL URLByAppendingPathComponent:outFileName];
    [fm removeItemAtURL:outURL error:nil];
    self.activeOutputURL = outURL;

    NSError *writerErr = nil;
    AVAssetWriter *writer = [[AVAssetWriter alloc] initWithURL:outURL fileType:AVFileTypeMPEG4 error:&writerErr];
    if (!writer || writerErr) {
        [self finishWithSuccess:NO error:[NSString stringWithFormat:@"Không tạo được bộ ghi MP4: %@", writerErr.localizedDescription]];
        return;
    }
    writer.shouldOptimizeForNetworkUse = YES;

    const int bitrate = rebase::html2video::computeTargetBitrate(cfg.pixelWidth, cfg.pixelHeight, cfg.fps, cfg.qualityTier);
    NSDictionary *compressionProps = @{
        AVVideoAverageBitRateKey: @(bitrate),
        AVVideoExpectedSourceFrameRateKey: @(cfg.fps),
        AVVideoMaxKeyFrameIntervalKey: @(cfg.fps * 2),
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
    };
    NSDictionary *videoSettings = @{
        AVVideoCodecKey: AVVideoCodecTypeH264,
        AVVideoWidthKey: @(cfg.pixelWidth),
        AVVideoHeightKey: @(cfg.pixelHeight),
        AVVideoCompressionPropertiesKey: compressionProps
    };

    AVAssetWriterInput *vInput = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo
                                                                    outputSettings:videoSettings];
    vInput.expectsMediaDataInRealTime = NO;

    if (![writer canAddInput:vInput]) {
        [self finishWithSuccess:NO error:@"Thiết bị không hỗ trợ cấu hình nén H.264 ở độ phân giải này."];
        return;
    }
    [writer addInput:vInput];

    NSDictionary *pbAttrs = @{
        (NSString *)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
        (NSString *)kCVPixelBufferWidthKey: @(cfg.pixelWidth),
        (NSString *)kCVPixelBufferHeightKey: @(cfg.pixelHeight),
        (NSString *)kCVPixelBufferCGImageCompatibilityKey: @YES,
        (NSString *)kCVPixelBufferCGBitmapContextCompatibilityKey: @YES,
        (NSString *)kCVPixelBufferIOSurfacePropertiesKey: @{}
    };
    AVAssetWriterInputPixelBufferAdaptor *adaptor =
        [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:vInput
                                                                         sourcePixelBufferAttributes:pbAttrs];

    if (![writer startWriting]) {
        [self finishWithSuccess:NO error:[NSString stringWithFormat:@"Không thể bắt đầu ghi MP4: %@", writer.error.localizedDescription]];
        return;
    }
    [writer startSessionAtSourceTime:kCMTimeZero];

    self.assetWriter = writer;
    self.videoWriterInput = vInput;
    self.pixelBufferAdaptor = adaptor;

    [self applyViewportForConfig:cfg];
    const BOOL useDeterministic = (cfg.timingMode == rebase::html2video::TimingMode::DeterministicFrameStep);
    [self rebuildWebViewWithDeterministicClock:useDeterministic];

    __weak __typeof__(self) weakSelf = self;
    __block BOOL didTriggerReady = NO;

    self.pendingNavigationReadyBlock = ^(NSError * _Nullable navError) {
        if (didTriggerReady) return;
        didTriggerReady = YES;
        __strong __typeof__(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.exporting) return;
        if (navError) {
            [strongSelf finishWithSuccess:NO error:[NSString stringWithFormat:@"Lỗi tải nội dung HTML: %@", navError.localizedDescription]];
            return;
        }
        [strongSelf waitForFontsAndBeginCapture];
    };

    [self triggerNavigationOnCurrentWebView];

    // Safety navigation timeout (15s) in case an external CDN stalls indefinitely
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (didTriggerReady) return;
        didTriggerReady = YES;
        __strong __typeof__(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.exporting) return;
        strongSelf.pendingNavigationReadyBlock = nil;
        [strongSelf waitForFontsAndBeginCapture];
    });
}

- (void)waitForFontsAndBeginCapture {
    if (self.cancelRequested || !self.exporting) {
        [self finishWithSuccess:NO error:@"Đã hủy xuất video."];
        return;
    }

    const double warmup = std::clamp(self.activeConfig.warmupDelaySeconds, 0.15, 3.0);
    __weak __typeof__(self) weakSelf = self;
    [self.webView evaluateJavaScript:@"(document.fonts && document.fonts.ready) ? true : true"
                   completionHandler:^(__unused id result, __unused NSError *error) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(warmup * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong __typeof__(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !strongSelf.exporting) return;
            strongSelf.exportStartWallTime = CFAbsoluteTimeGetCurrent();
            [strongSelf captureNextFrame];
        });
    }];
}

- (double)computeScrollRatioForFrame:(int)frameIdx total:(int)totalFrames mode:(rebase::html2video::ScrollMode)mode {
    if (mode == rebase::html2video::ScrollMode::FixedViewport || totalFrames <= 1) {
        return 0.0;
    }
    return rebase::html2video::computeScrollY(frameIdx, totalFrames, 1.0, mode);
}

- (void)captureNextFrame {
    if (self.cancelRequested) {
        [self finishWithSuccess:NO error:@"Đã hủy xuất video."];
        return;
    }

    if (self.currentFrameIndex >= self.totalFramesToRender) {
        [self finalizeVideoFile];
        return;
    }

    const auto &cfg = self.activeConfig;
    const int idx = self.currentFrameIndex;
    const int total = self.totalFramesToRender;
    const BOOL applyScroll = (cfg.scrollMode != rebase::html2video::ScrollMode::FixedViewport);
    const double scrollRatio = [self computeScrollRatioForFrame:idx total:total mode:cfg.scrollMode];

    __weak __typeof__(self) weakSelf = self;

    if (cfg.timingMode == rebase::html2video::TimingMode::DeterministicFrameStep) {
        const double targetMs = (static_cast<double>(idx) * 1000.0) / static_cast<double>(cfg.fps);
        NSString *stepJS = [NSString stringWithFormat:
                            @"window.__rebaseStepTo ? window.__rebaseStepTo(%.4f, %.6f, %@) : 'no_hook'",
                            targetMs,
                            scrollRatio,
                            applyScroll ? @"true" : @"false"];
        [self.webView evaluateJavaScript:stepJS completionHandler:^(__unused id res, __unused NSError *err) {
            __strong __typeof__(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !strongSelf.exporting) return;
            [strongSelf takeWebViewSnapshotAndAppendForFrame:idx];
        }];
    } else {
        // Live real-time mode: pace frames against wall-clock so duration matches real time
        const double targetSec = static_cast<double>(idx) / static_cast<double>(cfg.fps);
        const double elapsedSec = CFAbsoluteTimeGetCurrent() - self.exportStartWallTime;
        const double waitSec = targetSec - elapsedSec;

        auto proceedBlock = ^{
            __strong __typeof__(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !strongSelf.exporting) return;
            if (applyScroll) {
                NSString *scrollJS = [NSString stringWithFormat:@"%@(%.6f);",
                                      [NSString stringWithUTF8String:rebase::html2video::kLiveScrollHelperJS],
                                      scrollRatio];
                [strongSelf.webView evaluateJavaScript:scrollJS completionHandler:^(__unused id r, __unused NSError *e) {
                    [strongSelf takeWebViewSnapshotAndAppendForFrame:idx];
                }];
            } else {
                [strongSelf takeWebViewSnapshotAndAppendForFrame:idx];
            }
        };

        if (waitSec > 0.004) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(waitSec * NSEC_PER_SEC)),
                           dispatch_get_main_queue(),
                           proceedBlock);
        } else {
            proceedBlock();
        }
    }
}

- (void)takeWebViewSnapshotAndAppendForFrame:(int)frameIdx {
    if (self.cancelRequested || !self.exporting) {
        [self finishWithSuccess:NO error:@"Đã hủy xuất video."];
        return;
    }

    const auto &cfg = self.activeConfig;
    WKSnapshotConfiguration *snapCfg = [[WKSnapshotConfiguration alloc] init];
    snapCfg.rect = CGRectMake(0.0, 0.0, self.logicalViewportSize.width, self.logicalViewportSize.height);
    CGFloat screenScale = [UIScreen mainScreen].scale;
    if (screenScale < 1.0) screenScale = 2.0;
    snapCfg.snapshotWidth = @(std::ceil(static_cast<double>(cfg.pixelWidth) / static_cast<double>(screenScale)));
    snapCfg.afterScreenUpdates = YES;

    __weak __typeof__(self) weakSelf = self;
    [self.webView takeSnapshotWithConfiguration:snapCfg completionHandler:^(UIImage * _Nullable image, __unused NSError * _Nullable error) {
        __strong __typeof__(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.exporting) return;

        UIImage *finalImage = image;
        if (!finalImage) {
            // Fallback draw hierarchy if WebContent IPC missed one frame
            UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
            fmt.scale = screenScale;
            fmt.opaque = YES;
            UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:strongSelf.logicalViewportSize format:fmt];
            finalImage = [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
                [strongSelf.webView drawViewHierarchyInRect:CGRectMake(0, 0, strongSelf.logicalViewportSize.width, strongSelf.logicalViewportSize.height)
                                         afterScreenUpdates:NO];
            }];
        }

        [strongSelf appendSnapshotImage:finalImage forFrameIndex:frameIdx retryCount:0];
    }];
}

- (void)appendSnapshotImage:(UIImage *)image forFrameIndex:(int)frameIdx retryCount:(int)retryCount {
    if (self.cancelRequested || !self.exporting) {
        [self finishWithSuccess:NO error:@"Đã hủy xuất video."];
        return;
    }
    if (!self.assetWriter || self.assetWriter.status == AVAssetWriterStatusFailed) {
        NSString *errDesc = self.assetWriter.error.localizedDescription ?: @"Bộ mã hóa H.264 gặp lỗi.";
        [self finishWithSuccess:NO error:errDesc];
        return;
    }

    if (!self.videoWriterInput.isReadyForMoreMediaData) {
        if (retryCount > 250) {
            [self finishWithSuccess:NO error:@"Bộ ghi video bị nghẽn quá thời gian chờ."];
            return;
        }
        __weak __typeof__(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
            [weakSelf appendSnapshotImage:image forFrameIndex:frameIdx retryCount:retryCount + 1];
        });
        return;
    }

    BOOL appendOK = NO;
    @autoreleasepool {
        const auto &cfg = self.activeConfig;
        CVPixelBufferRef pixelBuffer = NULL;
        CVReturn cvStatus = kCVReturnError;

        if (self.pixelBufferAdaptor.pixelBufferPool != NULL) {
            cvStatus = CVPixelBufferPoolCreatePixelBuffer(
                kCFAllocatorDefault,
                self.pixelBufferAdaptor.pixelBufferPool,
                &pixelBuffer
            );
        }
        if (cvStatus != kCVReturnSuccess || pixelBuffer == NULL) {
            NSDictionary *attrs = @{
                (NSString *)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
                (NSString *)kCVPixelBufferWidthKey: @(cfg.pixelWidth),
                (NSString *)kCVPixelBufferHeightKey: @(cfg.pixelHeight),
                (NSString *)kCVPixelBufferCGImageCompatibilityKey: @YES,
                (NSString *)kCVPixelBufferCGBitmapContextCompatibilityKey: @YES
            };
            cvStatus = CVPixelBufferCreate(
                kCFAllocatorDefault,
                cfg.pixelWidth,
                cfg.pixelHeight,
                kCVPixelFormatType_32BGRA,
                (__bridge CFDictionaryRef)attrs,
                &pixelBuffer
            );
        }

        if (cvStatus == kCVReturnSuccess && pixelBuffer != NULL) {
            CVPixelBufferLockBaseAddress(pixelBuffer, 0);
            void *baseAddr = CVPixelBufferGetBaseAddress(pixelBuffer);
            const size_t bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer);
            CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
            CGContextRef ctx = CGBitmapContextCreate(
                baseAddr,
                static_cast<size_t>(cfg.pixelWidth),
                static_cast<size_t>(cfg.pixelHeight),
                8,
                bytesPerRow,
                colorSpace,
                static_cast<CGBitmapInfo>(kCGBitmapByteOrder32Little) |
                static_cast<CGBitmapInfo>(kCGImageAlphaPremultipliedFirst)
            );

            if (ctx != NULL) {
                const CGFloat bgR = ((cfg.backgroundRgba >> 24) & 0xFF) / 255.0;
                const CGFloat bgG = ((cfg.backgroundRgba >> 16) & 0xFF) / 255.0;
                const CGFloat bgB = ((cfg.backgroundRgba >> 8) & 0xFF) / 255.0;
                CGContextSetRGBFillColor(ctx, bgR, bgG, bgB, 1.0);
                CGContextFillRect(ctx, CGRectMake(0, 0, cfg.pixelWidth, cfg.pixelHeight));

                CGImageRef cgImg = image.CGImage;
                if (cgImg != NULL) {
                    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
                    CGContextDrawImage(ctx, CGRectMake(0, 0, cfg.pixelWidth, cfg.pixelHeight), cgImg);
                }
                CGContextRelease(ctx);
            }
            CGColorSpaceRelease(colorSpace);
            CVPixelBufferUnlockBaseAddress(pixelBuffer, 0);

            CMTime pts;
            if (cfg.timingMode == rebase::html2video::TimingMode::DeterministicFrameStep) {
                pts = CMTimeMake(frameIdx, cfg.fps);
            } else {
                const double elapsed = MAX(0.0, CFAbsoluteTimeGetCurrent() - self.exportStartWallTime);
                int64_t tick = (frameIdx == 0) ? 0 : static_cast<int64_t>(std::llround(elapsed * 600.0));
                if (tick <= self.lastAppendedLiveTick) {
                    tick = self.lastAppendedLiveTick + 1;
                }
                self.lastAppendedLiveTick = tick;
                pts = CMTimeMake(tick, 600);
            }

            appendOK = [self.pixelBufferAdaptor appendPixelBuffer:pixelBuffer withPresentationTime:pts];
            CVPixelBufferRelease(pixelBuffer);
        }
    }

    if (!appendOK) {
        NSString *errMsg = self.assetWriter.error.localizedDescription ?: @"Không thể ghi khung hình vào tệp MP4.";
        [self finishWithSuccess:NO error:errMsg];
        return;
    }

    self.currentFrameIndex = frameIdx + 1;
    const double elapsedWall = CFAbsoluteTimeGetCurrent() - self.exportStartWallTime;
    if (self.progressHandler) {
        self.progressHandler(self.currentFrameIndex, self.totalFramesToRender, elapsedWall);
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        [self captureNextFrame];
    });
}

- (void)finalizeVideoFile {
    [self.videoWriterInput markAsFinished];
    __weak __typeof__(self) weakSelf = self;
    [self.assetWriter finishWritingWithCompletionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong __typeof__(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (strongSelf.assetWriter.status == AVAssetWriterStatusCompleted) {
                [strongSelf finishWithSuccess:YES error:nil];
            } else {
                NSString *msg = strongSelf.assetWriter.error.localizedDescription ?: @"Không thể đóng gói tệp MP4 cuối cùng.";
                [strongSelf finishWithSuccess:NO error:msg];
            }
        });
    }];
}

- (void)cancelExport {
    if (!self.exporting) return;
    self.cancelRequested = YES;
}

- (void)finishWithSuccess:(BOOL)success error:(NSString * _Nullable)errorMessage {
    [UIApplication sharedApplication].idleTimerDisabled = NO;

    NSURL *outURL = self.activeOutputURL;
    if (!success) {
        if (self.assetWriter && self.assetWriter.status == AVAssetWriterStatusWriting) {
            [self.assetWriter cancelWriting];
        }
        if (outURL) {
            [[NSFileManager defaultManager] removeItemAtURL:outURL error:nil];
        }
    }

    self.assetWriter = nil;
    self.videoWriterInput = nil;
    self.pixelBufferAdaptor = nil;
    self.pendingNavigationReadyBlock = nil;
    self.exporting = NO;
    self.cancelRequested = NO;

    // Restore normal real-time interactive preview clock after export finishes
    [self rebuildWebViewWithDeterministicClock:NO];
    [self triggerNavigationOnCurrentWebView];

    HtmlExportCompletionBlock cb = self.completionHandler;
    self.completionHandler = nil;
    self.progressHandler = nil;

    if (cb) {
        cb(success, success ? outURL : nil, errorMessage);
    }
}

@end
