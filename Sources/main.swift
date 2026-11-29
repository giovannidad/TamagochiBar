import AppKit
import ServiceManagement

if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
    runSnapshot(dir: CommandLine.arguments[i + 1])
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var pet: Pet!
    var controller: TamaController!
    var ticker: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        pet = Pet()
        controller = TamaController(pet: pet)
        NSApp.applicationIconImage = controller.dockIcon()
        SystemTouchBar.installTray(target: controller, action: #selector(TamaController.showBar),
                                   image: controller.trayImage())
        if !SystemTouchBar.present(controller.touchBar) { NSApp.touchBar = controller.touchBar }
        startTicker()
        observeSleep()
        setupLoginItemOnce()
        controller.refresh()
    }

    // La simulazione non ha bisogno di battere ogni secondo: ogni 5 s (con tolleranza) basta.
    private func startTicker() {
        guard ticker == nil else { return }
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            self?.pet.update()
            self?.controller.refresh()
        }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    /// Con schermo spento, Mac in stop o utente cambiato la Touch Bar non si vede: fermo tutti i timer.
    private func observeSleep() {
        let nc = NSWorkspace.shared.notificationCenter
        let off: [Notification.Name] = [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                                        NSWorkspace.sessionDidResignActiveNotification]
        let on: [Notification.Name] = [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                                       NSWorkspace.sessionDidBecomeActiveNotification]
        for n in off { nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.setActive(false) } }
        for n in on { nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.setActive(true) } }
    }

    private func setActive(_ active: Bool) {
        if active {
            pet.update()          // recupera il tempo trascorso (a ritmo ridotto)
            controller.resume()
            startTicker()
            controller.refresh()
        } else {
            pet.save()
            controller.pause()
            ticker?.invalidate()
            ticker = nil
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller.showBar()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        pet.save()
        SystemTouchBar.remove()
    }

    @objc func showBar() { controller.showBar() }

    // MARK: Avvio automatico al login

    private var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    /// Alla primissima apertura registra l'app tra gli elementi di login (si può disattivare dal menu).
    private func setupLoginItemOnce() {
        let key = "didSetupLoginItem"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        try? SMAppService.mainApp.register()
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        do {
            if launchAtLogin { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Impossibile cambiare l'avvio automatico"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleLaunchAtLogin(_:)) { item.state = launchAtLogin ? .on : .off }
        return true
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let menu = NSMenu()
        menu.addItem(withTitle: "Mostra sulla Touch Bar", action: #selector(showBar), keyEquivalent: "t")
        menu.addItem(withTitle: "Avvia al login", action: #selector(toggleLaunchAtLogin(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Esci da Tamagochi", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = menu
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
