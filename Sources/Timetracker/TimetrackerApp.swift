import AppKit
import SwiftUI
import TimetrackerCore

@main
struct TimetrackerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    // Not `@State`: in recent SDKs that is a macro whose plugin ships only with full Xcode,
    // and this package must build with the Command Line Tools alone. The model lives for the
    // whole process anyway.
    private var model: AppModel { AppModel.shared }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(model: model)
        } label: {
            MenuBarLabelView(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // No Dock icon, even when run unbundled via `swift run` (the .app also sets LSUIElement).
        NSApp.setActivationPolicy(.accessory)
    }
}

struct MenuBarLabelView: View {
    let model: AppModel

    var body: some View {
        let label = model.label
        if label.isBreak {
            Text("\(label.dots) \(Image(systemName: "cup.and.saucer.fill")) \(label.value)")
                .monospacedDigit()
        } else {
            Text("\(label.dots) \(label.value)")
                .monospacedDigit()
        }
    }
}
