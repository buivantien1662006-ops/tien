// C++20 | HTML2Video (iOS arm64) | iOS 14.0+ | RFC 1951 Deflate & ZIP Reader
#include "core/ZipUnpacker.hpp"
#include "core/RenderConfig.hpp"

#include <algorithm>
#include <array>
#include <cstring>
#include <filesystem>
#include <fstream>

namespace rebase::html2video {

namespace {

inline uint16_t readU16LE(const uint8_t* p) noexcept {
    return static_cast<uint16_t>(p[0]) | (static_cast<uint16_t>(p[1]) << 8);
}

inline uint32_t readU32LE(const uint8_t* p) noexcept {
    return static_cast<uint32_t>(p[0]) |
           (static_cast<uint32_t>(p[1]) << 8) |
           (static_cast<uint32_t>(p[2]) << 16) |
           (static_cast<uint32_t>(p[3]) << 24);
}

struct BitReader {
    const uint8_t* data = nullptr;
    size_t size = 0;
    size_t bytePos = 0;
    uint32_t bitBuf = 0;
    int bitCount = 0;

    bool ensureBits(int n) noexcept {
        while (bitCount < n) {
            if (bytePos >= size) return false;
            bitBuf |= static_cast<uint32_t>(data[bytePos++]) << bitCount;
            bitCount += 8;
        }
        return true;
    }

    uint32_t peekBits(int n) const noexcept {
        return bitBuf & ((1u << n) - 1u);
    }

    void dropBits(int n) noexcept {
        bitBuf >>= n;
        bitCount -= n;
    }

    bool readBits(int n, uint32_t& out) noexcept {
        if (n == 0) {
            out = 0;
            return true;
        }
        if (!ensureBits(n)) return false;
        out = peekBits(n);
        dropBits(n);
        return true;
    }

    void alignToByte() noexcept {
        const int rem = bitCount & 7;
        if (rem > 0) {
            dropBits(rem);
        }
    }
};

struct HuffmanTree {
    static constexpr int kMaxBits = 15;
    std::array<int, kMaxBits + 1> count{};
    std::vector<uint16_t> symbols;

    bool build(const uint8_t* lengths, int numSymbols) {
        count.fill(0);
        for (int i = 0; i < numSymbols; ++i) {
            if (lengths[i] > kMaxBits) return false;
            if (lengths[i] > 0) count[lengths[i]]++;
        }

        int left = 1;
        for (int len = 1; len <= kMaxBits; ++len) {
            left <<= 1;
            left -= count[len];
            if (left < 0) return false;
        }

        std::array<int, kMaxBits + 1> offsets{};
        int sum = 0;
        for (int len = 1; len <= kMaxBits; ++len) {
            offsets[len] = sum;
            sum += count[len];
        }

        symbols.assign(static_cast<size_t>(sum), 0);
        for (int sym = 0; sym < numSymbols; ++sym) {
            const uint8_t len = lengths[sym];
            if (len != 0) {
                symbols[static_cast<size_t>(offsets[len]++)] = static_cast<uint16_t>(sym);
            }
        }
        return true;
    }

