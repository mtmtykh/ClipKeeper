import AppKit

@main
enum Main {
    static func main() {
        SelfTest.runIfRequested()   // 試験のときはここで終わる
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
