#pragma once
#include <array>
#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

namespace drift {
// Claude Code, Codex, Gemini CLI, Cursor, Other, OpenCode, Copilot. Keep these persisted bit positions stable.
using Counts = std::array<std::uint64_t, 7>;
struct Tokens {
    Counts fresh{}, cached{};
};
enum class LinkState { Off, Checking, Missing, Waiting, Connected, NoCounts, Unreadable, Bridge };
class Usage {
    struct Impl;
    Impl *p;

  public:
    Usage(std::filesystem::path folder, std::filesystem::path home);
    ~Usage();
    Usage(const Usage &) = delete;
    Usage &operator=(const Usage &) = delete;
    void enable(unsigned mask); // start at EOF on each newly enabled source
    LinkState status(unsigned index) const;
    Tokens poll();              // nonblocking, drains newly seen usage only
};
// provider, id, input, output, [cached]. 0 on success.
int recordUsage(const std::vector<std::string> &fields, const std::filesystem::path &folder);
} // namespace drift
