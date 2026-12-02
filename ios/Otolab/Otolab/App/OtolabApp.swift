// OtolabApp.swift — app entry. SwiftData container (CloudKit when ICLOUD_SYNC
// is defined and the capability is added), the shared audio engine, and URL /
// file handoff for iReal Pro links and MusicXML files.

import SwiftUI
import SwiftData
import JazzCore

@main
struct OtolabApp: App {
    @State private var app = AppModel()
    let container: ModelContainer

    init() {
        let schema = Schema([Profile.self, PracticeItem.self, TakeRecord.self, ChangeLogRecord.self,
                             SessionLog.self, SavedChart.self, ReviewItem.self])
        #if ICLOUD_SYNC
        let config = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
        #else
        let config = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        #endif
        do { container = try ModelContainer(for: schema, configurations: [config]) }
        catch { fatalError("Could not open the practice database: \(error)") }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .onOpenURL { url in app.handleIncoming(url: url, context: container.mainContext) }
        }
        .modelContainer(container)
    }
}
