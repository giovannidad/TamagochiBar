import AppKit

/// Accesso alle API private (le stesse usate da MTMR/Pock) per tenere la barra sempre visibile.
enum SystemTouchBar {
    static let trayID = NSTouchBarItem.Identifier("it.tamagochi.tray")
    private static var trayItem: NSCustomTouchBarItem?
    private static var trayButton: NSButton?

    private typealias PresenceFn = @convention(c) (NSString, Bool) -> Void

    private static func setPresence(_ on: Bool) {
        guard let h = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY),
              let sym = dlsym(h, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        unsafeBitCast(sym, to: PresenceFn.self)(trayID.rawValue as NSString, on)
    }

    @discardableResult
    static func present(_ bar: NSTouchBar) -> Bool {
        let cls: AnyObject = NSTouchBar.self
        // Variante moderna (macOS 10.14+, usata da MTMR): placement 1 = sopra tutto
        let placementSel = NSSelectorFromString("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
        if cls.responds(to: placementSel), let imp = cls.method(for: placementSel) {
            typealias Fn = @convention(c) (AnyObject, Selector, NSTouchBar, Int64, NSString?) -> Void
            unsafeBitCast(imp, to: Fn.self)(cls, placementSel, bar, 1, trayID.rawValue as NSString)
            return true
        }
        for name in ["presentSystemModalTouchBar:systemTrayItemIdentifier:",
                     "presentSystemModalFunctionBar:systemTrayItemIdentifier:"] {
            let sel = NSSelectorFromString(name)
            if cls.responds(to: sel) {
                _ = cls.perform(sel, with: bar, with: trayID.rawValue as NSString)
                return true
            }
        }
        return false
    }

    static func installTray(target: AnyObject, action: Selector, image: NSImage) {
        let item = NSCustomTouchBarItem(identifier: trayID)
        let button = NSButton(image: image, target: target, action: action)
        item.view = button
        trayItem = item
        trayButton = button
        let cls: AnyObject = NSTouchBarItem.self
        let sel = NSSelectorFromString("addSystemTrayItem:")
        if cls.responds(to: sel) { _ = cls.perform(sel, with: item) }
        setPresence(true)
    }

    static func updateTray(image: NSImage) { trayButton?.image = image }
    static func remove() { setPresence(false) }
}

final class TamaController: NSObject, NSTouchBarDelegate {
    private static let sceneID = NSTouchBarItem.Identifier("it.tamagochi.scene")
    private struct Spec { let id: NSTouchBarItem.Identifier; let title: String; let action: Selector }
    private static let feedID = NSTouchBarItem.Identifier("it.tamagochi.feed")
    private static let playID = NSTouchBarItem.Identifier("it.tamagochi.play")
    private static let cleanID = NSTouchBarItem.Identifier("it.tamagochi.clean")
    private static let lightID = NSTouchBarItem.Identifier("it.tamagochi.light")
    private static let cureID = NSTouchBarItem.Identifier("it.tamagochi.cure")
    private static let eggID = NSTouchBarItem.Identifier("it.tamagochi.egg")
    private static let daysID = NSTouchBarItem.Identifier("it.tamagochi.days")
    private static let batteryID = NSTouchBarItem.Identifier("it.tamagochi.battery")
    private let battery = BatteryMonitor()
    private let batteryLabel: NSTextField = {
        let l = NSTextField(labelWithString: "🔋 –")
        l.alignment = .center
        l.widthAnchor.constraint(equalToConstant: 80).isActive = true
        return l
    }()
    private static let netID = NSTouchBarItem.Identifier("it.tamagochi.net")
    private let net = NetMonitor()
    private var netTimer: Timer?
    private let netLabel: NSTextField = {
        let l = NSTextField(labelWithString: "↓ 0 B/s\n↑ 0 B/s")
        l.maximumNumberOfLines = 2
        l.lineBreakMode = .byClipping
        l.widthAnchor.constraint(equalToConstant: 70).isActive = true
        return l
    }()
    private let daysLabel: NSTextField = {
        let l = NSTextField(labelWithString: "☀️ 1")
        l.font = .monospacedDigitSystemFont(ofSize: 16, weight: .bold)
        l.alignment = .center
        l.widthAnchor.constraint(equalToConstant: 56).isActive = true
        return l
    }()

