// Objective-C++20 | HTML2Video (iOS arm64) | iOS 14.0+ | WKWebView + AVAssetWriter
#pragma once

#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#include "core/RenderConfig.hpp"

NS_ASSUME_NONNULL_BEGIN

typedef void (^HtmlExportProgressBlock)(int currentFrame, int totalFrames, double elapsedSeconds);
typedef void (^HtmlExportCompletionBlock)(BOOL success, NSURL * _Nullable outputVideoURL, NSString * _Nullable errorMessage);

@interface HtmlVideoExporter : NSObject

@property (nonatomic, readonly) UIView *previewContainerView;
@property (nonatomic, readonly) BOOL isExporting;
@property (nonatomic, copy, readonly) NSString *currentSourceTitle;

- (instancetype)init;

// Updates preview aspect & logical viewport layout when resolution/viewport mode changes.
- (void)applyViewportForConfig:(const rebase::html2video::ExportConfig &)config;

// Input loaders
- (void)loadRawHtmlString:(NSString *)htmlString title:(NSString *)title;
- (BOOL)loadLocalFileOrZipURL:(NSURL *)fileURL errorMessage:(NSString * _Nullable * _Nullable)outError;
- (void)loadRemoteURL:(NSURL *)remoteURL;
- (void)reloadCurrentSource;

// Export control
- (void)startExportWithConfig:(const rebase::html2video::ExportConfig &)config
                 outputFolder:(NSURL *)outputFolderURL
                     progress:(HtmlExportProgressBlock)progressBlock
                   completion:(HtmlExportCompletionBlock)completionBlock;

- (void)cancelExport;

@end

NS_ASSUME_NONNULL_END
