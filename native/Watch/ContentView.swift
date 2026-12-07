import SwiftUI

extension Color {
    static let tennis = Color(red: 0.843, green: 0.961, blue: 0.235)
}

func clock(_ seconds: Double) -> String {
    let t = max(0, Int(seconds.rounded(.up)))
    return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t % 3600 / 60, t % 60)
                     : String(format: "%d:%02d", t / 60, t % 60)
}

struct ContentView: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        NavigationStack {
            if let log = model.finished {
                SummaryView(log: log)
            } else if model.split != nil {
                WorkoutView()
            } else {
                StartView()
            }
        }
    }
}

// MARK: Pick a workout

struct StartView: View {
    @EnvironmentObject var model: WatchModel

    var body: some View {
        List {
            if let id = model.todaySplitID, let s = Program.split(id) {
                Section("Today") { row(s, today: true) }
            }
            Section("Workouts") {
                ForEach(Program.splits) { s in row(s, today: false) }
            }
            if let e = model.healthError {
                Text(e).font(.footnote).foregroundStyle(.orange)
            }
        }
        .navigationTitle("Lift & Serve")
        .onAppear { model.requestAuthorization() }
    }

    func row(_ s: SplitDef, today: Bool) -> some View {
        Button {
            model.start(s)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(s.name)
                    .font(.headline)
                    .foregroundStyle(today ? Color.tennis : Color.primary)
                Text("\(s.exercises.count) exercises · \(s.exercises.reduce(0) { $0 + $1.reps.count }) sets")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: During the workout: swipe between metrics, the set logger, and the exercise list

struct WorkoutView: View {
    @EnvironmentObject var model: WatchModel
    @State private var page = 1

    var body: some View {
        TabView(selection: $page) {
            MetricsView().tag(0)
            SetView().tag(1)
            ExerciseListView(page: $page).tag(2)
        }
        .navigationBarBackButtonHidden(true)
    }
}

struct SetView: View {
    @EnvironmentObject var model: WatchModel
    enum Field { case weight, reps }
    @FocusState private var focus: Field?

    var body: some View {
        if model.allDone {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(.green)
                Text("Every set done").font(.headline)
                Button("End & save") { model.endWorkout() }
                    .tint(Color.tennis)
            }
        } else if let end = model.restEnd {
            RestView(end: end)
        } else if let ex = model.current, ex.sets.indices.contains(model.setIndex) {
            ScrollView {
                VStack(spacing: 6) {
                    Text(ex.name)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    Text("Set \(model.setIndex + 1) of \(ex.sets.count) · \(ex.sets[model.setIndex].t) reps")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        valueBox(model.weight > 0 ? Program.fmt(model.weight) : "BW", "lbs", .weight)
                            .digitalCrownRotation($model.weight, from: 0, through: 1000, by: 5,
                                                  sensitivity: .low, isContinuous: false,
                                                  isHapticFeedbackEnabled: true)
                        valueBox("\(Int(model.reps))", "reps", .reps)
                            .digitalCrownRotation($model.reps, from: 0, through: 60, by: 1,
                                                  sensitivity: .low, isContinuous: false,
                                                  isHapticFeedbackEnabled: true)
                    }
                    Button {
                        model.logSet()
                    } label: {
                        Label("Done", systemImage: "checkmark").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.tennis)
                    .foregroundStyle(.black)
                    HStack {
                        if let last = model.lastText { Text(last) }
                        Spacer()
                        if model.heartRate > 0 {
                            Label("\(Int(model.heartRate))", systemImage: "heart.fill").foregroundStyle(.red)
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .onAppear { if focus == nil { focus = .weight } }
        } else {
            Text("Swipe left to pick an exercise").font(.footnote)
        }
    }

    func valueBox(_ value: String, _ unit: String, _ field: Field) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.title3.monospacedDigit().weight(.semibold))
            Text(unit).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .stroke(focus == field ? Color.tennis : Color.gray.opacity(0.4), lineWidth: 2)
        )
        .focusable(true)
        .focused($focus, equals: field)
        .onTapGesture { focus = field }
    }
}

struct RestView: View {
    @EnvironmentObject var model: WatchModel
    let end: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, end.timeIntervalSince(context.date))
            VStack(spacing: 8) {
                ZStack {
                    Circle().stroke(Color.tennis.opacity(0.2), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: model.restTotal > 0 ? left / model.restTotal : 0)
                        .stroke(Color.tennis, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(clock(left)).font(.title2.monospacedDigit().bold())
                        Text("rest").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 92, height: 92)
                HStack(spacing: 4) {
                    Button("−15") { model.adjustRest(-15) }
                    Button("+15") { model.adjustRest(15) }
                    Button("Skip") { model.skipRest() }.tint(Color.tennis)
                }
                .font(.footnote)
                if let next = model.nextLabel {
                    Text(next).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }
}

struct MetricsView: View {
    @EnvironmentObject var model: WatchModel
    @State private var confirmEnd = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    Text(clock(context.date.timeIntervalSince(model.startDate ?? context.date)))
                        .font(.title2.monospacedDigit().bold())
                        .foregroundStyle(Color.tennis)
                    Label(model.heartRate > 0 ? "\(Int(model.heartRate)) bpm" : "-- bpm", systemImage: "heart.fill")
                        .foregroundStyle(.red)
                    Text("\(Int(model.kcal)) active kcal").foregroundStyle(.secondary)
                    Text("\(model.doneSets)/\(model.totalSets) sets").foregroundStyle(.secondary)
                    Button(role: .destructive) {
                        confirmEnd = true
                    } label: {
                        Label("End workout", systemImage: "xmark")
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .confirmationDialog("End workout?", isPresented: $confirmEnd) {
            Button("End & save", role: .destructive) { model.endWorkout() }
            Button("Keep going", role: .cancel) {}
        }
    }
}

struct ExerciseListView: View {
    @EnvironmentObject var model: WatchModel
    @Binding var page: Int

    var body: some View {
        List {
            ForEach(Array(model.exercises.enumerated()), id: \.offset) { i, ex in
                Button {
                    model.jump(to: i)
                    page = 1
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(ex.name).font(.footnote.weight(.semibold)).lineLimit(2)
                            Text("\(ex.sets.filter(\.d).count)/\(ex.sets.count) sets")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if ex.sets.allSatisfy(\.d) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    }
                }
            }
        }
    }
}

// MARK: After the workout

struct SummaryView: View {
    @EnvironmentObject var model: WatchModel
    let log: WorkoutLog

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(.green)
                Text(Program.split(log.split)?.name ?? "Workout").font(.headline)
                Text("\(log.doneSets) sets · \(Int(log.volume)) lbs")
                if let a = log.avgHR {
                    Text("Avg \(Int(a)) · max \(Int(log.maxHR ?? a)) bpm")
                }
                if let k = log.kcal {
                    Text("\(Int(k)) active kcal")
                }
                if let e = model.healthError {
                    Text(e).font(.footnote).foregroundStyle(.orange)
                } else {
                    Text("Saved to Apple Health and sent to your iPhone.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Button("Done") { model.finished = nil }
                    .tint(Color.tennis)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
