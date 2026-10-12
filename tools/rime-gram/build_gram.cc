// Builds a librime-octagram grammar file (.gram) from character n-gram counts, without librime:
// reads "<n-gram> <count>" lines on stdin, writes the file named by argv[1].
// Format: librime's mapped-file container (Metadata at offset 0, then the Darts double-array image),
// keys encoded as librime-octagram's gram_encoding.cc does, values log(count) * 10000.
// Needs darts.h from https://github.com/s-yata/darts-clone (BSD-2-Clause); build with
// tools/build_rime_grammar.py.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <iostream>
#include <string>
#include <utility>
#include <vector>

#include "darts.h"

namespace {

constexpr int kValueScale = 10000;
const char kFormat[] = "Rime::Grammar/1.0";

uint32_t next_codepoint(const char*& p) {
  unsigned char c = *p++;
  if (c < 0x80) return c;
  int extra = c >= 0xF0 ? 3 : c >= 0xE0 ? 2 : 1;
  uint32_t u = c & (0x3F >> extra);
  while (extra-- > 0) u = (u << 6) | (*p++ & 0x3F);
  return u;
}

// gram_encoding.cc: encode()
std::string encode(const std::string& text) {
  std::string out;
  const char* p = text.c_str();
  const char* end = p + text.size();
  while (p < end) {
    uint32_t u = next_codepoint(p);
    if (u < 0x80) {
      out += u == 0 ? char(0xE0) : char(u);
    } else if (u >= 0x4000 && u < 0xA000) {
      if ((u & 0xFF) == 0) {
        out += char(0xE1);
        out += char((u >> 8) + 0x40);
      } else {
        out += char((u >> 8) + 0x40);
        out += char(u & 0xFF);
      }
    } else {
      int bits = 32;
      while (bits > 0 && (u & 0xFE000000) == 0) {
        bits -= 7;
        u <<= 7;
      }
      int bytes = (bits + 6) / 7;
      out += char(0xE0 | bytes);
      while (bytes > 0) {
        --bytes;
        out += char(((u >> 25) & 0x7F) | 0x80);
        u <<= 7;
      }
    }
  }
  return out;
}

struct Metadata {  // librime-octagram gram_db.h: grammar::Metadata
  char format[32];
  uint32_t db_checksum;
  uint32_t double_array_size;  // units, not bytes
  int32_t double_array;        // offset from this field to the image
};
static_assert(sizeof(Metadata) == 44, "layout");

}  // namespace

int main(int argc, char** argv) {
  if (argc != 2) {
    std::fprintf(stderr, "usage: build_gram <output.gram> < counts\n");
    return 2;
  }
  std::vector<std::pair<std::string, double>> data;
  std::string key;
  double value;
  while (std::cin >> key >> value) data.push_back({encode(key), value});
  std::sort(data.begin(), data.end());

  std::vector<const char*> keys;
  std::vector<int> values;
  for (const auto& kv : data) {
    keys.push_back(kv.first.c_str());
    values.push_back(std::max(0, int(std::log(kv.second) * kValueScale)));
  }
  Darts::DoubleArray trie;
  if (trie.build(int(keys.size()), keys.data(), nullptr, values.data()) != 0) {
    std::fprintf(stderr, "failed to build the trie\n");
    return 1;
  }

  Metadata meta;
  std::memset(&meta, 0, sizeof meta);
  std::memcpy(meta.format, kFormat, sizeof kFormat - 1);
  meta.double_array_size = uint32_t(trie.size());
  meta.double_array = int32_t(sizeof(Metadata) - offsetof(Metadata, double_array));

  std::FILE* out = std::fopen(argv[1], "wb");
  if (!out) return 1;
  std::fwrite(&meta, sizeof meta, 1, out);
  std::fwrite(trie.array(), 1, trie.total_size(), out);
  std::fclose(out);
  std::fprintf(stderr, "%zu n-grams, %zu bytes\n", keys.size(), sizeof meta + trie.total_size());
  return 0;
}
