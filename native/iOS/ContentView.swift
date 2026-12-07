import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: PhoneStore
    @State private var importing = false
    @State private var exportURL: URL?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label(store.watchState, systemImage: "applewatch")
                    if !store.status.isEmpty {
                        Text(store.status).font(.footnote).foregroundStyle(.secondary)
                    }
                }

                Section("Apple Health") {
                    Button {
                        store.requestHealth()
                    } label: {
                        Label("Allow Health access", systemImage: "heart.fill")
                    }
                    Text("Start workouts from Lift & Serve on your Watch. They save to Health with heart rate and calories, so you don't need the Workout app or the shortcut for them.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section("Web app") {
                    Button {
                        importing = true
                    } label: {
                        Label("Import web app backup", systemImage: "square.and.arrow.down")
                    }
                    Button {
                        exportURL = store.exportFile()
                    } label: {
                        Label("Prepare export for the web app", systemImage: "square.and.arrow.up")
                    }
                    .disabled(store.logs.isEmpty)
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Save \(store.logs.count) Watch workouts to Files", systemImage: "doc")
                        }
                    }
                    Text("Import gives your Watch your last weights and weekly schedule. Export adds Watch workouts to the web app's history: Stats → Import backup.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section("Watch workouts") {
                    if store.logs.isEmpty {
                        Text("Finish a workout on your Watch and it shows up here.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.logs) { log in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Program.split(log.split)?.name ?? log.split).font(.headline)
                            Text(detail(log)).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { store.delete(at: $0) }
                }
            }
            .navigationTitle("Lift & Serve")
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                if case .success(let url) = result { store.importWebBackup(url) }
            }
        }
    }

    private func detail(_ log: WorkoutLog) -> String {
        var parts = [log.date, "\(log.doneSets) sets", "\(Int(log.volume)) lbs"]
        if let hr = log.avgHR { parts.append("avg \(Int(hr)) bpm") }
        if let k = log.kcal { parts.append("\(Int(k)) kcal") }
        return parts.joined(separator: " · ")
    }
}
