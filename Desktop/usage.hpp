#pragma once
#include "claude_status.hpp"
#include "../Source/AgentActivity.h"
#include <array>
#include <cstdint>
#include <filesystem>
#include <string>
#include <vector>

namespace drift {
// Claude Code, Codex, Gemini CLI, Cursor, Other, OpenCode, Copilot. Keep these persisted bit positions
// stable.
using Counts = std::array<std::uint64_t, 7>;
struct Tokens {
    Counts fresh{}, cached{};
};
enum class LinkState { Off, Checking, Missing, Waiting, Connected, NoCounts, Unreadable, Bridge };
inline constexpr const char *brands[] = {
    "Claude",      "Codex",  "Gemini", "Cursor",  "Other",       "OpenCode", "Copilot",    "ChatGPT",
    "DeepSeek",    "Grok",   "Qwen",   "Mistral", "Perplexity",  "Kimi",     "Llama",      "Z.ai",
    "MiniMax",     "Doubao", "Groq",   "Ollama",  "HuggingFace", "Cohere",   "OpenRouter", "Windsurf",
    "Antigravity", "Gemma",  "Kiro",   "Cline",   "Replit",      "Trae"};
constexpr int brandCount = int(std::size(brands));
struct LimitWindow {
    int minutes = 0, left = 0;
    std::int64_t reset = 0;
};
struct LimitReport {
    std::int64_t recorded = 0;
    std::array<LimitWindow, 3> windows{};
    bool shared = false;
    std::int64_t synced = 0;
};
using Limits = std::array<LimitReport, brandCount>;
int recordLimit(const std::vector<std::string> &args, const std::filesystem::path &folder);
int recordActivity(const std::vector<std::string> &args, const std::filesystem::path &folder);
class Usage {
    struct Impl;
    Impl *p;

  public:
    Usage(std::filesystem::path folder, std::filesystem::path home,
          std::filesystem::path statusExecutable = {});
    ~Usage();
    Usage(const Usage &) = delete;
    Usage &operator=(const Usage &) = delete;
    void enable(unsigned mask); // start at EOF on each newly enabled source
    LinkState status(unsigned index) const;
    int activity(unsigned index) const;
    DriftActivitySummary activitySummary(unsigned index) const;
    ClaudeAttachment claudeStatus() const;
    Limits limits() const;
    std::int64_t lastLimit(unsigned index) const;
    void refreshLimits();
    Tokens poll(); // nonblocking, drains newly seen usage only
};
// provider, id, input, output, [cached]. 0 on success.
int recordUsage(const std::vector<std::string> &fields, const std::filesystem::path &folder);
} // namespace drift
