#pragma once

#include <cstdint>
#include <cstddef>
#include <cstring>
#include <vector>
#include <algorithm>

namespace csgo {
namespace detail {

// Self-contained RFC 1951 (DEFLATE) + RFC 1950 (zlib) inflater.
// Guarantees zero external DLL dependencies on Windows (.dll) and Linux (.so).
class Inflater {
public:
    static bool inflate(const uint8_t* src, size_t src_len, std::vector<uint8_t>& out, size_t expected_out, int window_bits) {
        if (!src || src_len == 0) return false;
        size_t start = 0;
        size_t end = src_len;
        if (window_bits > 0) {
            // RFC 1950 zlib header (2 bytes, optional 4-byte FDICT) + 4-byte Adler32 trailer
            if (src_len < 6) return false;
            uint8_t cmf = src[0];
            uint8_t flg = src[1];
            if ((cmf & 0x0Fu) != 8u) return false;
            if (((static_cast<uint16_t>(cmf) << 8) | flg) % 31u != 0u) return false;
            start = 2;
            if (flg & 0x20u) {
                if (src_len < 10) return false;
                start += 4;
            }
            if (end >= start + 4) end -= 4;
        }
        Inflater inf(src + start, end - start);
        out.clear();
        if (expected_out > 0 && expected_out < (512u * 1024u * 1024u)) {
            out.reserve(expected_out);
        }
        return inf.run(out);
    }

private:
    const uint8_t* data_ = nullptr;
    size_t size_ = 0;
    size_t byte_pos_ = 0;
    uint32_t bit_buf_ = 0;
    int bit_cnt_ = 0;

    struct HuffTable {
        static constexpr int kMaxBits = 15;
        uint16_t count[kMaxBits + 1] = {};
        uint16_t sym[288] = {};
        int max_bits = 0;

        bool build(const uint8_t* lengths, int num_syms) {
            std::memset(count, 0, sizeof(count));
            max_bits = 0;
            for (int i = 0; i < num_syms; ++i) {
                if (lengths[i] > kMaxBits) return false;
                if (lengths[i] > 0) {
                    count[lengths[i]]++;
                    if (lengths[i] > max_bits) max_bits = lengths[i];
                }
            }
            if (max_bits == 0) return true;
            uint16_t offs[kMaxBits + 1] = {};
            uint16_t sum = 0;
            for (int b = 1; b <= kMaxBits; ++b) {
                offs[b] = sum;
                sum = static_cast<uint16_t>(sum + count[b]);
            }
            for (int i = 0; i < num_syms; ++i) {
                if (lengths[i] > 0) {
                    sym[offs[lengths[i]]++] = static_cast<uint16_t>(i);
                }
            }
            return true;
        }
    };

    Inflater(const uint8_t* d, size_t s) : data_(d), size_(s) {}

    inline bool ensure_bits(int n) {
        while (bit_cnt_ < n) {
            if (byte_pos_ >= size_) return false;
            bit_buf_ |= static_cast<uint32_t>(data_[byte_pos_++]) << bit_cnt_;
            bit_cnt_ += 8;
        }
        return true;
    }

    inline uint32_t read_bits(int n, bool& ok) {
        if (n == 0) return 0;
        if (!ensure_bits(n)) { ok = false; return 0; }
        uint32_t v = bit_buf_ & ((1u << n) - 1u);
        bit_buf_ >>= n;
        bit_cnt_ -= n;
        return v;
    }

    inline int decode_huff(const HuffTable& t, bool& ok) {
        int code = 0;
        int first = 0;
        int index = 0;
        for (int len = 1; len <= t.max_bits; ++len) {
            if (!ensure_bits(1)) { ok = false; return -1; }
            code |= static_cast<int>(bit_buf_ & 1u);
            bit_buf_ >>= 1;
            bit_cnt_ -= 1;
            int cnt = t.count[len];
            if (code - cnt < first) {
                return t.sym[index + (code - first)];
            }
            index += cnt;
            first = (first + cnt) << 1;
            code <<= 1;
        }
        ok = false;
        return -1;
    }

    bool decode_block(const HuffTable& lit_tbl, const HuffTable& dist_tbl, std::vector<uint8_t>& out) {
        static constexpr uint16_t kLenBase[29] = {
            3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
            35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258
        };
        static constexpr uint8_t kLenExtra[29] = {
            0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
            3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0
        };
        static constexpr uint16_t kDistBase[30] = {
            1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
            257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577
        };
        static constexpr uint8_t kDistExtra[30] = {
            0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
            7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13
        };

        bool ok = true;
        while (true) {
            int sym = decode_huff(lit_tbl, ok);
            if (!ok || sym < 0) return false;
            if (sym < 256) {
                out.push_back(static_cast<uint8_t>(sym));
            } else if (sym == 256) {
                return true;
            } else {
                int lidx = sym - 257;
                if (lidx < 0 || lidx >= 29) return false;
                uint32_t length = kLenBase[lidx] + read_bits(kLenExtra[lidx], ok);
                if (!ok) return false;
                int dsym = decode_huff(dist_tbl, ok);
                if (!ok || dsym < 0 || dsym >= 30) return false;
                uint32_t dist = kDistBase[dsym] + read_bits(kDistExtra[dsym], ok);
                if (!ok || dist == 0 || dist > out.size()) return false;
                size_t cur = out.size();
                out.resize(cur + length);
                uint8_t* dst = out.data() + cur;
                const uint8_t* src = out.data() + (cur - dist);
                for (uint32_t i = 0; i < length; ++i) {
                    dst[i] = src[i];
                }
            }
        }
    }

