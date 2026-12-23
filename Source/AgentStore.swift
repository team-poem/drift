import Foundation

enum UsageLink {
  case checking, missing, waiting, connected, noCounts, unreadable, bridge

  var title: String {
    switch self {
    case .checking: return tr("Checking…", "확인 중")
    case .missing: return tr("No local data", "로컬 기록 없음")
    case .waiting: return tr("Waiting", "활동 대기")
    case .connected: return tr("Connected", "연결됨")
    case .noCounts: return tr("No counts", "수치 없음")
    case .unreadable: return tr("Can’t read", "읽기 불가")
    case .bridge: return tr("Bridge active", "브리지 연결됨")
    }
  }
}

// Owned by the usage queue. Only open SQLite when the database or its WAL changes.
final class AgentStoreReader {
  private let path: String
  private let kind: Int32
  private let store = driftStoreCreate()
  private var stamps: [Date?] = []
  private var connected = false
  private(set) var state: UsageLink = .checking

  init?(provider: String, home: URL, env: [String: String]) {
    func root(_ key: String, _ fallback: String) -> URL {
      if let value = env[key], value.hasPrefix("/") { return URL(fileURLWithPath: value) }
      return home.appendingPathComponent(fallback)
    }
    switch provider {
    case "Cursor":
      kind = Int32(DriftCursorDB)
      path = home.appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb").path
    case "OpenCode":
      kind = Int32(DriftOpenDB)
      let base = root("XDG_DATA_HOME", ".local/share").appendingPathComponent("opencode")
      let folder = env["OPENCODE_DATA_DIR"]?.hasPrefix("/") == true
        ? root("OPENCODE_DATA_DIR", ".local/share/opencode") : base
      path = folder.appendingPathComponent("opencode.db").path
    case "VS Code":
      kind = Int32(DriftCodeDB)
      path = home.appendingPathComponent(
        "Library/Application Support/Code/User/globalStorage/github.copilot-chat/agent-traces.db").path
    case "Copilot":
      kind = Int32(DriftCopilotDB)
      path = root("COPILOT_HOME", ".copilot").appendingPathComponent("session-store.db").path
    default: return nil
    }
  }

  deinit { driftStoreDestroy(store) }

  func poll(since: Date) -> (Int, Int) {
    let fm = FileManager.default
    do {
      let file = try fm.attributesOfItem(atPath: path)
      guard file[.type] as? FileAttributeType == .typeRegular else {
        state = .unreadable
        stamps = []
        return (0, 0)
      }
      let wal = try? fm.attributesOfItem(atPath: path + "-wal")
      let current = [file[.modificationDate] as? Date, wal?[.modificationDate] as? Date]
      guard stamps != current else { return (0, 0) }
      let fileURL = URL(fileURLWithPath: path)
      guard let parent = realpath(fileURL.deletingLastPathComponent().path, nil) else {
        state = .unreadable
        return (0, 0)
      }
      defer { free(parent) }
      let realPath = String(cString: parent) + "/" + fileURL.lastPathComponent
      let sample = driftStoreRead(store, kind, realPath, since.timeIntervalSince1970)
      if sample.ok == 1 && sample.more == 0 { stamps = current }
      if sample.fresh > 0 || sample.cached > 0 { connected = true }
      if sample.ok == 0 { state = .unreadable }
      else if sample.missingCounts != 0 { state = .noCounts }
      else { state = connected ? .connected : .waiting }
      return (Int(sample.fresh), Int(sample.cached))
    } catch {
      stamps = []
      state = (error as NSError).code == NSFileReadNoSuchFileError ? .missing : .unreadable
      return (0, 0)
    }
  }
}

