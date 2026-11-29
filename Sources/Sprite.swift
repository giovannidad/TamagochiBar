import AppKit

enum Cell: UInt8 { case empty, body, shade, light, belly, outline, accent, accent2, dark }

// MARK: - Tipi, palette e nomi

/// Elemento della creatura: decide palette e parti del corpo.
enum CreatureType: Int, CaseIterable {
    case fuoco, acqua, erba, elettro, spettro, roccia

    var nome: String { ["Fuoco", "Acqua", "Erba", "Elettro", "Spettro", "Roccia"][rawValue] }

    var icon: [String] {
        switch self {
        case .fuoco: return ["..R..", ".RRR.", "RRYRR", "RYYYR", ".RYR."]
        case .acqua: return ["..Z..", ".ZZZ.", "ZZZZZ", "ZZWZZ", ".ZZZ."]
        case .erba: return [".ggg.", "ggggg", "ggggg", ".ggg.", "..B.."]
        case .elettro: return ["...YY", "..YY.", ".YYYY", "..YY.", ".YY.."]
        case .spettro: return ["PPPPP", "PDPDP", "PPPPP", "PPPPP", "P.P.P"]
        case .roccia: return ["..G..", ".GGG.", "GGGGG", "GGGGG", ".GGG."]
        }
    }
}

/// Colori casuali della creatura: tinta casuale dentro la gamma del suo tipo
/// (e, con il 12% di probabilità, una versione "cromatica" con colori del tutto casuali).
struct Palette {
    let body, shade, light, belly, outline, accent, accent2, dark, eye: NSColor
    let glowEyes: Bool

    init(type: CreatureType, shiny: Bool, rng r: inout SplitMix64) {
        func hsb(_ h: Double, _ s: Double, _ b: Double) -> NSColor {
            var hh = h.truncatingRemainder(dividingBy: 1)
            if hh < 0 { hh += 1 }
            return NSColor(hue: hh, saturation: min(1, max(0, s)), brightness: min(1, max(0, b)), alpha: 1)
        }
        var hue: Double, sat: Double, bri: Double
        switch type {
        case .fuoco: hue = r.unit() * 0.07; sat = 0.85; bri = 0.98
        case .acqua: hue = 0.52 + r.unit() * 0.10; sat = 0.75; bri = 0.95
        case .erba: hue = 0.25 + r.unit() * 0.13; sat = 0.70; bri = 0.85
        case .elettro: hue = 0.10 + r.unit() * 0.10; sat = 0.85; bri = 1.0
        case .spettro: hue = 0.72 + r.unit() * 0.13; sat = 0.55; bri = 0.62
        case .roccia: hue = 0.05 + r.unit() * 0.08; sat = 0.35; bri = 0.66
        }
        let jitter = r.unit() * 0.03
        var acc: NSColor, acc2: NSColor
        switch type {
        case .fuoco: acc = hsb(0.07 + jitter, 0.95, 1); acc2 = hsb(0.14 + jitter, 0.85, 1)
        case .acqua: acc = hsb(hue + 0.02, 0.55, 1.0); acc2 = hsb(hue, 0.15, 1.0)
        case .erba: acc = hsb(hue - 0.03, 0.85, 0.55); acc2 = hsb(0.92 + jitter, 0.55, 1.0)
        case .elettro: acc = hsb(0.52, 0.55, 1.0); acc2 = hsb(0.16, 0.35, 1.0)
        case .spettro: acc = hsb(0.9 + jitter, 0.7, 1.0); acc2 = hsb(hue, 0.25, 1.0)
        case .roccia: acc = hsb(hue, 0.35, 0.40); acc2 = hsb(r.unit(), 0.55, 1.0)
        }
        let roll = r.unit()
        if shiny {
            hue = roll
            acc = hsb(hue + 0.5, 0.8, 1)
            acc2 = hsb(hue + 0.25, 0.6, 1)
        }
        body = hsb(hue, sat, bri)
        shade = hsb(hue, sat + 0.1, bri - 0.25)
        light = hsb(hue, sat * 0.55, bri + 0.12)
        belly = hsb(hue + 0.02, sat * 0.22, 0.97)
        outline = hsb(hue, sat + 0.15, 0.26)
        dark = hsb(hue, sat, 0.30)
        accent = acc
        accent2 = acc2
        eye = NSColor(white: 0.06, alpha: 1)
        glowEyes = type == .spettro
    }

