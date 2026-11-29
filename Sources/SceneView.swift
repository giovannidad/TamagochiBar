import AppKit

enum Anim { case eat, play, refuse, cuddle, warm, hop }

/// La "stanza" del pet: 1 pixel di gioco = 2 punti sulla Touch Bar (griglia di 15 righe).
final class SceneView: NSView {
    let pet: Pet
    let viewWidth: CGFloat
    var frameCount = 0
    var onTap: (() -> Void)?
    var petX = 80

    // "Modalità lavoro": quando usi Claude il pet costruisce qualcosa (casa, torre, razzo...).
    var working = false {
        didSet { if working != oldValue { lastKey = nil; needsDisplay = true } }
    }
    var workTick = 0
    var workProgress = 0
    var blueprintIndex = 0
    private var doneAt: Int?
    private var workX: Int { cols / 2 - 30 }
    private var isWorking: Bool { working && pet.alive && !pet.state.sleeping }

    private let u: CGFloat = 2
    private let rows = 15
    private var targetX = 80
    private var pause = 0
    private var moving = false
    private var anim: (kind: Anim, start: Int)?
    private var blinkAt = 30
    private var blinkUntil = 0
    private var timer: Timer?
    private var spriteCache: [String: Sprite] = [:]
    private var creatureCache: (seed: UInt64, creature: Creature)?

    private var cols: Int { Int(viewWidth / u) }

