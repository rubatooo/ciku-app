import SwiftUI
import SQLite3

let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

func dbPath() -> String {
    let rootfs = "/rootfs/var/mobile/Library/KeyboardServices/TextReplacements.db"
    if FileManager.default.fileExists(atPath: rootfs) { return rootfs }
    return "/var/mobile/Library/KeyboardServices/TextReplacements.db"
}

func importWords() -> String {
    let path = dbPath()
    let fm = FileManager.default
    let backup = path + ".bak-\(Int(Date().timeIntervalSince1970))"
    try? fm.copyItem(atPath: path, toPath: backup)
    guard let url = Bundle.main.url(forResource: "words", withExtension: "txt"),
          let text = try? String(contentsOf: url, encoding: .utf8) else { return "词库文件丢失" }
    var db: OpaquePointer?
    guard sqlite3_open(path, &db) == SQLITE_OK else { return "打开数据库失败" }
    defer { sqlite3_close(db) }
    sqlite3_exec(db, "BEGIN", nil, nil, nil)
    let sql = """
    INSERT INTO ZTEXTREPLACEMENTENTRY (Z_PK,Z_ENT,Z_OPT,ZNEEDSSAVETOCLOUD,ZWASDELETED,ZTIMESTAMP,ZPHRASE,ZSHORTCUT,ZUNIQUENAME)
    SELECT (SELECT COALESCE(MAX(Z_PK),0)+1 FROM ZTEXTREPLACEMENTENTRY),1,4,1,0,796000000.0,?,?,?
    WHERE NOT EXISTS (SELECT 1 FROM ZTEXTREPLACEMENTENTRY WHERE ZSHORTCUT=? AND ZPHRASE=? AND ZWASDELETED=0)
    """
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return "准备语句失败" }
    var added = 0
    for line in text.split(separator: "\n") {
        let parts = line.split(separator: "\t")
        guard parts.count == 2 else { continue }
        let code = String(parts[0]); let word = String(parts[1])
        sqlite3_reset(stmt); sqlite3_clear_bindings(stmt)
        sqlite3_bind_text(stmt, 1, word, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(stmt, 2, code, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(stmt, 3, UUID().uuidString, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(stmt, 4, code, -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(stmt, 5, word, -1, SQLITE_TRANSIENT)
        if sqlite3_step(stmt) == SQLITE_DONE { added += Int(sqlite3_changes(db)) }
    }
    sqlite3_finalize(stmt)
    sqlite3_exec(db, "COMMIT", nil, nil, nil)
    return "导入完成，新增 \(added) 条。插电连 WiFi，一分钟同步到 iPhone。"
}

struct ContentView: View {
    @State private var status = "2781 条热词新梗，一键导入自带输入法"
    @State private var busy = false
    var body: some View {
        VStack(spacing: 24) {
            Text("词库导入").font(.largeTitle).bold()
            Text(status).multilineTextAlignment(.center).foregroundColor(.secondary)
            Button(busy ? "导入中…" : "一键导入") {
                busy = true
                DispatchQueue.global().async {
                    let r = importWords()
                    DispatchQueue.main.async { status = r; busy = false }
                }
            }
            .font(.title3).padding(.horizontal, 40).padding(.vertical, 14)
            .background(Color.accentColor).foregroundColor(.white).cornerRadius(14)
            .disabled(busy)
        }.padding()
    }
}

@main
struct CikuApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}
