import SwiftUI

@main
struct CiscoRepackagerApp: App {
    @StateObject private var engine = Repackager()

    var body: some Scene {
        WindowGroup("CiscoRepackager") {
            ContentView()
                .environmentObject(engine)
                .frame(minWidth: 860, idealWidth: 940, minHeight: 660, idealHeight: 900)
                .preferredColorScheme(.dark)
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) { }
        }
    }
}