    init(pet: Pet, width: CGFloat = 400) {
        self.pet = pet
        self.viewWidth = width
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 30))
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: viewWidth, height: 30) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onTap?() }

    // MARK: Animazione

    // Il timer batte a 5 fps solo quando serve; da addormentato scende a 1 fps.
    // La tolleranza permette a macOS di raggruppare i risvegli della CPU.
    private static let fastInterval = 0.2
    private static let slowInterval = 1.0
    private var interval = SceneView.fastInterval
    private var lastKey: Int?

    func start() {
        guard timer == nil else { return }
        schedule(SceneView.fastInterval)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func schedule(_ seconds: TimeInterval) {
        timer?.invalidate()
        interval = seconds
        let t = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in self?.step() }
        t.tolerance = seconds * 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // Gioco: ogni volta una variante diversa a caso (salti, palla da rincorrere, magia, ballo).
    var playVariant = 0
    var playDir = 1

    func trigger(_ kind: Anim) {
        if kind == .play {
            var v = Int.random(in: 0..<4)
            if v == playVariant { v = (v + 1 + Int.random(in: 0..<3)) % 4 }
            playVariant = v
            playDir = (cols - petX) > petX ? 1 : -1      // corre verso il lato con più spazio
        }
        anim = (kind, frameCount)
        if timer != nil && interval != SceneView.fastInterval { schedule(SceneView.fastInterval) }
        lastKey = nil
        needsDisplay = true
    }

    private func duration(_ k: Anim) -> Int {
        switch k { case .eat: return 14; case .play: return 26; case .refuse: return 8; case .cuddle: return 10; case .warm: return 8; case .hop: return 8 }
    }

    private func step() {
        frameCount += 1
        advanceMovement()
        if let a = anim, frameCount - a.start >= duration(a.kind) { anim = nil }
        if frameCount >= blinkAt {
            blinkUntil = frameCount + 2
            blinkAt = frameCount + Int.random(in: 25...60)
        }
        if isWorking && petX == workX { advanceWork() }
        let wanted = (pet.state.sleeping && anim == nil) ? SceneView.slowInterval : SceneView.fastInterval
        if wanted != interval && timer != nil { schedule(wanted) }
        // Ridisegna solo se qualcosa di visibile è cambiato.
        let key = drawKey()
        if key != lastKey {
            lastKey = key
            needsDisplay = true
        }
    }

    // MARK: Cantiere

    private static let blueprints: [[String]] = [
        // casa
        [".....R.....", "....RRR....", "...RRRRR...", "..RRRRRRR..", ".RRRRRRRRR.", "RRRRRRRRRRR",
         ".BBBBBBBBB.", ".BWWBBBWWB.", ".BWWBDBWWB.", ".BBBBDBBBB."],
        // torre
        ["B.B.B.B.B.B", "BBBBBBBBBBB", ".BBBBBBBBB.", ".BBWBBBWBB.", ".BBBBBBBBB.", ".BBBBDBBBB.",
         ".BBBBBBBBB.", ".BWBBBBBWB.", ".BBBBBBBBB.", ".BBBDDDBBB."],
        // razzo
        [".....R.....", "....WWW....", "...WWWWW...", "...WWBWW...", "...WBBBW...", "...WWBWW...",
         "...WWWWW...", "..RWWWWWR..", ".RR.WWW.RR.", "....FFF...."],
    ]

    private func blueprintColors(_ index: Int, _ pal: Palette) -> [Character: NSColor] {
        switch index % 3 {
        case 0: return ["R": pal.accent, "B": NSColor(red: 0.80, green: 0.35, blue: 0.25, alpha: 1),
                        "W": NSColor(red: 0.55, green: 0.82, blue: 1, alpha: 1), "D": NSColor(red: 0.45, green: 0.28, blue: 0.12, alpha: 1)]
        case 1: return ["B": NSColor(white: 0.62, alpha: 1), "W": NSColor(white: 0.2, alpha: 1), "D": NSColor(white: 0.3, alpha: 1)]
        default: return ["R": pal.accent, "W": NSColor(white: 0.95, alpha: 1),
                         "B": NSColor(red: 0.4, green: 0.7, blue: 1, alpha: 1), "F": NSColor(red: 1, green: 0.6, blue: 0.1, alpha: 1)]
        }
    }

    private func blueprintTotal(_ index: Int) -> Int {
        SceneView.blueprints[index % 3].reduce(0) { $0 + $1.filter { $0 != "." }.count }
    }

    /// Ogni "colpo di martello" posa qualche pezzo; a costruzione finita festeggia e ricomincia con un altro progetto.
    private func advanceWork() {
        workTick += 1
        if let d = doneAt {
            if workTick - d >= 16 { doneAt = nil; workProgress = 0; blueprintIndex += 1 }
        } else if workTick % 6 == 3 {
            let total = blueprintTotal(blueprintIndex)
            workProgress += max(3, total / 16)
            if workProgress >= total {
                workProgress = total
                doneAt = workTick
                trigger(.hop)
            }
        }
    }

    private func drawWorksite(_ s: PetState) {
        let pal = palette(s.seed)
        let x0 = workX + spriteSize(s.stage) + 9
        let rowsArt = SceneView.blueprints[blueprintIndex % 3]
        let colors = blueprintColors(blueprintIndex, pal)
        var k = 0
        for (ri, line) in rowsArt.enumerated().reversed() {
            for (ci, ch) in line.enumerated() where ch != "." {
                if k < workProgress, let col = colors[ch] { fill(x0 + ci, rows - 10 + ri, 1, 1, col) }
                else { fill(x0 + ci, rows - 10 + ri, 1, 1, NSColor(white: 0.14, alpha: 1)) }   // "progetto" ancora da costruire
                k += 1
            }
        }
    }

    /// Elmetto, martello e goccia di sudore mentre lavora.
    private func drawWorker(_ s: PetState, sp: Sprite, x: Int, top: Int, n: Int) {
        let yellow = NSColor(red: 1, green: 0.82, blue: 0.1, alpha: 1)
        let fx = x * 2, ft = top * 2
        // elmetto sulla testa
        fillFine(fx + sp.w / 2 - 4, ft + sp.headTop - 1, 8, 2, yellow)
        fillFine(fx + sp.w / 2 - 2, ft + sp.headTop - 2, 4, 1, yellow)
        guard doneAt == nil, anim == nil else { return }
        let down = (workTick / 3) % 2 == 1
        let hx = x + n + 1
        let hy = max(0, min(rows - 5, top + n / 2 - 3))
        icon(down ? Icons.hammerDown : Icons.hammerUp, hx, hy)
        if down && workTick % 6 == 3 {
            fill(hx + 5, hy + 4, 1, 1, yellow)
            fill(hx + 6, hy + 3, 1, 1, yellow)
        }
        fill(x - 1, top + 2 + (workTick / 2) % 3, 1, 1, NSColor(red: 0.5, green: 0.8, blue: 1, alpha: 1))
    }

    /// Riassume tutto ciò che influisce sul disegno: se non cambia, non ridisegno.
    private func drawKey() -> Int {
        let s = pet.state
        var h = Hasher()
        h.combine(s.seed); h.combine(s.stage); h.combine(s.sleeping); h.combine(s.sick); h.combine(s.poops)
        h.combine(Int((s.happiness / 20).rounded(.up)))
        h.combine(Int((s.fullness / 20).rounded(.up)))
        h.combine(Int((s.energy / 100 * 29).rounded()))
        switch s.stage {
        case .egg:
            let near = s.eggSeconds > 22
            h.combine(near)
            h.combine(frameCount % (near ? 8 : 30) < 6 ? frameCount % 2 : 2)
        case .dead:
            h.combine(frameCount)
        default:
            let m = mood(s)
            h.combine(m == .happy ? 2 : (m == .sad ? 0 : 1))
            h.combine(petX)
            h.combine(moving ? (frameCount / 2) % 2 : -1)
            h.combine(frameCount < blinkUntil)
            if m == .sad { h.combine((frameCount / 3) % 2) }
            if s.sleeping { h.combine((frameCount / 6) % 2) }
            let hasNeeds = s.sick || s.fullness < 30 || s.poops > 0 || s.energy < 20
            h.combine(hasNeeds)
            if isWorking {
                h.combine(workProgress); h.combine(blueprintIndex); h.combine((workTick / 3) % 2); h.combine(doneAt != nil)
            }
            if hasNeeds && !s.sleeping { h.combine(frameCount / 14); h.combine(frameCount % 14 < 11) }
        }
        if let a = anim { h.combine(a.kind); h.combine(frameCount - a.start) } else { h.combine(-1) }
        return h.finalize()
    }

    /// Larghezza dello sprite in "pixel grandi" (2 punti): 16, 22 e 28 punti di lato.
    private func spriteSize(_ stage: Stage) -> Int {
        switch stage { case .baby: return 8; case .child: return 11; default: return 14 }
    }

    private func stageIndex(_ stage: Stage) -> Int {
        switch stage { case .baby: return 0; case .child: return 1; default: return 2 }
    }

    private func advanceMovement() {
        let s = pet.state
        guard pet.alive, !s.sleeping, anim == nil else { moving = false; return }
        let n = spriteSize(s.stage)
        let minX = 44, maxX = max(44, cols - n - 4)
        petX = min(max(petX, minX), maxX)
        if working {
            // va al cantiere e si ferma lì
            targetX = min(max(workX, minX), maxX)
            pause = 0
            if petX == targetX { moving = false; return }
        }
        if pause > 0 { pause -= 1; moving = false; return }
        if petX == targetX {
            targetX = Int.random(in: minX...maxX)
            pause = Int.random(in: 6...30)
            moving = false
            return
        }
        moving = true
        if frameCount % (s.stage == .baby ? 3 : 2) == 0 { petX += targetX > petX ? 1 : -1 }
    }

    // MARK: Cache

    private func currentSprite(_ s: PetState) -> Sprite {
        let key = s.stage == .egg ? "\(s.seed)-egg" : "\(s.seed)-\(stageIndex(s.stage))"
        if let sp = spriteCache[key] { return sp }
        if spriteCache.count > 8 { spriteCache.removeAll() }
        let sp = s.stage == .egg ? Sprite.egg(seed: s.seed) : Sprite.creature(seed: s.seed, stage: stageIndex(s.stage))
        spriteCache[key] = sp
        return sp
    }

    private func creature(_ seed: UInt64) -> Creature {
        if let c = creatureCache, c.seed == seed { return c.creature }
        let c = Creature(seed: seed)
        creatureCache = (seed, c)
        return c
    }

    private func palette(_ seed: UInt64) -> Palette { creature(seed).palette }

    // MARK: Disegno

    private func fill(_ x: Int, _ y: Int, _ w: Int = 1, _ h: Int = 1, _ color: NSColor) {
        color.setFill()
        NSRect(x: CGFloat(x) * u, y: CGFloat(y) * u, width: CGFloat(w) * u, height: CGFloat(h) * u).fill()
    }

    /// Rettangolo in punti (1 pixel dello sprite = 1 punto della Touch Bar).
    private func fillFine(_ x: Int, _ y: Int, _ w: Int = 1, _ h: Int = 1, _ color: NSColor) {
        color.setFill()
        NSRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(w), height: CGFloat(h)).fill()
    }

    private func icon(_ art: [String], _ x: Int, _ y: Int, tint: NSColor = NSColor(white: 0.3, alpha: 1)) {
        for (r, line) in art.enumerated() {
            for (c, ch) in line.enumerated() where ch != "." {
                fill(x + c, y + r, 1, 1, ch == "X" ? tint : (Icons.colors[ch] ?? .magenta))
            }
        }
    }

    private enum Mood { case happy, neutral, sad }

    private func mood(_ s: PetState) -> Mood {
        if s.sick || s.fullness < 20 || s.happiness < 30 { return .sad }
        if s.happiness >= 60 && s.fullness >= 40 { return .happy }
        return .neutral
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.shouldAntialias = false
        NSColor.black.setFill()
        bounds.fill()
        let s = pet.state
        switch s.stage {
        case .egg: drawEgg(s)
        case .dead: drawGrave(s)
        default:
            drawHUD(s)
            for i in 0..<s.poops { icon(Icons.poop, cols - 8 - i * 7, rows - 5) }
            if isWorking { drawWorksite(s) }
            drawCreature(s)
        }
    }

    private func drawHUD(_ s: PetState) {
        let hearts = Int((s.happiness / 20).rounded(.up))
        let apples = Int((s.fullness / 20).rounded(.up))
        for i in 0..<5 {
            icon(i < hearts ? Icons.heart : Icons.heartEmpty, 3 + i * 6, 1)
            icon(i < apples ? Icons.apple : Icons.appleEmpty, 3 + i * 6, 7)
        }
        // tipo della creatura
        icon(creature(s.seed).type.icon, 35, 1)
        // barra energia
        fill(3, 13, 29, 1, NSColor(white: 0.2, alpha: 1))
        fill(3, 13, Int((s.energy / 100 * 29).rounded()), 1, NSColor(red: 0.3, green: 0.7, blue: 1, alpha: 1))
    }

    private func drawCreature(_ s: PetState) {
        let sp = currentSprite(s)
        let pal = palette(s.seed)
        let n = sp.w / 2                      // larghezza in "pixel grandi" (2 punti)
        var x = petX
        var lift = 0
        var m = s.sleeping ? Mood.neutral : mood(s)
        var chewing = false
        var t = -1
        var animKind: Anim?
        if let a = anim {
            t = frameCount - a.start
            animKind = a.kind
            switch a.kind {
            case .eat: chewing = t >= 5 && (t / 2) % 2 == 0; m = .happy
            case .play:
                m = .happy
                switch playVariant {
                case 0: lift = Int(abs(sin(Double(t) * 0.55)) * 5)                       // salti
                case 1:                                                                    // insegue la palla
                    let p = Int((sin(Double(t) / 26.0 * .pi) * 30).rounded())
                    x = petX + playDir * Int(Double(p) * 0.9)
                    lift = (t / 2) % 2
                case 2: lift = t % 8 < 4 ? 1 : 0                                           // lancia una magia
                default:                                                                   // balla
                    x = petX + Int((sin(Double(t) * 0.5) * 3).rounded())
                    lift = Int(abs(sin(Double(t) * 0.5)) * 2)
                }
            case .refuse: x += t % 2 == 0 ? -1 : 1; m = .sad
            case .cuddle: m = .happy
            case .hop: lift = Int(abs(sin(Double(t) * 0.42)) * 4); m = .happy
            case .warm: break
            }
        } else if moving {
            lift = (frameCount / 2) % 2
        }
        let top = rows - sp.h / 2 - lift
        let fx = x * 2, ft = top * 2           // origine dello sprite in punti
        func put(_ c: Int, _ r: Int, _ w: Int = 1, _ h: Int = 1, _ color: NSColor) { fillFine(fx + c, ft + r, w, h, color) }

        let sickGreen = NSColor(red: 0.45, green: 0.8, blue: 0.2, alpha: 1)
        func tint(_ c: NSColor) -> NSColor {
            var c = c
            if s.sick { c = c.blended(withFraction: 0.5, of: sickGreen) ?? c }
            if s.sleeping { c = c.blended(withFraction: 0.45, of: .black) ?? c }
            return c
        }

        for r in 0..<sp.h {
            for c in 0..<sp.w {
                if let col = pal.color(sp.cells[r][c]) { put(c, r, 1, 1, tint(col)) }
            }
        }

        // Occhi: grandi, scuri e con un riflesso (o luminosi per gli spettri)
        let blinking = frameCount < blinkUntil
        let open = !s.sleeping && !blinking
        let eyeColor = sp.glowEyes ? pal.accent : pal.eye
        for ec in [sp.eyeLeft, sp.eyeRight] {
            if open {
                put(ec, sp.eyeRow, sp.eyeW, sp.eyeH, eyeColor)
                put(ec, sp.eyeRow, 1, 1, .white)
            } else {
                put(ec, sp.eyeRow + sp.eyeH - 1, sp.eyeW, 1, pal.outline)
            }
        }
        if m == .sad && !s.sleeping && (frameCount / 3) % 2 == 0 {
            put(sp.eyeLeft, sp.eyeRow + sp.eyeH, 1, 1, NSColor(red: 0.5, green: 0.8, blue: 1, alpha: 1))
        }

        // Bocca
        let mw = sp.w >= 22 ? 4 : 2
        let L = sp.w / 2 - mw / 2, my = sp.mouthRow
        if chewing {
            put(L, my, mw, 2, pal.eye)
        } else if !s.sleeping {
            switch m {
            case .happy:
                put(L, my, mw, 1, pal.eye)
                put(L - 1, my - 1, 1, 1, pal.eye); put(L + mw, my - 1, 1, 1, pal.eye)
            case .neutral:
                put(sp.w / 2 - 1, my, 2, 1, pal.eye)
            case .sad:
                put(L, my, mw, 1, pal.eye)
                put(L - 1, my + 1, 1, 1, pal.eye); put(L + mw, my + 1, 1, 1, pal.eye)
            }
        }

        if isWorking { drawWorker(s, sp: sp, x: x, top: top, n: n) }

        // Effetti
        if s.sleeping {
            let zx = x + n, zy = max(0, top - 1) + ((frameCount / 6) % 2)
            icon(Icons.zzz, min(zx, cols - 6), zy)
        }
        if let kind = animKind {
            switch kind {
            case .eat where t < 9:
                icon(Icons.apple, x + n - 2 + (9 - t), top + sp.eyeRow / 2)
            case .play:
                drawPlayFX(s, x: x, top: top, n: n, t: t)
            case .cuddle, .warm, .hop:
                icon(Icons.heart, x - 6, top + n / 2 - t)
                icon(Icons.heart, x + n + 1, top + n / 2 - t - 2)
            default: break
            }
        } else {
            drawNeedBubble(s, x: x, top: top, n: n)
        }
    }

    /// Effetti del gioco: palla che rimbalza, magia del tipo della creatura, note musicali.
    private func drawPlayFX(_ s: PetState, x: Int, top: Int, n: Int, t: Int) {
        let pal = palette(s.seed)
        let type = creature(s.seed).type
        let dir = playDir
        let yellow = NSColor(red: 1, green: 0.85, blue: 0.2, alpha: 1)
        switch playVariant {
        case 1:
            let p = Int((sin(Double(t) / 26.0 * .pi) * 30).rounded())
            let bx = petX + n / 2 + dir * (n / 2 + 8 + p) - 1
            let by = rows - 3 - Int(abs(sin(Double(t) * 0.9)) * 7)
            fill(bx + 1, by, 1, 1, pal.accent2); fill(bx, by + 1, 3, 1, pal.accent2); fill(bx + 1, by + 2, 1, 1, pal.accent2)
            fill(bx + 1, by + 1, 1, 1, .white)
        case 2:
            // scintille che girano attorno e simboli del proprio tipo lanciati in avanti
            for k in 0..<4 {
                let a = Double(t) * 0.4 + Double(k) * .pi / 2
                let sx = x + n / 2 + Int((cos(a) * Double(n / 2 + 4)).rounded())
                let sy = top + n / 2 + Int((sin(a) * Double(n / 2 + 2)).rounded())
                if (t + k) % 2 == 0 { fill(sx, sy, 1, 1, yellow); fill(sx - 1, sy, 3, 1, yellow); fill(sx, sy - 1, 1, 3, yellow) }
                else { fill(sx, sy, 1, 1, .white) }
            }
            for i in 0..<3 {
                let ts = t - 4 - i * 5
                guard ts >= 0, ts < 14 else { continue }
                let px = x + n / 2 + dir * (n / 2 + 2 + ts * 2) - 2
                let py = top + n / 2 - 2 - Int((sin(Double(ts) * 0.3) * 4).rounded())
                icon(type.icon, px, py)
            }
        case 3:
            icon(Icons.note, x - 7, top + n / 2 - (t % 12))
            icon(Icons.note, x + n + 2, top + n / 2 - ((t + 6) % 12))
        default:
            break
        }
    }

    private func drawNeedBubble(_ s: PetState, x: Int, top: Int, n: Int) {
        guard !s.sleeping else { return }
        var needs: [[String]] = []
        if s.sick { needs.append(Icons.cross) }
        if s.fullness < 30 { needs.append(Icons.apple) }
        if s.poops > 0 { needs.append(Icons.poop) }
        if s.energy < 20 { needs.append(Icons.zzz) }
        guard !needs.isEmpty, frameCount % 14 < 11 else { return }
        let art = needs[(frameCount / 14) % needs.count]
        var bx = x + n + 1
        if bx + 7 > cols { bx = x - 8 }
        let by = max(0, min(top, rows - 7))
        let bg = NSColor(white: 0.93, alpha: 1)
        fill(bx + 1, by, 5, 1, bg); fill(bx, by + 1, 7, 5, bg); fill(bx + 1, by + 6, 5, 1, bg)
        icon(art, bx + 1, by + 1)
    }

    private func drawEgg(_ s: PetState) {
        let sp = currentSprite(s)
        let pal = palette(s.seed)
        let near = s.eggSeconds > 22
        var wig = 0
        if frameCount % (near ? 8 : 30) < 6 { wig = frameCount % 2 == 0 ? -1 : 1 }
        let fx = Int(viewWidth) / 2 - sp.w / 2 + wig * 2
        let ft = 30 - sp.h
        for r in 0..<sp.h {
            for c in 0..<sp.w {
                if let col = pal.color(sp.cells[r][c]) { fillFine(fx + c, ft + r, 1, 1, col) }
            }
        }
        if near {
            for (dx, dy) in [(7, 6), (8, 7), (9, 6), (10, 7), (11, 8), (6, 8)] { fillFine(fx + dx, ft + dy, 1, 1, pal.outline) }
        }
        if let a = anim, a.kind == .warm {
            let t = frameCount - a.start
            let x = fx / 2, top = ft / 2
            icon(Icons.heart, x - 7, top + 5 - t)
            icon(Icons.heart, x + sp.w / 2 + 2, top + 3 - t)
        }
    }

    private func drawGrave(_ s: PetState) {
        let pal = palette(s.seed)
        let cx = cols / 2
        icon(Icons.grave, cx - 4, rows - 12)
        // il fantasmino, nei colori del pet, fluttua accanto alla tomba
        let gx = cx + 8 + Int((sin(Double(frameCount) * 0.2) * 2).rounded())
        let gy = 3 + Int((sin(Double(frameCount) * 0.15) * 2).rounded())
        let ghost = [".WWWWW.", "WWWWWWW", "WDWWWDW", "WDWWWDW", "WWWWWWW", "WWWWWWW", "WWWWWWW", "W.WW.WW"]
        for (r, line) in ghost.enumerated() {
            for (c, ch) in line.enumerated() where ch != "." {
                fill(gx + c, gy + r, 1, 1, ch == "D" ? pal.eye : pal.light)
            }
        }
    }
}