    init(seed: UInt64) { self = Creature(seed: seed).palette }

    func color(_ cell: Cell) -> NSColor? {
        switch cell {
        case .empty: return nil
        case .body: return body
        case .shade: return shade
        case .light: return light
        case .belly: return belly
        case .outline: return outline
        case .accent: return accent
        case .accent2: return accent2
        case .dark: return dark
        }
    }
}

/// "Geni" della creatura, tutti derivati dal seed: tipo, cromatica, colori e nome.
struct Creature {
    let type: CreatureType
    let shiny: Bool
    let palette: Palette
    private let prefix: String
    private let mid: String
    private let tail: String

    init(seed: UInt64) {
        var r = SplitMix64(seed: seed ^ 0xA5A5_1234_5678_9ABC)
        let t = CreatureType(rawValue: r.int(6))!
        let sh = r.unit() < 0.12
        type = t
        shiny = sh
        palette = Palette(type: t, shiny: sh, rng: &r)
        let prefixes: [[String]] = [
            ["Fiam", "Pir", "Ard", "Brac"], ["Aqu", "Mar", "Nur", "Gorg"], ["Fol", "Bos", "Ver", "Rad"],
            ["Volt", "Fulm", "Zap", "Scint"], ["Om", "Spe", "Neb", "Lum"], ["Rup", "Sas", "Gran", "Cris"],
        ]
        prefix = prefixes[t.rawValue][r.int(4)]
        mid = ["ar", "el", "ur", "on", "il", "az", "om"][r.int(7)]
        tail = ["ax", "on", "ur", "ion", "or"][r.int(5)]
    }

    /// Nome nei tre stadi (0 baby, 1 bambino, 2 adulto): cambia a ogni evoluzione.
    func name(stage: Int) -> String {
        switch stage {
        case 0: return prefix + "i"
        case 1: return prefix + mid + "o"
        default: return prefix + mid + tail
        }
    }
}

// MARK: - Tela di disegno

struct Canvas {
    let w: Int
    let h: Int
    var g: [[Cell]]

    init(w: Int, h: Int) {
        self.w = w
        self.h = h
        g = [[Cell]](repeating: [Cell](repeating: .empty, count: w), count: h)
    }

    mutating func set(_ r: Int, _ c: Int, _ cell: Cell, onlyEmpty: Bool = false, onlyOn: Cell? = nil) {
        guard r >= 0, r < h, c >= 0, c < w else { return }
        if onlyEmpty && g[r][c] != .empty { return }
        if let on = onlyOn, g[r][c] != on { return }
        g[r][c] = cell
    }

    mutating func ell(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ cell: Cell,
                      onlyEmpty: Bool = false, onlyOn: Cell? = nil) {
        guard rx > 0, ry > 0 else { return }
        let r0 = max(0, Int((cy - ry).rounded(.down))), r1 = min(h - 1, Int((cy + ry).rounded(.up)))
        let c0 = max(0, Int((cx - rx).rounded(.down))), c1 = min(w - 1, Int((cx + rx).rounded(.up)))
        guard r0 <= r1, c0 <= c1 else { return }
        for r in r0...r1 {
            for c in c0...c1 {
                let dx = (Double(c) + 0.5 - cx) / rx, dy = (Double(r) + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1 { set(r, c, cell, onlyEmpty: onlyEmpty, onlyOn: onlyOn) }
            }
        }
    }

    /// Tratto che si assottiglia da w0 a w1 (punti come (x, y)).
    mutating func stroke(_ a: (Double, Double), _ b: (Double, Double), _ w0: Double, _ w1: Double, _ cell: Cell) {
        let steps = max(2, Int(max(abs(b.0 - a.0), abs(b.1 - a.1)) * 2))
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let wd = max(1.0, w0 + (w1 - w0) * t)
            ell(a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t, wd / 2, wd / 2, cell)
        }
    }

