#pragma once
#include <stdint.h>
#include <stdlib.h>
#include <sqlite3.h>

// Shared by the Swift and C++ readers. No prompt, response, login or model data
// leaves SQLite. Only hashed message identifiers survive a poll.
enum { DriftCursorDB = 3, DriftOpenDB = 5, DriftCopilotDB = 6, DriftCodeDB = 7 };
typedef struct { uint64_t key, fresh, cached; } DriftMeter;
typedef struct {
    sqlite3_int64 high[2];
    unsigned slot, initialized[2];
    DriftMeter seen[2048];
} DriftStore;
typedef struct {
    int ok, missingCounts, more;
    uint64_t fresh, cached;
} DriftSample;

static inline DriftStore *driftStoreCreate(void) {
    return (DriftStore *)calloc(1, sizeof(DriftStore));
}
static inline void driftStoreDestroy(DriftStore *store) { free(store); }

static inline uint64_t driftAmount(sqlite3_stmt *q, int column) {
    sqlite3_int64 n = sqlite3_column_int64(q, column);
    return sqlite3_column_type(q, column) == SQLITE_INTEGER && n > 0 && n <= 1000000000 ? (uint64_t)n : 0;
}
static inline DriftSample driftReadTable(DriftStore *store, int kind, sqlite3 *db, double start, int v2) {
    DriftSample result = {0, 0, 0, 0, 0};
    sqlite3_stmt *q = NULL;
    const char *latest = kind == DriftCursorDB ?
        "SELECT coalesce((SELECT rowid FROM cursorDiskKV NOT INDEXED WHERE key GLOB 'bubbleId:*' "
        "AND rowid>(SELECT max(rowid)-4096 FROM cursorDiskKV) ORDER BY rowid DESC LIMIT 1),"
        "(SELECT max(rowid) FROM cursorDiskKV),0)" :
        v2 ? "SELECT max(rowid) FROM session_message" :
        kind == DriftOpenDB ? "SELECT max(rowid) FROM message" :
        kind == DriftCodeDB ? "SELECT max(rowid) FROM spans" :
        "SELECT max(rowid) FROM assistant_usage_events";
    const char *query = kind == DriftCursorDB ?
        "SELECT rowid,key,(julianday(json_extract(CAST(value AS TEXT),'$.createdAt'))-2440587.5)*86400,"
        "json_extract(CAST(value AS TEXT),'$.tokenCount.inputTokens'),"
        "json_extract(CAST(value AS TEXT),'$.tokenCount.outputTokens'),0,0,0 "
        "FROM cursorDiskKV WHERE rowid>?1 AND key GLOB 'bubbleId:*' AND json_valid(CAST(value AS TEXT)) "
        "AND coalesce(json_extract(CAST(value AS TEXT),'$.type'),2)=2 ORDER BY rowid LIMIT 512" :
        v2 ?
        "SELECT rowid,id,time_created/1000.0,json_extract(data,'$.tokens.input'),"
        "json_extract(data,'$.tokens.output'),json_extract(data,'$.tokens.cache.read'),"
        "json_extract(data,'$.tokens.cache.write'),json_extract(data,'$.tokens.reasoning') "
        "FROM session_message WHERE rowid>?1 AND type='assistant' AND json_valid(data) "
        "ORDER BY rowid LIMIT 512" :
        kind == DriftOpenDB ?
        "SELECT rowid,id,time_created/1000.0,json_extract(data,'$.tokens.input'),"
        "json_extract(data,'$.tokens.output'),json_extract(data,'$.tokens.cache.read'),"
        "json_extract(data,'$.tokens.cache.write'),json_extract(data,'$.tokens.reasoning') "
        "FROM message WHERE rowid>?1 AND json_valid(data) AND json_extract(data,'$.role')='assistant' "
        "ORDER BY rowid LIMIT 512" :
        kind == DriftCodeDB ?
        "SELECT s.rowid,s.span_id,s.start_time_ms/1000.0,"
        "CAST(max(CASE WHEN a.key='gen_ai.usage.input_tokens' THEN a.value END) AS INTEGER),"
        "CAST(max(CASE WHEN a.key='gen_ai.usage.output_tokens' THEN a.value END) AS INTEGER),"
        "CAST(max(CASE WHEN a.key='gen_ai.usage.cache_read.input_tokens' THEN a.value END) AS INTEGER),0,0 "
        "FROM spans s JOIN span_attributes a ON a.span_id=s.span_id "
        "WHERE s.rowid>?1 AND s.operation_name='chat' AND a.key GLOB 'gen_ai.usage.*' "
        "GROUP BY s.rowid ORDER BY s.rowid LIMIT 512" :
        "SELECT rowid,id,(julianday(created_at)-2440587.5)*86400,input_tokens,output_tokens,"
        "cache_read_tokens,0,0 FROM assistant_usage_events WHERE rowid>?1 ORDER BY rowid LIMIT 512";
    if (sqlite3_prepare_v2(db, latest, -1, &q, NULL) == SQLITE_OK && sqlite3_step(q) == SQLITE_ROW) {
        sqlite3_int64 top = sqlite3_column_int64(q, 0);
        sqlite3_finalize(q);
        q = NULL;
        // Revisit recent rows because a streaming reply may be updated in place.
        sqlite3_int64 anchor = store->initialized[v2] && store->high[v2] <= top ? store->high[v2] : top;
        if (sqlite3_prepare_v2(db, query, -1, &q, NULL) == SQLITE_OK) {
            sqlite3_bind_int64(q, 1, anchor > 64 ? anchor - 64 : 0);
            int rc, rows = 0;
            sqlite3_int64 last = 0;
            while ((rc = sqlite3_step(q)) == SQLITE_ROW) {
                ++rows;
                last = sqlite3_column_int64(q, 0);
                uint64_t input = driftAmount(q, 3), output = driftAmount(q, 4), cached = driftAmount(q, 5);
                // Copilot includes cache reads in input. OpenCode splits cache and reasoning out.
                if (kind == DriftCopilotDB || (kind == DriftCodeDB && input >= cached))
                    input = input > cached ? input - cached : 0;
                uint64_t fresh = input + output + driftAmount(q, 6) + driftAmount(q, 7);
                result.missingCounts = !fresh && !cached;
                if (result.missingCounts || sqlite3_column_double(q, 2) + 0.00005 < start) continue;
                const unsigned char *id = sqlite3_column_text(q, 1);
                if (!id || !*id) continue;
                uint64_t key = 14695981039346656037ULL;
                for (; *id; ++id) key = (key ^ *id) * 1099511628211ULL;
                DriftMeter *meter = NULL;
                for (unsigned i = 0; i < 2048; ++i)
                    if (store->seen[i].key == key) { meter = store->seen + i; break; }
                if (!meter) {
                    meter = store->seen + (store->slot++ % 2048);
                    meter->key = key;
                    meter->fresh = meter->cached = 0;
                }
                if (fresh > meter->fresh) { result.fresh += fresh - meter->fresh; meter->fresh = fresh; }
                if (cached > meter->cached) { result.cached += cached - meter->cached; meter->cached = cached; }
            }
            if (rc == SQLITE_DONE) {
                result.ok = 1;
                store->initialized[v2] = 1;
                result.more = rows == 512 && last < top;
                store->high[v2] = result.more ? last : top;
            }
        }
    }
    sqlite3_finalize(q);
    return result;
}

static inline DriftSample driftStoreRead(DriftStore *store, int kind, const char *path, double start) {
    DriftSample result = {0, 0, 0, 0, 0};
    sqlite3 *db = NULL;
    if (!store || sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX |
                                SQLITE_OPEN_NOFOLLOW, NULL) != SQLITE_OK) {
        sqlite3_close(db);
        return result;
    }
    sqlite3_busy_timeout(db, 40);
    sqlite3_limit(db, SQLITE_LIMIT_LENGTH, 16 * 1024 * 1024);
    sqlite3_exec(db, "PRAGMA trusted_schema=OFF; BEGIN", NULL, NULL, NULL);
    result = driftReadTable(store, kind, db, start, 0);
    if (kind == DriftOpenDB) {
        // Both projections can coexist after migration. They share the message ID cache.
        DriftSample next = driftReadTable(store, kind, db, start, 1);
        result.ok |= next.ok;
        result.more |= next.more;
        result.fresh += next.fresh;
        result.cached += next.cached;
        if (next.ok) result.missingCounts = next.missingCounts;
    }
    sqlite3_close(db);
    return result;
}
