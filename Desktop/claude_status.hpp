#pragma once
#include <filesystem>

namespace drift {
// Keep these values in sync with the macOS binding.
enum class ClaudeAttachment { Waiting = 0, Active = 1, External = 2, Unavailable = 3 };
ClaudeAttachment configureClaudeStatus(const std::filesystem::path &configDir,
                                       const std::filesystem::path &executable, bool enable) noexcept;
} // namespace drift
