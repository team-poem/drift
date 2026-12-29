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
// Sync job order is persisted separately from the tool list.
inline constexpr int syncBrand[SyncCount] = {6, 9, 8, 3, 2, 10, 0, 1};
inline int syncIndex(int brand) {
    for (int i = 0; i < SyncCount; ++i)
        if (syncBrand[i] == brand) return i;
    return -1;
}
enum class QuotaIssue { None, MissingCLI, MissingKey, SignIn, Denied, Throttled, Timeout, Network,
                        Workspace, Unreported };
QuotaIssue webIssue(const std::string &);
std::vector<std::filesystem::path> nodeVersions(const std::filesystem::path &);
struct Reading {
    LimitReport report;
    std::string balance;
    QuotaIssue issue = QuotaIssue::None;
};
struct QuotaHistory {
    Reading data;
    std::int64_t lastSuccess = 0;
    bool retrying = false;
    void receive(Reading value) {
        retrying = !retrying && (value.issue == QuotaIssue::Timeout || value.issue == QuotaIssue::Network);
        if (value.report.recorded) lastSuccess = value.report.recorded;
        data = std::move(value);
    }
};
// Steady clocks can stop during sleep. Track wall time at the existing 1 Hz poll
// and let the network settle before a single refresh after unlock or resume.
struct QuotaWake {
    std::int64_t last = 0, due = 0;
    bool paused = false;
    bool ready(std::int64_t now, bool suspended) {
        if ((paused && !suspended) || (last && (now - last > 10 || now < last))) due = now + 2;
        last = now;
        paused = suspended;
        if (suspended || !due || now < due) return false;
        due = 0;
        return true;
    }
};
Reading parseQuota(int, const std::string &);
class Sync {
    struct Job {
        std::future<Reading> task;
        std::shared_ptr<std::atomic_bool> stop;
        std::chrono::steady_clock::time_point next{};
        QuotaHistory history;
        bool login = false, forget = false, resumed = false;
    };
    Job jobs[SyncCount];

  public:
    QuotaWake wake;
    void afterWake() {
        for (auto &job : jobs) job.resumed = true;
    }
    int pending = 0, failed = 0;
    ~Sync();
    void poll(const std::filesystem::path &, int mask, bool force = false, int toggle = 0);
    bool busy(int i) const { return jobs[i].task.valid(); }
    bool ok(int i) const;
    QuotaIssue issue(int i) const { return jobs[i].history.data.issue; }
    std::int64_t lastSuccess(int i) const { return jobs[i].history.lastSuccess; }
    std::int64_t recorded(int i) const { return jobs[i].history.data.report.recorded; }
    std::string balance() const { return jobs[2].history.data.balance; }
    void merge(Limits &) const;
};
} // namespace drift
