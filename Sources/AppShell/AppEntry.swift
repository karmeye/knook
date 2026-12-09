import AppKit

@main
@MainActor
struct AppEntry {
    private static var applicationDelegate: ApplicationDelegate?

    static func main() {
        let application = NSApplication.shared
        let delegate = ApplicationDelegate()
        applicationDelegate = delegate
        application.delegate = delegate
        application.run()
    }
}
