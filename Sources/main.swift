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
        pet = Pet()
        controller = TamaController(pet: pet)
        setupStatusItem()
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

    /// Il pet si sospende quando il sistema è in pausa: Mac in stop, schermo spento, schermo bloccato,
    /// salvaschermo o altro utente attivo. Si ferma tutto (animazioni, timer e tempo di gioco)
    /// e alla ripresa riparte da dove era, senza far passare il tempo trascorso.
    private var pauseReasons = Set<String>()

    private func observeSleep() {
        let ws = NSWorkspace.shared.notificationCenter
        let dn = DistributedNotificationCenter.default()
        func pair(_ center: NotificationCenter, _ off: Notification.Name, _ on: Notification.Name, _ reason: String) {
            center.addObserver(forName: off, object: nil, queue: .main) { [weak self] _ in self?.setPaused(true, reason) }
            center.addObserver(forName: on, object: nil, queue: .main) { [weak self] _ in self?.setPaused(false, reason) }
        }
        pair(ws, NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, "sleep")
        pair(ws, NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, "screen")
        pair(ws, NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, "session")
        pair(dn, .init("com.apple.screenIsLocked"), .init("com.apple.screenIsUnlocked"), "lock")
        pair(dn, .init("com.apple.screensaver.didstart"), .init("com.apple.screensaver.didstop"), "saver")
    }

    private func setPaused(_ paused: Bool, _ reason: String) {
        let wasPaused = !pauseReasons.isEmpty
        if paused { pauseReasons.insert(reason) } else { pauseReasons.remove(reason) }
        let isPaused = !pauseReasons.isEmpty
        guard isPaused != wasPaused else { return }
        if isPaused {
            pet.update()                 // registra lo stato fino a questo momento
            pet.save()
            controller.pause()
            ticker?.invalidate()
            ticker = nil
        } else {
            pet.skipElapsedTime()        // il tempo in pausa non conta
            controller.resume()
            startTicker()
            controller.refresh()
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

    // MARK: Icona nella barra dei menu (in alto)

    private var statusItem: NSStatusItem?
    private var infoItem: NSMenuItem?

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = controller.menuBarImage()
        item.button?.toolTip = "Tamagochi"

        let menu = NSMenu()
        let info = NSMenuItem(title: controller.infoText(), action: nil, keyEquivalent: "")
        info.isEnabled = false
        infoItem = info
        let show = NSMenuItem(title: "Mostra sulla Touch Bar", action: #selector(showBar), keyEquivalent: "")
        show.target = self
        let login = NSMenuItem(title: "Avvia al login", action: #selector(toggleLaunchAtLogin(_:)), keyEquivalent: "")
        login.target = self
        let quit = NSMenuItem(title: "Esci da Tamagochi", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(info)
        menu.addItem(.separator())
        menu.addItem(show)
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(quit)
        item.menu = menu
        statusItem = item

        // L'icona in alto riflette il pet attuale (uovo, baby, adulto...).
        controller.onLookChange = { [weak self] in
            guard let self else { return }
            self.statusItem?.button?.image = self.controller.menuBarImage()
            self.infoItem?.title = self.controller.infoText()
            self.statusItem?.button?.toolTip = self.controller.infoText()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // niente icona nel Dock: vive nella barra dei menu
app.run()
