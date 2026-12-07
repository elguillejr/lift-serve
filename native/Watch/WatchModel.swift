import Foundation
import HealthKit
import WatchKit
import WatchConnectivity
import SwiftUI

/// Runs the Health workout session (live heart rate, calories) and the set-by-set logger on the Watch.
@MainActor
final class WatchModel: NSObject, ObservableObject {
    // Health
    let healthStore = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    @Published var heartRate: Double = 0
    @Published var avgHR: Double = 0
    @Published var maxHR: Double = 0
    @Published var kcal: Double = 0
    @Published var healthError: String?

    // Workout in progress
    @Published var split: SplitDef?
    @Published var exercises: [LoggedExercise] = []
    @Published var exIndex = 0
    @Published var setIndex = 0
    @Published var weight: Double = 0
    @Published var reps: Double = 0
    @Published var restEnd: Date?
    @Published var restTotal: Double = 90
    @Published var startDate: Date?
    @Published var allDone = false
    @Published var finished: WorkoutLog?

    // Last weights + weekly schedule (from the iPhone and from earlier Watch workouts)
    @Published var memory = SyncMemory()

    private var restTask: Task<Void, Never>?
    private let memoryKey = "liftserve.memory"

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: memoryKey),
           let m = try? JSONDecoder().decode(SyncMemory.self, from: data) {
            memory = m
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    // MARK: Schedule helpers

    var todaySplitID: String? {
        let i = Program.mondayIndex(Date())
        return memory.week.indices.contains(i) ? memory.week[i] : nil
    }

    var current: LoggedExercise? {
        exercises.indices.contains(exIndex) ? exercises[exIndex] : nil
    }

    var totalSets: Int { exercises.reduce(0) { $0 + $1.sets.count } }
    var doneSets: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.d).count } }

    var lastText: String? {
        guard let ex = current, let p = memory.last[ex.name], !p.sets.isEmpty else { return nil }
        let s = p.sets[min(setIndex, p.sets.count - 1)]
        return "Last \(s.w > 0 ? Program.fmt(s.w) : "BW")×\(s.r)"
    }

    var nextLabel: String? {
        guard let ex = current, ex.sets.indices.contains(setIndex) else { return nil }
        return "Next: \(ex.name), set \(setIndex + 1)"
    }

    // MARK: Health

    /// Called when the app opens, so the Health prompt appears before the first workout.
    func requestAuthorization() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        let read: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned),
        ]
        healthStore.requestAuthorization(toShare: share, read: read) { [weak self] _, error in
            guard let error else { return }
            let message = error.localizedDescription
            Task { @MainActor in self?.healthError = "Health access: \(message)" }
        }
    }

    func start(_ s: SplitDef) {
        split = s
        exercises = s.exercises.map { d in
            LoggedExercise(slot: d.id, name: d.name, unit: nil,
                           sets: d.reps.map { LoggedSet(t: $0, w: "", r: "", d: false, at: nil) })
        }
        exIndex = 0
        setIndex = 0
        allDone = false
        finished = nil
        heartRate = 0; avgHR = 0; maxHR = 0; kcal = 0
        healthError = nil
        prefill()

        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        let now = Date()
        startDate = now
        do {
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: config)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: config)
            session.delegate = self
            builder.delegate = self
            self.session = session
            self.builder = builder
            session.startActivity(with: now)
            builder.beginCollection(withStart: now) { [weak self] _, error in
                guard let error else { return }
                let message = error.localizedDescription
                Task { @MainActor in self?.healthError = "Health recording: \(message)" }
            }
        } catch {
            healthError = "Couldn't start the Health workout: \(error.localizedDescription)"
        }
    }

    func endWorkout() {
        restTask?.cancel()
        restEnd = nil
        if let session {
            session.end()   // the delegate finishes and saves once the session has ended
        } else {
            finishBuilder(at: Date())
        }
    }

    /// End collection, then save the workout to Health, then save the log.
    fileprivate func finishBuilder(at date: Date) {
        guard let builder else { wrapUp(date); return }
        builder.endCollection(withEnd: date) { [weak self] _, _ in
            Task { @MainActor in self?.saveHealthWorkout(date) }
        }
    }

    private func saveHealthWorkout(_ date: Date) {
        guard let builder else { wrapUp(date); return }
        builder.finishWorkout { [weak self] _, error in
            let message = error?.localizedDescription
            Task { @MainActor in
                if let message { self?.healthError = "Health didn't save the workout: \(message)" }
                self?.wrapUp(date)
            }
        }
    }

    private func wrapUp(_ date: Date) {
        session = nil
        builder = nil
        saveLog(end: date)
    }

    fileprivate func updateStats(hr: Double?, avg: Double?, max: Double?, cal: Double?) {
        if let hr { heartRate = hr }
        if let avg { avgHR = avg }
        if let max { maxHR = max }
        if let cal { kcal = cal }
    }

    // MARK: Logging sets

    func prefill() {
        guard let ex = current, ex.sets.indices.contains(setIndex) else { return }
        let s = ex.sets[setIndex]
        if s.d, let w = Double(s.w) { weight = w } else { weight = suggestedWeight(ex, setIndex) }
        if let r = Int(s.r) { reps = Double(r) } else { reps = Double(Program.lowReps(s.t)) }
    }

    /// Last time's weight for this set, +5 lbs (2.5 if light) when every set last time hit the top of the range.
    func suggestedWeight(_ ex: LoggedExercise, _ j: Int) -> Double {
        if let p = memory.last[ex.name], !p.sets.isEmpty {
            return p.sets[min(j, p.sets.count - 1)].w + progression(ex, p)
        }
        if j > 0, ex.sets[j - 1].d, let w = Double(ex.sets[j - 1].w) { return w }
        return 0
    }

    func progression(_ ex: LoggedExercise, _ p: LastPerf) -> Double {
        guard p.sets.count >= ex.sets.count else { return 0 }
        for (j, s) in ex.sets.enumerated() where p.sets[j].w <= 0 || p.sets[j].r < Program.topReps(s.t) {
            return 0
        }
        return p.sets[0].w >= 25 ? 5 : 2.5
    }

    func logSet() {
        guard exercises.indices.contains(exIndex), exercises[exIndex].sets.indices.contains(setIndex) else { return }
        let i = exIndex, j = setIndex
        exercises[i].sets[j].w = weight > 0 ? Program.fmt(weight) : ""
        exercises[i].sets[j].r = String(Int(reps))
        exercises[i].sets[j].d = true
        exercises[i].sets[j].at = Date().timeIntervalSince1970 * 1000
        WKInterfaceDevice.current().play(.success)

        guard let next = nextPosition(after: i, set: j) else {
            allDone = true
            return
        }
        exIndex = next.ex
        setIndex = next.set
        prefill()
        if next.rest {
            let compound = Program.def(exercises[i].slot)?.compound ?? false
            startRest(seconds: compound ? 90 : 60)
        }
    }

    /// Superset-aware: A1 → A2 with no rest, then rest and back to A1's next set.
    private func nextPosition(after i: Int, set j: Int) -> (ex: Int, set: Int, rest: Bool)? {
        let defs = split?.exercises ?? []
        func open(_ e: Int, _ s: Int) -> Bool {
            exercises.indices.contains(e) && exercises[e].sets.indices.contains(s) && !exercises[e].sets[s].d
        }
        if defs.indices.contains(i), let ss = defs[i].superset {
            if defs.indices.contains(i + 1), defs[i + 1].superset == ss, open(i + 1, j) { return (i + 1, j, false) }
            if i > 0, defs[i - 1].superset == ss, open(i - 1, j + 1) { return (i - 1, j + 1, true) }
        }
        if let k = exercises[i].sets.firstIndex(where: { !$0.d }) { return (i, k, true) }
        for e in exercises.indices {
            if let k = exercises[e].sets.firstIndex(where: { !$0.d }) { return (e, k, true) }
        }
        return nil
    }

    func jump(to e: Int) {
        guard exercises.indices.contains(e) else { return }
        exIndex = e
        setIndex = exercises[e].sets.firstIndex(where: { !$0.d }) ?? 0
        allDone = false
        restTask?.cancel()
        restEnd = nil
        prefill()
    }

    // MARK: Rest timer (wrist tap when it ends)

    func startRest(seconds: Double) {
        restTotal = seconds
        let end = Date().addingTimeInterval(seconds)
        restEnd = end
        scheduleRestTap(at: end)
    }

    func adjustRest(_ delta: Double) {
        guard let e = restEnd else { return }
        let newEnd = max(Date().addingTimeInterval(1), e.addingTimeInterval(delta))
        if delta > 0 { restTotal += delta }
        restEnd = newEnd
        scheduleRestTap(at: newEnd)
    }

    func skipRest() {
        restTask?.cancel()
        restEnd = nil
    }

    private func scheduleRestTap(at end: Date) {
        restTask?.cancel()
        restTask = Task { [weak self] in
            let wait = end.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled else { return }
            WKInterfaceDevice.current().play(.notification)
            self?.restEnd = nil
        }
    }

    // MARK: Saving + sync

    private func saveLog(end: Date) {
        guard let split else { return }
        let start = startDate ?? end
        let date = Program.dayString(start)
        var log = WorkoutLog(id: "\(date)_\(split.id)", date: date, split: split.id, exercises: exercises,
                             startedAt: start.timeIntervalSince1970 * 1000,
                             finishedAt: end.timeIntervalSince1970 * 1000,
                             updatedAt: Date().timeIntervalSince1970 * 1000)
        log.avgHR = avgHR > 0 ? avgHR.rounded() : nil
        log.maxHR = maxHR > 0 ? maxHR.rounded() : nil
        log.kcal = kcal > 0 ? kcal.rounded() : nil

        memory.record(log)
        saveMemory()
        if WCSession.isSupported(), let data = try? JSONEncoder().encode(log) {
            WCSession.default.transferUserInfo(["log": data])   // queued; delivered when the iPhone is reachable
        }
        finished = log
        self.split = nil
        exercises = []
    }

    private func saveMemory() {
        if let data = try? JSONEncoder().encode(memory) {
            UserDefaults.standard.set(data, forKey: memoryKey)
        }
    }

    fileprivate func applyMemory(_ data: Data) {
        guard let m = try? JSONDecoder().decode(SyncMemory.self, from: data) else { return }
        memory.merge(m)
        saveMemory()
    }
}

