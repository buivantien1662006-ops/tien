// C++20 | HTML2Video (iOS arm64) | iOS 14.0+ | WebKit + VideoToolbox H.264
#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <string>
#include <utility>
#include <vector>

namespace rebase::html2video {

enum class ScrollMode : int {
    FixedViewport = 0,
    AutoScrollLinear = 1,
    AutoScrollSmooth = 2
};

enum class TimingMode : int {
    DeterministicFrameStep = 0,
    LiveRealTime = 1
};

enum class ViewportScaleMode : int {
    MobileRetina = 0,   // CSS logical width ~390-430pt rendered crisp at high pixel density
    Desktop1To1 = 1     // CSS pixels == output video pixels (e.g. 1920x1080)
};

struct ExportConfig {
    int pixelWidth = 1080;
    int pixelHeight = 1920;
    int fps = 30;
    double durationSeconds = 6.0;
    int qualityTier = 1; // 0 = Standard, 1 = High, 2 = Ultra
    ScrollMode scrollMode = ScrollMode::FixedViewport;
    TimingMode timingMode = TimingMode::DeterministicFrameStep;
    ViewportScaleMode viewportMode = ViewportScaleMode::MobileRetina;
    double warmupDelaySeconds = 0.6;
    uint32_t backgroundRgba = 0x0B0E17FFu;
};

inline std::pair<int, int> sanitizeDimensions(int width, int height) noexcept {
    int w = std::clamp(width, 128, 3840);
    int h = std::clamp(height, 128, 3840);
    w &= ~1;
    h &= ~1;
    if (w < 128) w = 128;
    if (h < 128) h = 128;
    return {w, h};
}

inline std::pair<double, double> computeLogicalViewport(
    int pixelWidth,
    int pixelHeight,
    ViewportScaleMode mode
) noexcept {
    auto [pw, ph] = sanitizeDimensions(pixelWidth, pixelHeight);
    if (mode == ViewportScaleMode::Desktop1To1) {
        return {static_cast<double>(pw), static_cast<double>(ph)};
    }
    // Mobile Retina: target ~390pt on shorter side for crisp 2x-3x rendering
    const double shorter = static_cast<double>(std::min(pw, ph));
    double factor = shorter / 390.0;
    if (factor < 1.0) factor = 1.0;
    if (factor > 3.5) factor = 3.5;
    const double lw = std::round(static_cast<double>(pw) / factor);
    const double lh = std::round(static_cast<double>(ph) / factor);
    return {std::max(240.0, lw), std::max(240.0, lh)};
}

inline int sanitizeFps(int fps) noexcept {
    return std::clamp(fps, 1, 60);
}

inline int computeTotalFrames(double durationSeconds, int fps) noexcept {
    const int safeFps = sanitizeFps(fps);
    if (!std::isfinite(durationSeconds) || durationSeconds <= 0.1) {
        return safeFps;
    }
    const double clampedSec = std::min(durationSeconds, 300.0);
    const long long raw = static_cast<long long>(std::llround(clampedSec * static_cast<double>(safeFps)));
    return static_cast<int>(std::clamp(raw, 1LL, 18000LL));
}

inline int computeTargetBitrate(int pixelWidth, int pixelHeight, int fps, int qualityTier) noexcept {
    auto [w, h] = sanitizeDimensions(pixelWidth, pixelHeight);
    const int safeFps = sanitizeFps(fps);
    // Bits-per-pixel-per-frame baseline for clean H.264 text/UI edges
    double bppf = 0.14;
    if (qualityTier <= 0) {
        bppf = 0.09;
    } else if (qualityTier >= 2) {
        bppf = 0.22;
    }
    const double raw = static_cast<double>(w) * static_cast<double>(h) * static_cast<double>(safeFps) * bppf;
    const long long clamped = static_cast<long long>(std::clamp(raw, 1500000.0, 35000000.0));
    return static_cast<int>(clamped);
}

inline double computeScrollY(
    int frameIndex,
    int totalFrames,
    double maxScrollY,
    ScrollMode mode
) noexcept {
    if (mode == ScrollMode::FixedViewport || !std::isfinite(maxScrollY) || maxScrollY <= 0.5) {
        return 0.0;
    }
    if (totalFrames <= 1) {
        return 0.0;
    }
    const double progress = std::clamp(
        static_cast<double>(frameIndex) / static_cast<double>(totalFrames - 1),
        0.0,
        1.0
    );
    if (mode == ScrollMode::AutoScrollLinear) {
        return progress * maxScrollY;
    }
    // Smooth mode: 7% hold at top, 86% cosine ease-in-out travel, 7% hold at bottom
    constexpr double kHold = 0.07;
    if (progress <= kHold) {
        return 0.0;
    }
    if (progress >= (1.0 - kHold)) {
        return maxScrollY;
    }
    const double t = (progress - kHold) / (1.0 - 2.0 * kHold);
    const double smooth = 0.5 - 0.5 * std::cos(t * 3.14159265358979323846);
    return smooth * maxScrollY;
}

inline std::string pickBestHtmlEntry(const std::vector<std::string>& relativeFiles) {
    std::string best;
    int bestRank = 999;

    auto toLowerAscii = [](const std::string& s) {
        std::string out = s;
        for (char& c : out) {
            if (c >= 'A' && c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
        }
        return out;
    };

    for (const auto& path : relativeFiles) {
        const std::string low = toLowerAscii(path);
        const bool isHtml = (low.size() >= 5 && low.substr(low.size() - 5) == ".html") ||
                            (low.size() >= 4 && low.substr(low.size() - 4) == ".htm");
        if (!isHtml) continue;
        if (low.find("__macosx/") == 0 || low.find("/._") != std::string::npos) continue;

        const size_t slashCount = static_cast<size_t>(std::count(low.begin(), low.end(), '/'));
        const size_t lastSlash = low.find_last_of('/');
        const std::string base = (lastSlash == std::string::npos) ? low : low.substr(lastSlash + 1);

        int rank = 50 + static_cast<int>(slashCount) * 5;
        if (base == "index.html" || base == "index.htm") {
            rank = static_cast<int>(slashCount) * 2;
        } else if (base == "main.html" || base == "home.html") {
            rank = 10 + static_cast<int>(slashCount) * 2;
        }
        if (rank < bestRank) {
            bestRank = rank;
            best = path;
        }
    }
    return best;
}

} // namespace rebase::html2video
