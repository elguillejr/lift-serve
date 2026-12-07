import Foundation
import SwiftUI
import HealthKit
import WatchConnectivity

/// iPhone side: receives finished Watch workouts, sends the Watch your last weights and schedule,
/// and moves data to and from the web app's backup files.
@MainActor
final class PhoneStore: NSObject, ObservableObject {
    @Published var logs: [WorkoutLog] = []
    @Published var memory = SyncMemory()
    @Published var status = ""
    @Published var watchState = "Connecting to your Watch…"

    let healthStore = HKHealthStore()

    private var logsURL: URL { URL.documentsDirectory.appending(path: "watch-logs.json") }
    private var memoryURL: URL { URL.documentsDirectory.appending(path: "memory.json") }

    override init() {
        super.init()
        if let d = try? Data(contentsOf: logsURL), let l = try? JSONDecoder().decode([WorkoutLog].self, from: d) {
            logs = l
        }
        if let d = try? Data(contentsOf: memoryURL), let m = try? JSONDecoder().decode(SyncMemory.self, from: d) {
            memory = m
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(logs) { try? d.write(to: logsURL, options: .atomic) }
        if let d = try? JSONEncoder().encode(memory) { try? d.write(to: memoryURL, options: .atomic) }
    }

    fileprivate func add(_ log: WorkoutLog) {
        logs.removeAll { $0.id == log.id }
        logs.append(log)
        logs.sort { $0.date > $1.date }
        memory.record(log)
        save()
        pushMemory()
        status = "Received \(Program.split(log.split)?.name ?? log.split) from your Watch"
    }

    func pushMemory() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              let data = try? JSONEncoder().encode(memory) else { return }
        do {
            try WCSession.default.updateApplicationContext(["memory": data])
        } catch {
            status = "Couldn't update the Watch: \(error.localizedDescription)"
        }
    }

    fileprivate func setWatchState(paired: Bool, installed: Bool) {
        watchState = !paired ? "No Apple Watch paired"
            : installed ? "Watch app installed" : "Run the Watch app from Xcode to install it"
        pushMemory()
    }

    // MARK: Health

    func requestHealth() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        let read: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned),
        ]
        healthStore.requestAuthorization(toShare: share, read: read) { [weak self] _, error in
            let message = error.map { "Health access: \($0.localizedDescription)" }
                ?? "Health access set. Change it any time in Settings → Health → Data Access."
            Task { @MainActor in self?.status = message }
        }
    }

    // MARK: Web app files

    /// Web app → Stats → Export backup, then pick that file here.
    func importWebBackup(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let backup = try JSONDecoder().decode(WebBackupIn.self, from: data)
            var m = memory
            for (_, s) in backup.sessions where s.deleted != true && (s.type ?? "lift") == "lift" {
                guard let date = s.date, let exs = s.exercises else { continue }
                for e in exs { m.record(name: e.name, date: date, sets: e.sets) }
            }
            if let week = backup.settings?.week, week.count == 7 {
                m.week = week.map { $0.lift }
            }
            memory = m
            save()
            pushMemory()
            status = "Imported last weights for \(m.last.count) exercises and your weekly schedule."
        } catch {
            status = "That file isn't a Lift & Serve backup."
        }
    }

    /// A file the web app can import (Stats → Import backup) to add Watch workouts to its history.
    func exportFile() -> URL? {
        var sessions: [String: WorkoutLog] = [:]
        for l in logs { sessions[l.id] = l }
        let url = FileManager.default.temporaryDirectory
            .appending(path: "lift-serve-watch-\(Program.dayString(Date())).json")
        guard let data = try? JSONEncoder().encode(WebBackupOut(sessions: sessions)) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            status = "Couldn't create the export: \(error.localizedDescription)"
            return nil
        }
    }

    func delete(at offsets: IndexSet) {
        logs.remove(atOffsets: offsets)
        save()
    }
}

extension PhoneStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        Task { @MainActor in self.setWatchState(paired: paired, installed: installed) }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        Task { @MainActor in self.setWatchState(paired: paired, installed: installed) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let data = userInfo["log"] as? Data else { return }
        Task { @MainActor in
            if let log = try? JSONDecoder().decode(WorkoutLog.self, from: data) { self.add(log) }
        }
    }
}