    bool run(std::vector<uint8_t>& out) {
        static constexpr uint8_t kCodeOrder[19] = {
            16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15
        };

        bool ok = true;
        uint32_t bfinal = 0;
        do {
            bfinal = read_bits(1, ok);
            uint32_t btype = read_bits(2, ok);
            if (!ok) return false;

            if (btype == 0) {
                // Stored uncompressed block
                bit_buf_ = 0;
                bit_cnt_ = 0;
                if (byte_pos_ + 4 > size_) return false;
                uint16_t len = static_cast<uint16_t>(data_[byte_pos_] | (data_[byte_pos_ + 1] << 8));
                uint16_t nlen = static_cast<uint16_t>(data_[byte_pos_ + 2] | (data_[byte_pos_ + 3] << 8));
                byte_pos_ += 4;
                if ((len ^ 0xFFFFu) != nlen) return false;
                if (byte_pos_ + len > size_) return false;
                out.insert(out.end(), data_ + byte_pos_, data_ + byte_pos_ + len);
                byte_pos_ += len;
            } else if (btype == 1) {
                // Fixed Huffman block
                uint8_t lit_lens[288];
                for (int i = 0; i <= 143; ++i) lit_lens[i] = 8;
                for (int i = 144; i <= 255; ++i) lit_lens[i] = 9;
                for (int i = 256; i <= 279; ++i) lit_lens[i] = 7;
                for (int i = 280; i <= 287; ++i) lit_lens[i] = 8;
                uint8_t dist_lens[32];
                for (int i = 0; i < 32; ++i) dist_lens[i] = 5;
                HuffTable lit_tbl, dist_tbl;
                if (!lit_tbl.build(lit_lens, 288) || !dist_tbl.build(dist_lens, 32)) return false;
                if (!decode_block(lit_tbl, dist_tbl, out)) return false;
            } else if (btype == 2) {
                // Dynamic Huffman block
                uint32_t hlit = read_bits(5, ok) + 257;
                uint32_t hdist = read_bits(5, ok) + 1;
                uint32_t hclen = read_bits(4, ok) + 4;
                if (!ok || hlit > 286 || hdist > 30) return false;

                uint8_t cl_lens[19] = {};
                for (uint32_t i = 0; i < hclen; ++i) {
                    cl_lens[kCodeOrder[i]] = static_cast<uint8_t>(read_bits(3, ok));
                    if (!ok) return false;
                }
                HuffTable cl_tbl;
                if (!cl_tbl.build(cl_lens, 19)) return false;

                uint8_t lens[286 + 30] = {};
                uint32_t total = hlit + hdist;
                uint32_t idx = 0;
                while (idx < total) {
                    int sym = decode_huff(cl_tbl, ok);
                    if (!ok || sym < 0) return false;
                    if (sym < 16) {
                        lens[idx++] = static_cast<uint8_t>(sym);
                    } else if (sym == 16) {
                        if (idx == 0) return false;
                        uint32_t rep = read_bits(2, ok) + 3;
                        if (!ok || idx + rep > total) return false;
                        uint8_t prev = lens[idx - 1];
                        for (uint32_t r = 0; r < rep; ++r) lens[idx++] = prev;
                    } else if (sym == 17) {
                        uint32_t rep = read_bits(3, ok) + 3;
                        if (!ok || idx + rep > total) return false;
                        for (uint32_t r = 0; r < rep; ++r) lens[idx++] = 0;
                    } else if (sym == 18) {
                        uint32_t rep = read_bits(7, ok) + 11;
                        if (!ok || idx + rep > total) return false;
                        for (uint32_t r = 0; r < rep; ++r) lens[idx++] = 0;
                    } else {
                        return false;
                    }
                }
                HuffTable lit_tbl, dist_tbl;
                if (!lit_tbl.build(lens, static_cast<int>(hlit)) ||
                    !dist_tbl.build(lens + hlit, static_cast<int>(hdist))) return false;
                if (!decode_block(lit_tbl, dist_tbl, out)) return false;
            } else {
                return false;
            }
        } while (!bfinal);
        return true;
    }
};

} // namespace detail
} // namespace csgo
