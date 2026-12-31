#pragma once
#include <math.h>
#include <stdint.h>
#include <string.h>

// A local observation, never a claim that an idle tool finished. Keep only
// timestamps and opaque session keys. The log readers already own file offsets.
enum {
    DriftQuiet = 0, DriftRecent = 1, DriftWorking = 2, DriftApproval = 3,
    DriftCompleted = 4, DriftInterrupted = 5
};

static inline int driftHookActivity(const char *name) {
    if (!strcmp(name, "clear")) return DriftQuiet;
    if (!strcmp(name, "working")) return DriftWorking;
    if (!strcmp(name, "approval")) return DriftApproval;
    if (!strcmp(name, "done")) return DriftCompleted;
    if (!strcmp(name, "failed")) return DriftInterrupted;
    return -1;
}

static inline int driftCodexActivity(const char *type) {
    if (!strcmp(type, "task_started") || !strcmp(type, "turn_started") ||
        !strcmp(type, "exec_command_begin") || !strcmp(type, "patch_apply_begin"))
        return DriftWorking;
    if (!strcmp(type, "exec_approval_request") || !strcmp(type, "apply_patch_approval_request") ||
        !strcmp(type, "request_permissions")) return DriftApproval;
    if (!strcmp(type, "task_complete") || !strcmp(type, "turn_complete")) return DriftCompleted;
    if (!strcmp(type, "turn_aborted") || !strcmp(type, "error")) return DriftInterrupted;
    if (!strcmp(type, "agent_message")) return DriftRecent;
    return DriftQuiet;
}

static inline int driftClaudeActivity(const char *type, const char *stop, const char *progress,
                                      const char *notification, int failure) {
    if (!strcmp(type, "permission_request") ||
        (!strcmp(type, "notification") && !strcmp(notification, "permission_prompt")))
        return DriftApproval;
    if (!strcmp(type, "progress") && (!strcmp(progress, "bash_progress") ||
        !strcmp(progress, "mcp_progress") || !strcmp(progress, "agent_progress")))
        return DriftWorking;
    if (strcmp(type, "assistant")) return DriftQuiet;
    if (failure || !strcmp(stop, "max_tokens") || !strcmp(stop, "model_context_window_exceeded"))
        return DriftInterrupted;
    if (!strcmp(stop, "end_turn")) return DriftCompleted;
    // A tool_use block is not evidence that the user needs to approve it.
    return DriftRecent;
}

typedef struct {
    uint64_t session;
    double stamp;
    int state;
} DriftSessionActivity;

typedef struct {
    DriftSessionActivity sessions[8];
    // CLI events have provider scope and deliberately carry no session ID.
    DriftSessionActivity hook;
    // Tools without turn events can still report a new token count.
    double recent;
    // An explicit completion outlives its badge, even if the next turn has started.
    double completed;
} DriftActivity;

typedef struct {
    int state, working, approvals;
    double completed;
} DriftActivitySummary;

static inline int driftLiveActivity(DriftSessionActivity event, double now) {
    double keep = event.state == DriftApproval ? 180 : event.state == DriftWorking ? 90 : 8;
    return now >= event.stamp - 2 && now < event.stamp + keep ? event.state : DriftQuiet;
}

// 'clear' is an explicit provider-wide barrier. Older rows are still useful
// for token accounting but may not re-open the state or repeat a celebration.
static inline void driftRecordActivity(DriftActivity *a, uint64_t session, int state, int hook,
                                       double stamp, double start, double now) {
    if (!isfinite(stamp) || stamp < start || stamp > now + 2 || stamp < now - 180 ||
        state < 0 || state > DriftInterrupted || (!hook && state == DriftQuiet)) return;
    if (hook) {
        if (stamp <= a->hook.stamp) return;
        a->hook.stamp = stamp;
        a->hook.state = state;
        if (state == DriftQuiet && stamp >= a->completed) a->completed = 0;
        if (state == DriftCompleted && stamp > a->completed) a->completed = stamp;
        return;
    }
    if (stamp <= a->hook.stamp) return;
    DriftSessionActivity *slot = a->sessions;
    for (int i = 0; i < 8; ++i) {
        DriftSessionActivity *s = &a->sessions[i];
        if (s->session == session && s->stamp) { slot = s; break; }
        if (s->stamp < slot->stamp) slot = s;
    }
    if (stamp < slot->stamp) return;
    if (slot->session == session && state == DriftRecent && slot->stamp > a->hook.stamp) {
        // Progress refreshes an active turn. A token summary alone cannot start
        // one, resolve a prompt, or move the timestamp of a terminal event.
        int previous = driftLiveActivity(*slot, stamp);
        if (previous == DriftWorking) state = DriftWorking;
        else if (previous != DriftQuiet && previous != DriftRecent) return;
    }
    if (state == DriftCompleted && stamp > a->completed) a->completed = stamp;
    slot->stamp = stamp;
    slot->session = session;
    slot->state = state;
}

static inline DriftActivitySummary driftActivitySummary(const DriftActivity *a, double now) {
    DriftActivitySummary summary = {0, 0, 0, 0};
    if (a->completed > 0 && now >= a->completed - 2 && now - a->completed < 3600)
        summary.completed = a->completed;
    DriftSessionActivity newest = a->hook;
    for (int i = 0; i < 8; ++i) {
        DriftSessionActivity s = a->sessions[i];
        if (s.stamp <= a->hook.stamp) continue;
        if (s.stamp > newest.stamp) newest = s;
        int live = driftLiveActivity(s, now);
        if (live == DriftApproval) ++summary.approvals;
        if (live == DriftWorking) ++summary.working;
    }
    // A hook names the whole tool. It can set a badge but never adds a session.
    if (summary.approvals) summary.state = DriftApproval;
    else if (summary.working) summary.state = DriftWorking;
    else summary.state = driftLiveActivity(newest, now);
    if (!summary.state && a->recent > newest.stamp && a->recent <= now && now - a->recent < 8)
        summary.state = DriftRecent;
    return summary;
}

static inline int driftActivityAt(const DriftActivity *a, double now) {
    return driftActivitySummary(a, now).state;
}