    func leftEdge(_ r: Int) -> Double {
        guard r >= 0, r < h else { return Double(w) / 2 }
        for c in 0..<w where g[r][c] != .empty { return Double(c) }
        return Double(w) / 2
    }

    /// Ombreggiatura (luce dall'alto), pancia e contorno scuro.
    mutating func shadeAndOutline(belly: (cx: Double, cy: Double, rx: Double, ry: Double)?) {
        // distanza dal bordo (Manhattan), massimo 99
        var d = [[Int]](repeating: [Int](repeating: 99, count: w), count: h)
        for r in 0..<h {
            for c in 0..<w {
                if g[r][c] == .empty { d[r][c] = 0 }
                else if r == 0 || c == 0 || r == h - 1 || c == w - 1 { d[r][c] = 1 }
            }
        }
        for r in 0..<h { for c in 0..<w where d[r][c] > 0 {
            if r > 0 { d[r][c] = min(d[r][c], d[r - 1][c] + 1) }
            if c > 0 { d[r][c] = min(d[r][c], d[r][c - 1] + 1) }
        } }
        for r in stride(from: h - 1, through: 0, by: -1) { for c in stride(from: w - 1, through: 0, by: -1) where d[r][c] > 0 {
            if r < h - 1 { d[r][c] = min(d[r][c], d[r + 1][c] + 1) }
            if c < w - 1 { d[r][c] = min(d[r][c], d[r][c + 1] + 1) }
        } }

        var minR = h, maxR = 0
        for r in 0..<h { for c in 0..<w where g[r][c] == .body { minR = min(minR, r); maxR = max(maxR, r) } }
        for r in 0..<h {
            for c in 0..<w where g[r][c] == .body {
                let t = Double(r - minR) / Double(max(1, maxR - minR))
                let center = abs(Double(c) + 0.5 - Double(w) / 2) / Double(w)
                if t < 0.30 && d[r][c] >= 2 && d[r][c] <= 3 && center < 0.28 { g[r][c] = .light }
                else if t > 0.76 || (d[r][c] == 2 && t > 0.55) { g[r][c] = .shade }
            }
        }
        if let b = belly {
            for r in 0..<h {
                for c in 0..<w where g[r][c] == .body || g[r][c] == .light || g[r][c] == .shade {
                    let dx = (Double(c) + 0.5 - b.cx) / b.rx, dy = (Double(r) + 0.5 - b.cy) / b.ry
                    if dx * dx + dy * dy <= 1 { g[r][c] = .belly }
                }
            }
        }
        // contorno
        let src = g
        for r in 0..<h {
            for c in 0..<w where src[r][c] != .empty {
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    if rr < 0 || rr >= h || cc < 0 || cc >= w || src[rr][cc] == .empty { g[r][c] = .outline; break }
                }
            }
        }
    }
}

// MARK: - Sprite

struct Sprite {
    let w: Int
    let h: Int
    var cells: [[Cell]]
    var eyeRow = 0
    var eyeLeft = 0
    var eyeRight = 0
    var eyeW = 2
    var eyeH = 3
    var mouthRow = 0
    var headTop = 0
    var glowEyes = false
    var isEgg = false

