# Lift & Serve for iPhone and Apple Watch

A native companion to the web app:

- **Watch:** starts a real Traditional Strength Training workout in Health (live heart rate and calories). Shows the current exercise and set. Dial weight and reps with the Digital Crown and tap Done. A wrist tap tells you when rest is over. Supersets flow A1 → A2 → rest.
- **iPhone:** receives finished Watch workouts. Imports your web app backup so the Watch knows your last weights and weekly schedule. Exports Watch workouts back to the web app.

## One-time setup (about 10 minutes)

### 1. Get the code
In Terminal on your Mac:
```
git clone https://github.com/elguillejr/lift-serve.git
```
The Swift files are in `lift-serve/native/`.

### 2. Create the Xcode project
1. In Xcode, choose **File → New → Project…**, pick the **watchOS** tab, then **App**, then **Next**.
2. Fill in the fields:
   - Product Name: **LiftServe**
   - Team: your **Personal Team**
   - Organization Identifier: `com.elguillejr`
   - Interface: **SwiftUI**
   - Watch App: **Watch App with New Companion iOS App**
3. Click **Next** and save it anywhere *outside* the cloned repo folder.

### 3. Swap in the code
The project navigator now shows two folders: **LiftServe** (iPhone) and **LiftServe Watch App**.
1. In **each** folder, select `…App.swift` and `ContentView.swift`, press Delete, and choose **Move to Trash**.
2. Drag the files from `native/iOS/` into the **LiftServe** folder. In the dialog, tick **Copy items if needed** and add them to the **LiftServe** target only.
3. Drag the files from `native/Watch/` into the **LiftServe Watch App** folder. Add them to the **LiftServe Watch App** target only.
4. Drag the files from `native/Shared/` into the project. Tick **both** targets.

### 4. Turn on Health
Click the blue project icon at the top of the navigator, then for each target open **Signing & Capabilities**:
- **LiftServe:** click **+ Capability** and add **HealthKit**.
- **LiftServe Watch App:** click **+ Capability** and add **HealthKit**. Click **+ Capability** again, add **Background Modes**, and tick **Workout processing**.

Then for each target open the **Info** tab and add two rows (click + on any row):
- `Privacy - Health Share Usage Description`: *Lift & Serve reads heart rate and calories during your workouts.*
- `Privacy - Health Update Usage Description`: *Lift & Serve saves your strength workouts to Apple Health.*

### 5. Run it
1. Plug in your iPhone. Turn on **Developer Mode** on the iPhone (Settings → Privacy & Security → Developer Mode) and on the Watch (Settings → Privacy & Security → Developer Mode).
2. At the top of Xcode, pick the **LiftServe** scheme with your iPhone and press ▶. The first time, trust your developer profile on the iPhone: Settings → General → VPN & Device Management.
3. Pick the **LiftServe Watch App** scheme with your Watch and press ▶. The first install to the Watch can take a few minutes.

With a free account, apps stop opening after 7 days. Plug in and press ▶ again to renew.

## If the build fails
- **Errors mentioning "main actor", "Sendable" or "data races":** for both targets, open Build Settings, search **Swift Language Version**, and set it to **Swift 5**. Also search **Default Actor Isolation** and set it to **nonisolated** if that setting exists.
- **HealthKit not allowed for your team:** your free account doesn't include HealthKit, and you'd need the $99 Apple Developer Program.
- **Anything else:** screenshot the first red error in the Issue navigator (the ⚠︎ tab).

## Using it
1. **Web app → Stats → Export backup.** On the iPhone, open Lift & Serve and tap **Import web app backup**. Your Watch now has your last weights and your schedule.
2. **At the gym**, open Lift & Serve on the Watch and tap today's workout. This replaces starting a workout in the Workout app.
   - Swipe right: heart rate, calories, time, End.
   - Middle page: tap weight or reps and turn the Crown, then tap **Done**.
   - Swipe left: jump to any exercise.
3. **When you end the workout**, it saves to Health and syncs to the iPhone.
4. **To add Watch workouts to the web app's history:** on the iPhone, tap **Prepare export** and save the file to Files. Then in the web app, go to Stats → Import backup.
