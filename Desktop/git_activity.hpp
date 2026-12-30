#pragma once
#ifdef __cplusplus
#include <memory>
#include <string>

namespace drift {
// Polling only schedules an asynchronous metadata check and consumes a new event.
class GitActivity {
    struct Impl;
    std::unique_ptr<Impl> impl;
  public:
    GitActivity();
    ~GitActivity();
    void reset();
    int poll(const std::string &folder);
    int state() const; // -1 unavailable, 0 pending or off, 1 ready
};
}
extern "C" {
#endif
enum { DriftGitCommit = 1, DriftGitPush, DriftPRMerged, DriftBuildOK, DriftBuildFailed };
void *driftGitCreate(void);
void driftGitDestroy(void *handle);
int driftGitPoll(void *handle, const char *folder);
int driftGitState(void *handle);
#ifdef __cplusplus
}
#endif