    /// Sprite a "pixel da 1 punto": 16 (baby), 22 (bambino) o 28 (adulto) pixel di lato.
    static func creature(seed: UInt64, stage st: Int) -> Sprite {
        let cr = Creature(seed: seed)
        var gen = SplitMix64(seed: seed ^ 0xC0FF_EE00_1234)
        let arch = gen.int(3)                       // 0 tondo, 1 bipede, 2 alto
        let wf = 0.88 + gen.unit() * 0.22
        let hasBelly = cr.type != .spettro && gen.int(5) != 0
        var rnd = SplitMix64(seed: seed ^ (UInt64(st + 1) &* 0x9E37_79B1))

        let n = [16, 22, 28][st]
        let N = Double(n), cx = N / 2
        var cv = Canvas(w: n, h: n)

        // Corpo
        var eyeRowF = 0.45
        switch arch {
        case 1:
            cv.ell(cx, 0.38 * N, 0.31 * N * wf, 0.17 * N, .body)
            cv.ell(cx, 0.70 * N, 0.25 * N * wf, 0.22 * N, .body)
            cv.ell(cx - 0.31 * N * wf, 0.66 * N, 0.07 * N, 0.11 * N, .body)
            eyeRowF = 0.33
        case 2:
            cv.ell(cx, 0.58 * N, 0.30 * N * wf, 0.35 * N, .body)
            eyeRowF = 0.40
        default:
            cv.ell(cx, 0.60 * N, 0.40 * N * wf, 0.32 * N, .body)
        }
        if cr.type == .spettro { cv.ell(cx, 0.87 * N, 0.30 * N * wf, 0.11 * N, .body) }   // "gonna" del fantasma
        else if arch == 1 { cv.ell(cx - 0.13 * N, 0.92 * N, 0.07 * N, 0.08 * N, .shade, onlyEmpty: true) }
        else { cv.ell(cx - 0.19 * N, 0.93 * N, 0.10 * N, 0.06 * N, .shade, onlyEmpty: true) }

        let ht = (0..<n).first { cv.g[$0][n / 2 - 1] != .empty } ?? 0       // riga della cima della testa
        let bot = (0..<n).last { cv.g[$0][n / 2 - 1] != .empty } ?? n - 1
        let mid = Int(0.55 * N)

        // Occhi (servono anche per le guance)
        let eyeW = n >= 28 ? 3 : 2
        let eyeH = n >= 28 ? 4 : 3
        let eyeRow = Int(eyeRowF * N)
        let eyeLeft = Int((cx - 0.17 * N - Double(eyeW) / 2).rounded())
        let eyeRight = n - eyeLeft - eyeW

        // Caratteristiche del tipo (si disegna solo la metà sinistra: poi si specchia)
        let stg = Double(st)
        switch cr.type {
        case .fuoco:
            // fiamma sulla testa
            let fh = min(max(2, Int((0.13 + 0.07 * stg) * N)), max(2, ht))
            let mh = max(1, Int(0.10 * N))
            for i in 0..<fh {
                let r = ht - i
                let w = max(0, Int((Double(mh) * Double(fh - i) / Double(fh)).rounded()))
                for k in 0...w {
                    let inner = k < w && i < (fh * 6) / 10
                    cv.set(r, n / 2 - 1 - k, inner ? .accent2 : .accent)
                }
            }
        case .acqua:
            let fin = min(Double(max(2, Int((0.14 + 0.08 * stg) * N))), Double(ht) * 0.85)
            cv.ell(cx, Double(ht) - fin * 0.35, max(1.0, 0.07 * N), fin * 0.75, .accent, onlyEmpty: true)
            if st >= 1 {
                let le = cv.leftEdge(mid)
                cv.stroke((le + 1, Double(mid)), (le - 0.14 * N, Double(mid) + 0.05 * N), 0.12 * N, 0.04 * N, .accent)
            }
            if st >= 2 {
                for _ in 0..<3 {
                    let r = Int(0.5 * N) + rnd.int(max(1, Int(0.3 * N))), c = Int(0.25 * N) + rnd.int(max(1, Int(0.2 * N)))
                    cv.set(r, c, .accent2, onlyOn: .body)
                }
            }
        case .erba:
            let top = Double(ht)
            if st == 0 {
                cv.stroke((cx - 0.5, top + 1), (cx - 0.5, top - 0.10 * N), 1.5, 1.5, .accent)
                cv.stroke((cx - 1, top - 0.06 * N), (cx - 0.17 * N, top - 0.15 * N), 0.10 * N, 0.02 * N, .accent)
            } else {
                cv.stroke((cx - 1, top + 1), (cx - 0.24 * N, top - 0.12 * N), 0.14 * N, 0.03 * N, .accent)
                cv.stroke((cx - 1, top + 1), (cx - 0.10 * N, top - 0.20 * N), 0.12 * N, 0.03 * N, .accent)
            }
            if st >= 2 {
                cv.ell(cx, top - 0.12 * N, 0.08 * N, 0.08 * N, .accent2)
                cv.ell(cx, top - 0.12 * N, 0.035 * N, 0.035 * N, .accent)
            }
        case .elettro:
            // orecchie rotonde, antenne con pallina e guance a scintilla
            let rise = min(Double(ht) - 0.5, 0.22 * N * (0.7 + 0.35 * stg))
            let ax = cx - 0.12 * N
            cv.ell(cx - 0.26 * N, Double(ht) + 0.06 * N, max(1.2, 0.08 * N), max(1.4, 0.10 * N), .body)
            cv.stroke((ax, Double(ht) + 1), (ax - 0.08 * N, Double(ht) - rise), 1.3, 1.3, .dark)
            cv.ell(ax - 0.08 * N, Double(ht) - rise, max(1.2, 0.05 * N), max(1.2, 0.05 * N), .accent2)
            cv.ell(cx - 0.27 * N, Double(eyeRow) + Double(eyeH) / 2 + 1, max(1.0, 0.05 * N), max(1.0, 0.05 * N), .accent)
            if st >= 2 {
                cv.stroke((cx + 1, 0.62 * N), (cx - 1.5, 0.70 * N), 1.2, 1.2, .accent)
                cv.stroke((cx - 1.5, 0.70 * N), (cx + 1, 0.76 * N), 1.2, 1.2, .accent)
                cv.stroke((cx + 1, 0.76 * N), (cx - 1, 0.85 * N), 1.2, 1.2, .accent)
            }
        case .spettro:
            let orb = max(1.0, 0.06 * N + stg * 0.01 * N)
            cv.ell(cx - 0.30 * N, Double(ht) - 0.02 * N, orb, orb, .accent2)
            if st >= 1 { cv.ell(cx - 0.40 * N, 0.50 * N, orb, orb, .accent2) }
            if st >= 2 { cv.stroke((cx - 0.12 * N, Double(ht) + 1), (cx - 0.20 * N, Double(ht) - 0.12 * N), 0.10 * N, 0.02 * N, .accent) }
        case .roccia:
            for _ in 0..<(3 + st * 2) {
                let r = ht + 2 + rnd.int(max(1, bot - ht - 4))
                let le = cv.leftEdge(r)
                let rad = max(1.0, 0.07 * N)
                cv.ell(le + 0.6, Double(r) + 0.5, rad, rad, .body)
            }
            if st >= 1 {
                cv.ell(cx, Double(ht) + 0.04 * N, 0.15 * N, 0.07 * N, .accent)
                let le = cv.leftEdge(mid)
                cv.stroke((le + 1, Double(mid) - 0.05 * N), (le - 0.10 * N, Double(mid) - 0.20 * N), 0.09 * N, 0.02 * N, .accent)
            }
            if st >= 2 {
                let up = min(0.17 * N, Double(ht) - 0.5)
                cv.stroke((cx - 0.10 * N, Double(ht) + 1), (cx - 0.14 * N, Double(ht) - up), 0.10 * N, 0.02 * N, .accent2)
            }
        }

        // Specchio: la metà sinistra diventa anche la destra
        for r in 0..<n { for c in 0..<n / 2 { cv.g[r][n - 1 - c] = cv.g[r][c] } }

        // Il fantasma finisce con un bordo frastagliato
        if cr.type == .spettro {
            for c in 0..<n where min(c, n - 1 - c) % 4 < 2 {
                cv.g[n - 1][c] = .empty
                if n >= 22 { cv.g[n - 2][c] = .empty }
            }
        }

        cv.shadeAndOutline(belly: hasBelly ? (cx, (arch == 2 ? 0.74 : 0.76) * N, 0.17 * N, 0.14 * N) : nil)

        var sp = Sprite(w: n, h: n, cells: cv.g)
        sp.eyeRow = eyeRow
        sp.eyeW = eyeW
        sp.eyeH = eyeH
        sp.eyeLeft = eyeLeft
        sp.eyeRight = eyeRight
        sp.mouthRow = min(eyeRow + eyeH + (n >= 22 ? 2 : 1), n - 3)
        sp.headTop = ht
        sp.glowEyes = cr.palette.glowEyes
        return sp
    }

