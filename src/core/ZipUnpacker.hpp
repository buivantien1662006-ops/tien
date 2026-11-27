// C++20 | HTML2Video (iOS arm64) | iOS 14.0+ | RFC 1951 Deflate & ZIP Reader
#pragma once

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace rebase::html2video {

struct ZipExtractResult {
    bool ok = false;
    std::string errorMessage;
    std::vector<std::string> extractedRelativePaths;
    std::string primaryHtmlRelativePath;
};

// Sanitizes an archive entry path to prevent Zip-Slip traversal ("..", absolute paths, NUL bytes).
// Returns empty string if unsafe or directory-only.
std::string sanitizeArchiveRelativePath(const std::string& rawEntryName);

// Pure C++20 ZIP (Stored + RFC 1951 Deflate) extractor into destinationDir.
ZipExtractResult extractZipBufferToDirectory(
    const uint8_t* zipData,
    size_t zipSize,
    const std::string& destinationDir
);

ZipExtractResult extractZipFileToDirectory(
    const std::string& zipFilePath,
    const std::string& destinationDir
);

} // namespace rebase::html2video