// MARK: - HealthKit delegates

extension WatchModel: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession,
                                    didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState,
                                    date: Date) {
        guard toState == .ended else { return }
        Task { @MainActor in self.finishBuilder(at: date) }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        let message = error.localizedDescription
        Task { @MainActor in self.healthError = message }
    }
}

extension WatchModel: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder,
                                    didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let bpm = HKUnit.count().unitDivided(by: .minute())
        var hr: Double?, avg: Double?, mx: Double?, cal: Double?
        for type in collectedTypes {
            guard let q = type as? HKQuantityType, let stats = workoutBuilder.statistics(for: q) else { continue }
            if q == HKQuantityType(.heartRate) {
                hr = stats.mostRecentQuantity()?.doubleValue(for: bpm)
                avg = stats.averageQuantity()?.doubleValue(for: bpm)
                mx = stats.maximumQuantity()?.doubleValue(for: bpm)
            } else if q == HKQuantityType(.activeEnergyBurned) {
                cal = stats.sumQuantity()?.doubleValue(for: .kilocalorie())
            }
        }
        let (h, a, m, c) = (hr, avg, mx, cal)
        Task { @MainActor in self.updateStats(hr: h, avg: a, max: m, cal: c) }
    }
}

// MARK: - iPhone connection

extension WatchModel: WCSessionDelegate {
    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        guard let data = session.receivedApplicationContext["memory"] as? Data else { return }
        Task { @MainActor in self.applyMemory(data) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let data = applicationContext["memory"] as? Data else { return }
        Task { @MainActor in self.applyMemory(data) }
    }
}