    /// Uovo con macchie nei colori del tipo.
    static func egg(seed: UInt64) -> Sprite {
        var gen = SplitMix64(seed: seed ^ 0x77)
        var cv = Canvas(w: 18, h: 24)
        for r in 0..<24 {
            for c in 0..<18 {
                let dy = (Double(r) + 0.5 - 13.2) / 11.0
                let taper = 1.0 - 0.32 * max(0, -dy)
                let dx = (Double(c) + 0.5 - 9.0) / (9.0 * taper)
                if dx * dx + dy * dy <= 1 { cv.g[r][c] = .body }
            }
        }
        for r in 13...14 { for c in 0..<18 where cv.g[r][c] == .body && (c + r) % 4 < 2 { cv.g[r][c] = .light } }
        for _ in 0..<7 {
            let r = 3 + gen.int(18), c = 2 + gen.int(14)
            cv.ell(Double(c) + 0.5, Double(r) + 0.5, 1.3, 1.3, gen.int(2) == 0 ? .accent : .accent2, onlyOn: .body)
        }
        cv.shadeAndOutline(belly: nil)
        var sp = Sprite(w: 18, h: 24, cells: cv.g)
        sp.isEgg = true
        return sp
    }

    // MARK: Immagini

    /// Sagoma monocromatica (template): macOS la disegna bianca sulla barra dei menu scura
    /// e nera su quella chiara. Occhi e bocca (o le macchie dell'uovo) sono "buchi".
    func templateImage(cell: CGFloat) -> NSImage {
        let size = NSSize(width: CGFloat(w) * cell, height: CGFloat(h) * cell)
        let img = NSImage(size: size, flipped: true) { _ in
            NSGraphicsContext.current?.shouldAntialias = true    // celle da 0,75 pt: bordi morbidi ma forma fedele
            func rect(_ x: Int, _ y: Int, _ cw: Int = 1, _ ch: Int = 1) -> NSRect {
                NSRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: CGFloat(cw) * cell, height: CGFloat(ch) * cell)
            }
            NSColor.black.setFill()
            let shape = NSBezierPath()      // un solo tracciato: niente linee di giunzione tra i pixel
            for r in 0..<self.h {
                for x in 0..<self.w where self.cells[r][x] != .empty { shape.appendRect(rect(x, r)) }
            }
            shape.fill()
            if self.isEgg {
                for r in 0..<self.h {
                    for x in 0..<self.w where self.cells[r][x] == .accent || self.cells[r][x] == .accent2 { rect(x, r).fill(using: .clear) }
                }
            } else {
                rect(self.eyeLeft, self.eyeRow, self.eyeW, self.eyeH).fill(using: .clear)
                rect(self.eyeRight, self.eyeRow, self.eyeW, self.eyeH).fill(using: .clear)
                rect(self.w / 2 - 2, self.mouthRow, 4, 1).fill(using: .clear)
            }
            return true
        }
        img.isTemplate = true
        return img
    }

    func image(cell: CGFloat, pad: Int, palette: Palette, background: NSColor? = nil, corner: CGFloat = 0) -> NSImage {
        let size = NSSize(width: CGFloat(w + pad * 2) * cell, height: CGFloat(h + pad * 2) * cell)
        return NSImage(size: size, flipped: true) { rect in
            NSGraphicsContext.current?.shouldAntialias = false
            if let bg = background {
                bg.setFill()
                NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner).fill()
            }
            for r in 0..<self.h {
                for x in 0..<self.w {
                    guard let col = palette.color(self.cells[r][x]) else { continue }
                    col.setFill()
                    NSRect(x: CGFloat(x + pad) * cell, y: CGFloat(r + pad) * cell, width: cell, height: cell).fill()
                }
            }
            if !self.isEgg {
                // occhi e bocca, per le anteprime
                let eye = palette.glowEyes ? palette.accent : palette.eye
                eye.setFill()
                for ex in [self.eyeLeft, self.eyeRight] {
                    NSRect(x: CGFloat(ex + pad) * cell, y: CGFloat(self.eyeRow + pad) * cell,
                           width: CGFloat(self.eyeW) * cell, height: CGFloat(self.eyeH) * cell).fill()
                }
                NSColor.white.setFill()
                for ex in [self.eyeLeft, self.eyeRight] {
                    NSRect(x: CGFloat(ex + pad) * cell, y: CGFloat(self.eyeRow + pad) * cell, width: cell, height: cell).fill()
                }
                palette.eye.setFill()
                NSRect(x: CGFloat(self.w / 2 - 1 + pad) * cell, y: CGFloat(self.mouthRow + pad) * cell,
                       width: 2 * cell, height: cell).fill()
            }
            return true
        }
    }
}

