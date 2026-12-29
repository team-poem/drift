#pragma once
#include "usage.hpp"
#include <atomic>
#include <future>
#include <memory>

namespace drift {
int quotaView(const std::vector<std::string> &, const std::filesystem::path &);
inline constexpr int ClaudeWeb = 6, CodexCLI = 7, SyncCount = 8;
inline constexpr bool webSource(int i) {
    return i >= 3 && i <= ClaudeWeb;
}
struct Reading {
    LimitReport report;
    std::string balance;
    bool missingCLI = false;
};
Reading parseQuota(int, const std::string &);
class Sync {
    struct Job {
        std::future<Reading> task;
        std::shared_ptr<std::atomic_bool> stop;
        std::chrono::steady_clock::time_point next{};
        Reading data;
        bool login = false, forget = false;
    };
    Job jobs[SyncCount];

  public:
    int pending = 0, failed = 0;
    ~Sync();
    void poll(const std::filesystem::path &, int mask, bool force = false, int toggle = 0);
    bool busy(int i) const { return jobs[i].task.valid(); }
    bool ok(int i) const;
    bool missingCLI() const { return jobs[CodexCLI].data.missingCLI; }
    std::int64_t recorded(int i) const { return jobs[i].data.report.recorded; }
    std::string balance() const { return jobs[2].data.balance; }
    void merge(Limits &) const;
};
} // namespace drift