    private lazy var specs: [Spec] = [
        Spec(id: Self.feedID, title: "🍎", action: #selector(feed)),
        Spec(id: Self.playID, title: "🎾", action: #selector(play)),
        Spec(id: Self.cleanID, title: "🧹", action: #selector(clean)),
        Spec(id: Self.lightID, title: "💡", action: #selector(light)),
        Spec(id: Self.cureID, title: "💊", action: #selector(cure)),
        Spec(id: Self.eggID, title: "🥚", action: #selector(newEgg)),
    ]

    let pet: Pet
    let scene: SceneView
    private var buttons: [NSTouchBarItem.Identifier: NSButton] = [:]
    private var lastLook: String?
    var onLookChange: (() -> Void)?

    private(set) lazy var touchBar: NSTouchBar = {
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [Self.sceneID] + specs.map { $0.id } + [Self.daysID, Self.netID, Self.batteryID]
        return bar
    }()

    init(pet: Pet) {
        self.pet = pet
        self.scene = SceneView(pet: pet)
        super.init()
        scene.onTap = { [weak self] in self?.tapped() }
        pet.onEvent = { [weak self] event in
            if event == .hatched { self?.scene.trigger(.warm) }
            self?.refresh()
        }
        watchFrontApp()
        resume()
    }

    // MARK: Modalità lavoro (quando Claude è l'app in primo piano)

    private static func isClaude(_ app: NSRunningApplication?) -> Bool {
        guard let app else { return false }
        return app.bundleIdentifier == "com.anthropic.claudefordesktop" || app.localizedName == "Claude"
    }

    private func watchFrontApp() {
        scene.working = Self.isClaude(NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.scene.working = Self.isClaude(app)
        }
    }

    // MARK: Pausa / ripresa (schermo spento, Mac in stop, utente diverso)

    func pause() {
        scene.stop()
        battery.stop()
        netTimer?.invalidate()
        netTimer = nil
    }

    private func updateBattery() {
        guard let pct = battery.percent else { batteryLabel.stringValue = "🔌"; return }
        let icon = battery.charging ? "⚡️" : (battery.onAC ? "🔌" : "🔋")
        let low = pct <= 20 && !battery.onAC
        batteryLabel.attributedStringValue = NSAttributedString(string: "\(icon) \(pct)%", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: low ? NSColor.systemRed : NSColor.white,
        ])
    }

    func resume() {
        scene.start()
        battery.onChange = { [weak self] in self?.updateBattery() }
        battery.start()
        updateBattery()
        guard netTimer == nil else { return }
        net.reset()
        sampleNet()
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.sampleNet() }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        netTimer = t
    }

    private func sampleNet() {
        net.sample()
        let font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        let text = NSMutableAttributedString()
        text.append(NSAttributedString(string: "↓ " + NetMonitor.format(net.down) + "\n",
                                       attributes: [.font: font, .foregroundColor: NSColor.systemGreen]))
        text.append(NSAttributedString(string: "↑ " + NetMonitor.format(net.up),
                                       attributes: [.font: font, .foregroundColor: NSColor.systemOrange]))
        netLabel.attributedStringValue = text
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: identifier)
        if identifier == Self.sceneID { item.view = scene; return item }
        if identifier == Self.daysID { item.view = daysLabel; return item }
        if identifier == Self.netID { item.view = netLabel; return item }
        if identifier == Self.batteryID { item.view = batteryLabel; return item }
        guard let spec = specs.first(where: { $0.id == identifier }) else { return nil }
        let button = NSButton(title: spec.title, target: self, action: spec.action)
        button.font = .systemFont(ofSize: 17)
        button.widthAnchor.constraint(equalToConstant: 54).isActive = true
        buttons[identifier] = button
        item.view = button
        return item
    }

    // MARK: Azioni

    private func done(_ result: ActionResult, _ anim: Anim) {
        scene.trigger(result == .ok ? anim : .refuse)
        refresh()
    }

    @objc func showBar() { SystemTouchBar.present(touchBar) }
    @objc private func feed() { done(pet.feed(), .eat) }
    @objc private func play() { done(pet.play(), .play) }
    @objc private func clean() { done(pet.clean(), .cuddle) }
    @objc private func light() { done(pet.toggleLight(), .cuddle) }
    @objc private func cure() { done(pet.cure(), .cuddle) }
    @objc private func newEgg() { done(pet.newEgg(), .warm) }

    private func tapped() {
        switch pet.stage {
        case .egg: pet.warmEgg(); scene.trigger(.warm)
        case .dead: break
        default: done(pet.cuddle(), .hop)   // toccare il pet = giocarci: salta e fa i cuoricini
        }
    }

    // MARK: Stato dei pulsanti

    func refresh() {
        let s = pet.state
        let alive = pet.alive
        func set(_ id: NSTouchBarItem.Identifier, _ enabled: Bool, title: String? = nil) {
            guard let b = buttons[id] else { return }
            b.isEnabled = enabled
            if let title, b.title != title { b.title = title }
        }
        set(Self.feedID, alive && !s.sleeping)
        set(Self.playID, alive && !s.sleeping && !s.sick)
        set(Self.cleanID, alive && s.poops > 0)
        set(Self.lightID, alive, title: s.sleeping ? "☀️" : "💡")
        set(Self.cureID, alive && s.sick)
        set(Self.eggID, s.stage == .dead)
        let dayText = s.stage == .egg ? "☀️ –" : "☀️ \(pet.days)"
        if daysLabel.stringValue != dayText { daysLabel.stringValue = dayText }

        let look = "\(s.seed)-\(s.stage.rawValue)"
        if look != lastLook {
            lastLook = look
            SystemTouchBar.updateTray(image: trayImage())
            onLookChange?()
        }
    }

    // MARK: Immagini

    private func currentSprite() -> (Sprite, Palette) {
        let s = pet.state
        let pal = Palette(seed: s.seed)
        switch s.stage {
        case .egg: return (Sprite.egg(seed: s.seed), pal)
        case .baby: return (Sprite.creature(seed: s.seed, stage: 0), pal)
        case .child: return (Sprite.creature(seed: s.seed, stage: 1), pal)
        default: return (Sprite.creature(seed: s.seed, stage: 2), pal)
        }
    }

    func trayImage() -> NSImage {
        let (sp, pal) = currentSprite()
        return sp.image(cell: 0.75, pad: 0, palette: pal)
    }

    /// Nome, tipo e stadio, per il menu in alto.
    func infoText() -> String {
        let s = pet.state
        let cr = Creature(seed: s.seed)
        let shiny = cr.shiny ? " · cromatico ✨" : ""
        switch s.stage {
        case .egg: return "Uovo · \(cr.type.nome)\(shiny)"
        case .baby: return "\(cr.name(stage: 0)) · \(cr.type.nome)\(shiny)"
        case .child: return "\(cr.name(stage: 1)) · \(cr.type.nome)\(shiny)"
        case .adult: return "\(cr.name(stage: 2)) · \(cr.type.nome)\(shiny)"
        case .dead: return "† \(cr.name(stage: 2)) · \(cr.type.nome)"
        }
    }

    /// Icona per la barra dei menu: sagoma bianca del pet attuale (template), alta fino a ~21 punti.
    func menuBarImage() -> NSImage {
        let (sp, _) = currentSprite()
        return sp.templateImage(cell: 0.75)
    }
}