// MARK: - Icone

/// Icone pixel-art 5x5 per HUD e fumetti.
enum Icons {
    static let heart = [".R.R.", "RRRRR", "RRRRR", ".RRR.", "..R.."]
    static let heartEmpty = [".X.X.", "X.X.X", "X...X", ".X.X.", "..X.."]
    static let apple = ["...g.", ".RRR.", "RRRRR", "RRRRR", ".RRR."]
    static let appleEmpty = ["...g.", ".XXX.", "X...X", "X...X", ".XXX."]
    static let poop = ["..b..", ".bBb.", ".BBB.", "bBBBb", "BBBBB"]
    static let zzz = ["ZZZZ.", "...Z.", "..Z..", ".Z...", "ZZZZ."]
    static let cross = ["..R..", "..R..", "RRRRR", "..R..", "..R.."]
    static let note = ["..PP.", "..P.P", "..P..", ".PP..", ".PP.."]
    static let hammerUp = [".GGG.", ".GGG.", "..B..", "..B..", "..B.."]
    static let hammerDown = ["..B..", "..B..", "..B..", ".GGG.", ".GGG."]

    static let colors: [Character: NSColor] = [
        "R": NSColor(red: 1.0, green: 0.25, blue: 0.35, alpha: 1),
        "Y": NSColor(red: 1.0, green: 0.85, blue: 0.2, alpha: 1),
        "P": NSColor(red: 0.72, green: 0.42, blue: 1.0, alpha: 1),
        "g": NSColor(red: 0.3, green: 0.85, blue: 0.3, alpha: 1),
        "B": NSColor(red: 0.60, green: 0.38, blue: 0.18, alpha: 1),
        "b": NSColor(red: 0.38, green: 0.22, blue: 0.08, alpha: 1),
        "Z": NSColor(red: 0.2, green: 0.4, blue: 0.95, alpha: 1),
        "W": NSColor(white: 0.95, alpha: 1),
        "D": NSColor(white: 0.1, alpha: 1),
        "G": NSColor(white: 0.62, alpha: 1),
        "H": NSColor(white: 0.30, alpha: 1),
    ]

    static let grave = [
        "..GGGGG..",
        ".GGGGGGG.",
        "GGGGGGGGG",
        "GGGGHGGGG",
        "GGGGHGGGG",
        "GGHHHHHGG",
        "GGGGHGGGG",
        "GGGGHGGGG",
        "GGGGGGGGG",
        "GGGGGGGGG",
        "GGGGGGGGG",
        "GGGGGGGGG",
    ]
}