#if DRIFT_TEST
extension AgentStoreReader {
  static func selfTest(home: URL) {
    let start = Date(timeIntervalSince1970: 1_735_689_600)
    func fixture(_ name: String, _ sql: String, _ expected: (Int, Int)) {
      let reader = AgentStoreReader(provider: name, home: home, env: [:])!
      _ = reader.poll(since: start)
      precondition(reader.state == .missing, "\(name) missing state: \(reader.state)")
      let file = URL(fileURLWithPath: reader.path)
      try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                               withIntermediateDirectories: true)
      var db: OpaquePointer?
      precondition(sqlite3_open(file.path, &db) == SQLITE_OK)
      defer { sqlite3_close(db) }
      func write(_ query: String) {
        precondition(sqlite3_exec(db, query, nil, nil, nil) == SQLITE_OK)
      }
      write("PRAGMA journal_mode=WAL;")
      _ = reader.poll(since: start)
      precondition(reader.state == .unreadable)
      write(sql)
      precondition(reader.poll(since: start) == expected, "\(name) totals: \(reader.state)")
      precondition(reader.state == .connected)
      precondition(reader.poll(since: start) == (0, 0))
      if name == "OpenCode" {
        write("UPDATE message SET data=json_set(data,'$.tokens.output',20)")
        precondition(reader.poll(since: start) == (10, 0))
      }
      if name == "Cursor" {
        write(#"INSERT INTO cursorDiskKV VALUES('bubbleId:empty','{"createdAt":"2026-01-01T00:00:00Z","tokenCount":{"inputTokens":0,"outputTokens":0}}')"#)
        precondition(reader.poll(since: start) == (0, 0) && reader.state == .noCounts)
      }
    }
    fixture("Cursor", """
      CREATE TABLE cursorDiskKV(key TEXT PRIMARY KEY,value BLOB);
      INSERT INTO cursorDiskKV VALUES('bubbleId:old','{"createdAt":"2023-01-01T00:00:00Z","tokenCount":{"inputTokens":100}}');
      INSERT INTO cursorDiskKV VALUES('bubbleId:1','{"createdAt":"2026-01-01T00:00:00Z","tokenCount":{"inputTokens":25,"outputTokens":3}}');
      """, (28, 0))
    fixture("OpenCode", """
      CREATE TABLE message(id TEXT PRIMARY KEY,time_created INTEGER,data TEXT);
      INSERT INTO message VALUES('1',1767225600000,'{"role":"assistant","tokens":{"input":50,"output":10,"reasoning":4,"cache":{"read":90,"write":6}}}');
      CREATE TABLE session_message(id TEXT PRIMARY KEY,time_created INTEGER,type TEXT,data TEXT);
      INSERT INTO session_message SELECT id,time_created,'assistant',data FROM message;
      INSERT INTO session_message VALUES('2',1767225600000,'assistant','{"tokens":{"input":20}}');
      """, (90, 90))
    fixture("Copilot", """
      CREATE TABLE assistant_usage_events(id INTEGER PRIMARY KEY,created_at TEXT,input_tokens INTEGER,output_tokens INTEGER,cache_read_tokens INTEGER);
      INSERT INTO assistant_usage_events VALUES(1,'2026-01-01 00:00:00',110,15,90);
      INSERT INTO assistant_usage_events VALUES(2,'2026-01-01T00:00:00Z',100,5,100);
      """, (40, 190))
    fixture("VS Code", """
      CREATE TABLE spans(span_id TEXT PRIMARY KEY,operation_name TEXT,start_time_ms INTEGER);
      CREATE TABLE span_attributes(span_id TEXT,key TEXT,value TEXT);
      INSERT INTO spans VALUES('call','chat',1767225600000);
      INSERT INTO span_attributes VALUES('call','gen_ai.usage.input_tokens','250'),
        ('call','gen_ai.usage.output_tokens','11'),('call','gen_ai.usage.cache_read.input_tokens','200');
      """, (61, 200))
    print("Cursor, OpenCode v1/v2, Copilot CLI and VS Code passed with live SQLite WAL files.")
  }
}
#endif
