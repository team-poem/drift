#pragma once
#include <array>
#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

namespace drift {
// Claude Code, Codex, Gemini CLI, Cursor, Other, OpenCode, Copilot. The last three share one source.
using Counts = std::array<std::uint64_t, 7>;
struct Tokens {
    Counts fresh{}, cached{};
};
class Usage {
    struct Impl;
    Impl *p;

  public:
    Usage(std::filesystem::path folder, std::filesystem::path home);
    ~Usage();
    Usage(const Usage &) = delete;
    Usage &operator=(const Usage &) = delete;
    void enable(unsigned mask); // start at EOF on each newly enabled source
    Tokens poll();              // nonblocking, drains newly seen usage only
};
// provider, id, input, output, [cached]. 0 on success.
int recordUsage(const std::vector<std::string> &fields, const std::filesystem::path &folder);
} // namespace drift
