import Foundation

// Shared by the iPhone app and the Watch app (tick both targets when you add this file).
// Field names match the web app's backup JSON so logs move between them.

struct LoggedSet: Codable, Hashable {
    var t: String          // target, e.g. "6–8"
    var w: String          // weight in lbs ("" = bodyweight)
    var r: String          // reps done
    var d: Bool            // completed
    var at: Double?        // ms since 1970
}

extension LoggedSet {
    // Lenient decoding: accepts numbers or strings, missing fields.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func str(_ k: CodingKeys) -> String {
            if let s = try? c.decode(String.self, forKey: k) { return s }
            if let n = try? c.decode(Double.self, forKey: k) {
                return n.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(n)) : String(n)
            }
            return ""
        }
        t = str(.t)
        w = str(.w)
        r = str(.r)
        d = (try? c.decode(Bool.self, forKey: .d)) ?? false
        at = try? c.decode(Double.self, forKey: .at)
    }
}

struct LoggedExercise: Codable, Hashable {
    var slot: String
    var name: String
    var unit: String?
    var sets: [LoggedSet]
}

struct WorkoutLog: Codable, Identifiable, Hashable {
    var id: String          // "yyyy-MM-dd_split", same as the web app
    var date: String
    var split: String
    var type: String = "lift"
    var exercises: [LoggedExercise]
    var done: Bool = true
    var startedAt: Double
    var finishedAt: Double
    var updatedAt: Double
    var source: String = "watch"
    var avgHR: Double?
    var maxHR: Double?
    var kcal: Double?

    var doneSets: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.d).count } }
    var volume: Double {
        exercises.reduce(0) { acc, e in
            acc + e.sets.filter(\.d).reduce(0) { $0 + (Double($1.w) ?? 0) * (Double($1.r) ?? 0) }
        }
    }
}

struct PerfSet: Codable, Hashable {
    var w: Double
    var r: Int
}

struct LastPerf: Codable, Hashable {
    var date: String
    var sets: [PerfSet]
}

/// What the iPhone sends the Watch: last performance per exercise name, and the weekly schedule.
struct SyncMemory: Codable {
    var last: [String: LastPerf] = [:]
    var week: [String?] = Program.defaultWeek

    mutating func record(name: String, date: String, sets: [LoggedSet]) {
        let done = sets.filter(\.d).map { PerfSet(w: Double($0.w) ?? 0, r: Int($0.r) ?? 0) }
        guard !done.isEmpty else { return }
        if let cur = last[name], cur.date > date { return }
        last[name] = LastPerf(date: date, sets: done)
    }

    mutating func record(_ log: WorkoutLog) {
        for e in log.exercises { record(name: e.name, date: log.date, sets: e.sets) }
    }

    mutating func merge(_ other: SyncMemory) {
        for (k, v) in other.last {
            if let c = last[k], c.date > v.date { continue }
            last[k] = v
        }
        if other.week.count == 7 { week = other.week }
    }
}

// MARK: - Web app backup files

/// Output: the web app's Stats → Import backup accepts this and merges the sessions.
struct WebBackupOut: Encodable {
    var v = 1
    var settings: [String: Double] = ["updatedAt": 0]   // 0 = never overrides the web app's settings
    var sessions: [String: WorkoutLog]
}

/// Input: only the parts of the web app's backup we need.
struct WebBackupIn: Decodable {
    struct Session: Decodable {
        var date: String?
        var type: String?
        var deleted: Bool?
        var exercises: [LoggedExercise]?
    }
    struct Day: Decodable { var lift: String? }
    struct Settings: Decodable { var week: [Day]? }
    var sessions: [String: Session]
    var settings: Settings?
}