    bool decode(BitReader& br, uint16_t& outSym) const noexcept {
        int code = 0;
        int first = 0;
        int index = 0;
        for (int len = 1; len <= kMaxBits; ++len) {
            uint32_t bit = 0;
            if (!br.readBits(1, bit)) return false;
            code |= static_cast<int>(bit);
            const int c = count[static_cast<size_t>(len)];
            if (code - c < first) {
                const size_t idx = static_cast<size_t>(index + (code - first));
                if (idx >= symbols.size()) return false;
                outSym = symbols[idx];
                return true;
            }
            index += c;
            first += c;
            first <<= 1;
            code <<= 1;
        }
        return false;
    }
};

bool inflateRawDeflate(
    const uint8_t* compData,
    size_t compSize,
    size_t expectedUncompSize,
    size_t maxAllowedSize,
    std::vector<uint8_t>& out
) {
    out.clear();
    if (expectedUncompSize > maxAllowedSize) return false;
    out.reserve(std::min(expectedUncompSize, static_cast<size_t>(16 * 1024 * 1024)));

    static constexpr int kLenBase[29] = {
        3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
        35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258
    };
    static constexpr int kLenExtra[29] = {
        0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
        3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0
    };
    static constexpr int kDistBase[30] = {
        1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
        257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145,
        8193, 12289, 16385, 24577
    };
    static constexpr int kDistExtra[30] = {
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
        7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13
    };
    static constexpr int kCodeOrder[19] = {
        16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15
    };

    BitReader br{compData, compSize, 0, 0, 0};
    bool finalBlock = false;

    while (!finalBlock) {
        uint32_t bfinal = 0;
        uint32_t btype = 0;
        if (!br.readBits(1, bfinal) || !br.readBits(2, btype)) return false;
        finalBlock = (bfinal != 0);

        if (btype == 0) {
            br.alignToByte();
            uint32_t len = 0;
            uint32_t nlen = 0;
            if (!br.readBits(16, len) || !br.readBits(16, nlen)) return false;
            if ((len ^ 0xFFFFu) != nlen) return false;
            if (out.size() + len > maxAllowedSize) return false;
            for (uint32_t i = 0; i < len; ++i) {
                uint32_t byteVal = 0;
                if (!br.readBits(8, byteVal)) return false;
                out.push_back(static_cast<uint8_t>(byteVal));
            }
        } else if (btype == 1 || btype == 2) {
            HuffmanTree litLenTree;
            HuffmanTree distTree;

            if (btype == 1) {
                std::array<uint8_t, 288> litLengths{};
                for (int i = 0; i <= 143; ++i) litLengths[static_cast<size_t>(i)] = 8;
                for (int i = 144; i <= 255; ++i) litLengths[static_cast<size_t>(i)] = 9;
                for (int i = 256; i <= 279; ++i) litLengths[static_cast<size_t>(i)] = 7;
                for (int i = 280; i <= 287; ++i) litLengths[static_cast<size_t>(i)] = 8;
                std::array<uint8_t, 32> distLengths{};
                distLengths.fill(5);
                if (!litLenTree.build(litLengths.data(), 288)) return false;
                if (!distTree.build(distLengths.data(), 32)) return false;
            } else {
                uint32_t hlit = 0, hdist = 0, hclen = 0;
                if (!br.readBits(5, hlit) || !br.readBits(5, hdist) || !br.readBits(4, hclen)) return false;
                const int numLit = static_cast<int>(hlit) + 257;
                const int numDist = static_cast<int>(hdist) + 1;
                const int numClen = static_cast<int>(hclen) + 4;
                if (numLit > 286 || numDist > 30) return false;

                std::array<uint8_t, 19> codeLengths{};
                for (int i = 0; i < numClen; ++i) {
                    uint32_t v = 0;
                    if (!br.readBits(3, v)) return false;
                    codeLengths[static_cast<size_t>(kCodeOrder[i])] = static_cast<uint8_t>(v);
                }
                HuffmanTree codeTree;
                if (!codeTree.build(codeLengths.data(), 19)) return false;

                std::vector<uint8_t> allLengths(static_cast<size_t>(numLit + numDist), 0);
                int idx = 0;
                while (idx < numLit + numDist) {
                    uint16_t sym = 0;
                    if (!codeTree.decode(br, sym)) return false;
                    if (sym < 16) {
                        allLengths[static_cast<size_t>(idx++)] = static_cast<uint8_t>(sym);
                    } else {
                        int repeatCount = 0;
                        uint8_t repeatVal = 0;
                        if (sym == 16) {
                            if (idx == 0) return false;
                            uint32_t extra = 0;
                            if (!br.readBits(2, extra)) return false;
                            repeatCount = 3 + static_cast<int>(extra);
                            repeatVal = allLengths[static_cast<size_t>(idx - 1)];
                        } else if (sym == 17) {
                            uint32_t extra = 0;
                            if (!br.readBits(3, extra)) return false;
                            repeatCount = 3 + static_cast<int>(extra);
                        } else if (sym == 18) {
                            uint32_t extra = 0;
                            if (!br.readBits(7, extra)) return false;
                            repeatCount = 11 + static_cast<int>(extra);
                        } else {
                            return false;
                        }
                        if (idx + repeatCount > numLit + numDist) return false;
                        for (int r = 0; r < repeatCount; ++r) {
                            allLengths[static_cast<size_t>(idx++)] = repeatVal;
                        }
                    }
                }
                if (!litLenTree.build(allLengths.data(), numLit)) return false;
                if (!distTree.build(allLengths.data() + numLit, numDist)) return false;
            }

            while (true) {
                uint16_t sym = 0;
                if (!litLenTree.decode(br, sym)) return false;
                if (sym < 256) {
                    if (out.size() + 1 > maxAllowedSize) return false;
                    out.push_back(static_cast<uint8_t>(sym));
                } else if (sym == 256) {
                    break;
                } else {
                    const int lenIdx = static_cast<int>(sym) - 257;
                    if (lenIdx < 0 || lenIdx >= 29) return false;
                    uint32_t lenExtraBits = 0;
                    if (!br.readBits(kLenExtra[lenIdx], lenExtraBits)) return false;
                    const size_t copyLen = static_cast<size_t>(kLenBase[lenIdx] + static_cast<int>(lenExtraBits));

                    uint16_t distSym = 0;
                    if (!distTree.decode(br, distSym)) return false;
                    if (distSym >= 30) return false;
                    uint32_t distExtraBits = 0;
                    if (!br.readBits(kDistExtra[distSym], distExtraBits)) return false;
                    const size_t copyDist = static_cast<size_t>(kDistBase[distSym] + static_cast<int>(distExtraBits));

                    if (copyDist == 0 || copyDist > out.size()) return false;
                    if (out.size() + copyLen > maxAllowedSize) return false;

                    for (size_t i = 0; i < copyLen; ++i) {
                        out.push_back(out[out.size() - copyDist]);
                    }
                }
            }
        } else {
            return false;
        }
    }
    return true;
}

} // namespace

std::string sanitizeArchiveRelativePath(const std::string& rawEntryName) {
    if (rawEntryName.empty()) return {};
    if (rawEntryName.find('\0') != std::string::npos) return {};
    if (rawEntryName.back() == '/' || rawEntryName.back() == '\\') return {};

    std::vector<std::string> parts;
    std::string current;
    for (char ch : rawEntryName) {
        if (ch == '/' || ch == '\\') {
            if (!current.empty()) {
                if (current == ".") {
                    // skip
                } else if (current == ".." || current.find(':') != std::string::npos) {
                    return {};
                } else {
                    parts.push_back(current);
                }
                current.clear();
            }
        } else {
            current.push_back(ch);
        }
    }
    if (!current.empty()) {
        if (current == "." || current == ".." || current.find(':') != std::string::npos) {
            return {};
        }
        parts.push_back(current);
    }

    if (parts.empty()) return {};
    std::string joined;
    for (size_t i = 0; i < parts.size(); ++i) {
        if (i > 0) joined.push_back('/');
        joined += parts[i];
    }
    return joined;
}

ZipExtractResult extractZipBufferToDirectory(
    const uint8_t* zipData,
    size_t zipSize,
    const std::string& destinationDir
) {
    ZipExtractResult res;
    if (!zipData || zipSize < 22) {
        res.errorMessage = "File ZIP không hợp lệ hoặc bị rỗng.";
        return res;
    }

    // Locate End of Central Directory (EOCD) signature 0x06054b50
    const size_t maxComment = std::min<size_t>(zipSize - 22, 65535);
    size_t eocdOffset = static_cast<size_t>(-1);
    for (size_t back = 0; back <= maxComment; ++back) {
        const size_t pos = zipSize - 22 - back;
        if (readU32LE(zipData + pos) == 0x06054B50u) {
            eocdOffset = pos;
            break;
        }
    }
    if (eocdOffset == static_cast<size_t>(-1)) {
        res.errorMessage = "Không tìm thấy bảng mục lục Central Directory trong file ZIP.";
        return res;
    }

    const uint16_t totalEntries = readU16LE(zipData + eocdOffset + 10);
    const uint32_t cdSize = readU32LE(zipData + eocdOffset + 12);
    const uint32_t cdOffset = readU32LE(zipData + eocdOffset + 16);

    if (static_cast<uint64_t>(cdOffset) + static_cast<uint64_t>(cdSize) > zipSize) {
        res.errorMessage = "Cấu trúc Central Directory vượt quá kích thước file ZIP.";
        return res;
    }
    if (totalEntries > 2048) {
        res.errorMessage = "File ZIP chứa quá nhiều tệp con (giới hạn 2048 tệp).";
        return res;
    }

    std::error_code fsErr;
    const std::filesystem::path destRoot(destinationDir);
    std::filesystem::create_directories(destRoot, fsErr);
    if (fsErr) {
        res.errorMessage = "Không thể tạo thư mục giải nén tạm.";
        return res;
    }

    static constexpr size_t kMaxSingleFileBytes = 64 * 1024 * 1024;
    static constexpr size_t kMaxTotalExtractedBytes = 150 * 1024 * 1024;
    size_t totalExtractedBytes = 0;

    size_t cursor = cdOffset;
    for (uint16_t entryIdx = 0; entryIdx < totalEntries; ++entryIdx) {
        if (cursor + 46 > zipSize) break;
        if (readU32LE(zipData + cursor) != 0x02014B50u) {
            res.errorMessage = "Header mục lục ZIP bị hỏng.";
            return res;
        }

        const uint16_t flags = readU16LE(zipData + cursor + 8);
        const uint16_t method = readU16LE(zipData + cursor + 10);
        const uint32_t compSize = readU32LE(zipData + cursor + 20);
        const uint32_t uncompSize = readU32LE(zipData + cursor + 24);
        const uint16_t nameLen = readU16LE(zipData + cursor + 28);
        const uint16_t extraLen = readU16LE(zipData + cursor + 30);
        const uint16_t commentLen = readU16LE(zipData + cursor + 32);
        const uint32_t localHeaderOffset = readU32LE(zipData + cursor + 42);

        if (cursor + 46 + nameLen + extraLen + commentLen > zipSize) {
            res.errorMessage = "Tên tệp trong ZIP vượt quá giới hạn bộ nhớ.";
            return res;
        }

        const std::string rawName(reinterpret_cast<const char*>(zipData + cursor + 46), nameLen);
        cursor += 46 + nameLen + extraLen + commentLen;

        if ((flags & 0x01u) != 0) {
            res.errorMessage = "File ZIP có đặt mật khẩu, vui lòng giải nén trước.";
            return res;
        }

        const std::string safeRel = sanitizeArchiveRelativePath(rawName);
        if (safeRel.empty()) {
            continue;
        }

        if (static_cast<uint64_t>(localHeaderOffset) + 30 > zipSize) continue;
        if (readU32LE(zipData + localHeaderOffset) != 0x04034B50u) continue;

        const uint16_t localNameLen = readU16LE(zipData + localHeaderOffset + 26);
        const uint16_t localExtraLen = readU16LE(zipData + localHeaderOffset + 28);
        const size_t dataOffset = static_cast<size_t>(localHeaderOffset) + 30 + localNameLen + localExtraLen;
        if (dataOffset + compSize > zipSize) {
            res.errorMessage = "Dữ liệu nén của tệp trong ZIP bị cắt cụt.";
            return res;
        }
        if (uncompSize > kMaxSingleFileBytes || totalExtractedBytes + uncompSize > kMaxTotalExtractedBytes) {
            res.errorMessage = "Dung lượng giải nén vượt ngưỡng an toàn (150 MB).";
            return res;
        }

        std::vector<uint8_t> content;
        if (method == 0) {
            if (uncompSize != compSize) {
                res.errorMessage = "Kích thước tệp Stored trong ZIP không khớp.";
                return res;
            }
            content.assign(zipData + dataOffset, zipData + dataOffset + compSize);
        } else if (method == 8) {
            if (!inflateRawDeflate(zipData + dataOffset, compSize, uncompSize, kMaxSingleFileBytes, content)) {
                res.errorMessage = "Giải nén Deflate thất bại cho tệp: " + safeRel;
                return res;
            }
        } else {
            continue;
        }

        totalExtractedBytes += content.size();
        const std::filesystem::path outPath = destRoot / std::filesystem::path(safeRel);
        if (outPath.has_parent_path()) {
            std::filesystem::create_directories(outPath.parent_path(), fsErr);
        }
        std::ofstream ofs(outPath, std::ios::binary);
        if (!ofs) {
            res.errorMessage = "Không thể ghi tệp giải nén: " + safeRel;
            return res;
        }
        if (!content.empty()) {
            ofs.write(reinterpret_cast<const char*>(content.data()), static_cast<std::streamsize>(content.size()));
        }
        ofs.close();
        res.extractedRelativePaths.push_back(safeRel);
    }

    res.primaryHtmlRelativePath = pickBestHtmlEntry(res.extractedRelativePaths);
    if (res.primaryHtmlRelativePath.empty()) {
        res.errorMessage = "Giải nén thành công nhưng không tìm thấy file .html nào trong gói ZIP.";
        return res;
    }
    res.ok = true;
    return res;
}

ZipExtractResult extractZipFileToDirectory(
    const std::string& zipFilePath,
    const std::string& destinationDir
) {
    ZipExtractResult res;
    std::ifstream ifs(zipFilePath, std::ios::binary | std::ios::ate);
    if (!ifs) {
        res.errorMessage = "Không thể mở file ZIP: " + zipFilePath;
        return res;
    }
    const std::streamsize len = ifs.tellg();
    if (len <= 0 || len > 120 * 1024 * 1024) {
        res.errorMessage = "Kích thước file ZIP không hợp lệ (tối đa 120 MB).";
        return res;
    }
    ifs.seekg(0, std::ios::beg);
    std::vector<uint8_t> buf(static_cast<size_t>(len));
    if (!ifs.read(reinterpret_cast<char*>(buf.data()), len)) {
        res.errorMessage = "Lỗi đọc dữ liệu file ZIP.";
        return res;
    }
    return extractZipBufferToDirectory(buf.data(), buf.size(), destinationDir);
}

} // namespace rebase::html2video
