import Foundation

// Shared by the iPhone app and the Watch app (tick both targets when you add this file).
// Mirrors the web app's "Athlete Hybrid" program so exercise ids, names and split keys line up.

struct ExerciseDef: Identifiable, Hashable {
    let id: String
    let name: String
    let reps: [String]
    let compound: Bool
    let superset: String?

    init(_ id: String, _ name: String, _ reps: String, compound: Bool = false, ss: String? = nil) {
        self.id = id
        self.name = name
        self.reps = reps.split(separator: " ").map(String.init)
        self.compound = compound
        self.superset = ss
    }
}

struct SplitDef: Identifiable, Hashable {
    let id: String
    let name: String
    let exercises: [ExerciseDef]
}

enum Program {
    static let splits: [SplitDef] = [
        SplitDef(id: "upperA", name: "Upper A: Strength", exercises: [
            ExerciseDef("hA_pass", "Explosive Push-Up", "5 5 5", compound: true),
            ExerciseDef("hA_bench", "Barbell Bench Press", "6–8 6–8 6–8 6–8", compound: true, ss: "A"),
            ExerciseDef("hA_chin", "Chin Up", "6–8 6–8 6–8 6–8", compound: true, ss: "A"),
            ExerciseDef("hA_mil", "Military Press", "6–8 6–8 6–8", compound: true, ss: "B"),
            ExerciseDef("hA_row", "Chest-Supported Dumbbell Row", "8–10 8–10 8–10", compound: true, ss: "B"),
            ExerciseDef("hA_incdb", "Incline Dumbbell Press", "8–10 8–10 8–10", compound: true),
            ExerciseDef("hA_ez", "EZ-Bar Curl", "10–12 10–12", ss: "C"),
            ExerciseDef("hA_ohx", "Cable Overhead Triceps Extension", "10–12 10–12", ss: "C"),
            ExerciseDef("hA_face", "Face Pull", "15 15"),
        ]),
        SplitDef(id: "lowerA", name: "Lower A: Squat & Power", exercises: [
            ExerciseDef("hB_box", "Box Jump", "4 4 4", compound: true),
            ExerciseDef("hB_squat", "Squat", "6–8 6–8 6–8 6–8", compound: true),
            ExerciseDef("hB_rdl", "Romanian Deadlift", "8 8 8", compound: true),
            ExerciseDef("hB_bss", "Bulgarian Split Squat", "8 8 8", compound: true),
            ExerciseDef("hB_ext", "Leg Extension", "12–15 12–15", ss: "A"),
            ExerciseDef("hB_curl", "Seated Leg Curl", "10–12 10–12 10–12", ss: "A"),
            ExerciseDef("hB_calf", "Standing Calf Raise", "10–12 10–12 10–12 10–12"),
        ]),
        SplitDef(id: "lowerB", name: "Lower B: Hinge & Athletic", exercises: [
            ExerciseDef("hC_bound", "Lateral Bounds", "4 4 4", compound: true),
            ExerciseDef("hC_tbdl", "Trap Bar Deadlift", "5 5 5 5", compound: true),
            ExerciseDef("hC_lp", "Leg Press", "10–12 10–12 10–12", compound: true),
            ExerciseDef("hC_slrdl", "Single-Leg RDL", "8 8 8"),
            ExerciseDef("hC_hip", "Barbell Hip Thrust", "8–10 8–10 8–10", compound: true),
            ExerciseDef("hC_scalf", "Seated Calf Raise", "12–15 12–15 12–15"),
            ExerciseDef("hC_wc", "Barbell Wrist Curl", "12–15 12–15", ss: "B"),
            ExerciseDef("hC_ecc", "Eccentric Wrist Extension", "12–15 12–15", ss: "B"),
        ]),
        SplitDef(id: "upperB", name: "Upper B: Size & Shoulder Health", exercises: [
            ExerciseDef("hD_lpd", "Close Grip Lat Pull Down", "8–10 8–10 8–10 8–10", compound: true),
            ExerciseDef("hD_mcp", "Machine Chest Press", "10–12 10–12 10–12", compound: true, ss: "A"),
            ExerciseDef("hD_row", "Seated Row", "10–12 10–12 10–12", compound: true, ss: "A"),
            ExerciseDef("hD_land", "Half-Kneeling Landmine Press", "8–10 8–10 8–10", compound: true),
            ExerciseDef("hD_lat", "Cable Lateral Raise", "12–15 12–15 12–15", ss: "B"),
            ExerciseDef("hD_rfly", "Dumbbell Reverse Fly", "12–15 12–15", ss: "B"),
            ExerciseDef("hD_inc", "Incline Dumbbell Curl", "10–12 10–12", ss: "C"),
            ExerciseDef("hD_push", "Rope Pushdown", "12–15 12–15", ss: "C"),
            ExerciseDef("hD_ham", "Hammer Curl", "10–12 10–12"),
            ExerciseDef("hD_er", "Cable External Rotation", "15 15"),
        ]),
    ]

    /// Monday-first schedule, same default as the web app. nil = no lift that day.
    static let defaultWeek: [String?] = ["upperA", "lowerA", nil, "lowerB", "upperB", nil, nil]

    static func split(_ id: String) -> SplitDef? { splits.first { $0.id == id } }

    static func def(_ id: String) -> ExerciseDef? {
        for s in splits { if let d = s.exercises.first(where: { $0.id == id }) { return d } }
        return nil
    }

    private static func parts(_ target: String) -> [Int] {
        target.split(whereSeparator: { $0 == "–" || $0 == "-" }).compactMap { Int($0) }
    }
    /// "6–8" -> 8, "5" -> 5
    static func topReps(_ target: String) -> Int { parts(target).last ?? 0 }
    /// "6–8" -> 6, "5" -> 5
    static func lowReps(_ target: String) -> Int { parts(target).first ?? 0 }

    /// 0 = Monday ... 6 = Sunday
    static func mondayIndex(_ date: Date) -> Int {
        (Calendar.current.component(.weekday, from: date) + 5) % 7
    }

    /// Local yyyy-MM-dd, the web app's date format.
    static func dayString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func fmt(_ w: Double) -> String {
        w.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(w)) : String(format: "%.1f", w)
    }
}
