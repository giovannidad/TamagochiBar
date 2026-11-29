import AppKit

enum Cell: UInt8 { case empty, body, shade, light, outline, accent }

/// Colori casuali, uguali per tutta la vita di un pet (derivati dal seed).
struct Palette {
    let body: NSColor, shade: NSColor, light: NSColor, outline: NSColor, accent: NSColor, eye: NSColor

    init(seed: UInt64) {
        var r = SplitMix64(seed: seed ^ 0xA5A5_1234_5678_9ABC)
        let hue = r.unit()
        let sat = 0.55 + r.unit() * 0.35
        let accentHue = (hue + 0.33 + r.unit() * 0.34).truncatingRemainder(dividingBy: 1)
        body = NSColor(hue: hue, saturation: sat, brightness: 0.95, alpha: 1)
        shade = NSColor(hue: hue, saturation: min(1, sat + 0.1), brightness: 0.70, alpha: 1)
        light = NSColor(hue: hue, saturation: sat * 0.3, brightness: 1.0, alpha: 1)
        outline = NSColor(hue: hue, saturation: min(1, sat + 0.2), brightness: 0.33, alpha: 1)
        accent = NSColor(hue: accentHue, saturation: 0.85, brightness: 1.0, alpha: 1)
        eye = NSColor(white: 0.06, alpha: 1)
    }

    func color(_ cell: Cell) -> NSColor? {
        switch cell {
        case .empty: return nil
        case .body: return body
        case .shade: return shade
        case .light: return light
        case .outline: return outline
        case .accent: return accent
        }
    }
}

struct Sprite {
    let w: Int
    let h: Int
    var cells: [[Cell]]
    var eyeRow = 0
    var eyeLeft = 0
    var eyeRight = 0
    var eyeH = 1
    var mouthRow = 0
    var isEgg = false

    /// Sagoma monocromatica (template): macOS la disegna bianca sulla barra dei menu scura
    /// e nera su quella chiara. Occhi e bocca (o le macchie dell'uovo) sono "buchi".
    func templateImage(cell: CGFloat) -> NSImage {
        let size = NSSize(width: CGFloat(w) * cell, height: CGFloat(h) * cell)
        let img = NSImage(size: size, flipped: true) { _ in
            NSGraphicsContext.current?.shouldAntialias = false
            func rect(_ x: Int, _ y: Int, _ cw: Int = 1, _ ch: Int = 1) -> NSRect {
                NSRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: CGFloat(cw) * cell, height: CGFloat(ch) * cell)
            }
            NSColor.black.setFill()
            for r in 0..<self.h {
                for x in 0..<self.w where self.cells[r][x] != .empty { rect(x, r).fill() }
            }
            if self.isEgg {
                for r in 0..<self.h {
                    for x in 0..<self.w where self.cells[r][x] == .accent { rect(x, r).fill(using: .clear) }
                }
            } else {
                rect(self.eyeLeft, self.eyeRow, 1, self.eyeH).fill(using: .clear)
                rect(self.eyeRight, self.eyeRow, 1, self.eyeH).fill(using: .clear)
                rect(self.w / 2 - 1, self.mouthRow, 2, 1).fill(using: .clear)
            }
            return true
        }
        img.isTemplate = true
        return img
    }

    mutating func addOutline() {
        let src = cells
        for r in 0..<h {
            for c in 0..<w {
                let cell = src[r][c]
                if cell == .empty || cell == .accent { continue }
                var edge = false
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let rr = r + dr, cc = c + dc
                    if rr < 0 || rr >= h || cc < 0 || cc >= w || src[rr][cc] == .empty { edge = true; break }
                }
                if edge { cells[r][c] = .outline }
            }
        }
    }

    /// Creatura simmetrica generata dal seed. Stessi "geni" a ogni età, solo la taglia cambia.
    static func creature(seed: UInt64, size n: Int) -> Sprite {
        var g = SplitMix64(seed: seed)
        let rxF = 0.84 + g.unit() * 0.2
        let ryF = 0.88 + g.unit() * 0.2
        let earKind = g.int(5)       // 0 niente, 1 punta, 2 larghe, 3 antenna, 4 corna
        let feetKind = g.int(3)      // 0 niente, 1 piedi, 2 gambette
        let bellyKind = g.int(3)     // 0 niente, 1 pancia chiara, 2 strisce
        let spotCount = g.int(4)
        var rnd = SplitMix64(seed: seed ^ (UInt64(n) &* 0x9E37_79B1))

        let hw = n / 2
        let head = earKind == 0 ? 0 : max(1, n / 5)
        let foot = feetKind == 0 ? 0 : max(1, n / 6)
        let bodyH = n - head - foot
        var c = [[Cell]](repeating: [Cell](repeating: .empty, count: n), count: n)

        // Corpo: ellisse con bordo irregolare (solo metà sinistra, poi specchiata)
        for r in head..<(n - foot) {
            for x in 0..<hw {
                let dx = (Double(hw - x) - 0.5) / (Double(hw) * rxF)
                let dy = (Double(r - head) + 0.5 - Double(bodyH) / 2) / (Double(bodyH) / 2 * ryF)
                let threshold = 1.0 + (rnd.unit() - 0.5) * 0.3
                if dx * dx + dy * dy <= threshold { c[r][x] = .body }
            }
        }

        func hasBody(_ col: Int) -> Bool { (0..<n).contains { c[$0][col] != .empty } }
        func columnDown(_ col: Int, from r0: Int) {
            guard hasBody(col) else { return }
            var r = r0
            while r < n && c[r][col] == .empty { c[r][col] = .body; r += 1 }
        }
        func columnUp(_ col: Int, from r0: Int, _ cell: Cell) {
            guard hasBody(col) else { return }
            var r = r0
            while r >= 0 && c[r][col] == .empty { c[r][col] = cell; r -= 1 }
        }

        // Orecchie / antenna / corna
        let ec = max(0, hw - 1 - max(1, hw / 2))
        switch earKind {
        case 1: columnDown(ec, from: 0)
        case 2: columnDown(ec, from: 0); columnDown(min(hw - 1, ec + 1), from: min(1, head - 1))
        case 3:
            columnDown(hw - 1, from: 0)
            if c[0][hw - 1] != .empty { c[0][hw - 1] = .accent }
        case 4:
            let eh = max(0, ec - 1)
            columnDown(eh, from: 0)
            if c[0][eh] != .empty { c[0][eh] = .accent }
        default: break
        }

        // Piedi / gambe
        let fc = max(0, hw / 2 - 1)
        switch feetKind {
        case 1: columnUp(fc, from: n - 1, .shade); columnUp(min(hw - 1, fc + 1), from: n - 1, .shade)
        case 2: columnUp(fc, from: n - 1, .shade)
        default: break
        }

        // Occhi e bocca (calcolati prima, servono per non coprirli con macchie)
        let eyeRow = head + max(1, Int(Double(bodyH) * 0.3))
        let eyeH = n >= 10 ? 2 : 1
        let eyeOff = hw >= 6 ? 2 : 1
        let eyeLeft = hw - 1 - eyeOff
        let mouthRow = min(eyeRow + eyeH + 1, n - foot - 2)

        // Pancia / strisce
        if bellyKind == 1 {
            for r in head..<(n - foot) {
                for x in 0..<hw where c[r][x] == .body {
                    let dx = (Double(hw - x) - 0.5) / (Double(hw) * 0.55)
                    let dy = (Double(r) - (Double(head) + Double(bodyH) * 0.68)) / (Double(bodyH) * 0.26)
                    if dx * dx + dy * dy <= 1 { c[r][x] = .light }
                }
            }
        } else if bellyKind == 2 {
            var r = head + bodyH / 2 + 1
            while r < n - foot - 1 {
                for x in 0..<hw where c[r][x] == .body { c[r][x] = .shade }
                r += 2
            }
        }

        // Macchie
        let lo = mouthRow + 1, hi = n - foot - 2
        if spotCount > 0 && lo <= hi {
            for _ in 0..<spotCount {
                let r = lo + rnd.int(hi - lo + 1)
                let x = 1 + rnd.int(max(1, hw - 1))
                if x < hw, c[r][x] == .body || c[r][x] == .light { c[r][x] = .accent }
            }
        }

        // Specchio
        for r in 0..<n { for x in 0..<hw { c[r][n - 1 - x] = c[r][x] } }

        var sp = Sprite(w: n, h: n, cells: c)
        sp.addOutline()
        sp.eyeRow = eyeRow
        sp.eyeH = eyeH
        sp.eyeLeft = eyeLeft
        sp.eyeRight = n - 1 - eyeLeft
        sp.mouthRow = mouthRow
        return sp
    }

    /// Uovo con macchie casuali.
    static func egg(seed: UInt64) -> Sprite {
        var g = SplitMix64(seed: seed ^ 0x77)
        let w = 10, h = 13
        var c = [[Cell]](repeating: [Cell](repeating: .empty, count: w), count: h)
        for r in 0..<h {
            for x in 0..<w {
                let dy = (Double(r) + 0.5 - 6.8) / 6.5
                let taper = 1.0 - 0.28 * max(0, -dy)
                let dx = (Double(x) + 0.5 - 5.0) / (5.0 * taper)
                if dx * dx + dy * dy <= 1.0 { c[r][x] = .body }
            }
        }
        for x in 0..<w where c[7][x] == .body { c[7][x] = x % 2 == 0 ? .light : .body }
        for _ in 0..<5 {
            let r = 2 + g.int(9), x = 1 + g.int(8)
            if c[r][x] == .body { c[r][x] = .accent }
        }
        var sp = Sprite(w: w, h: h, cells: c)
        sp.addOutline()
        sp.isEgg = true
        return sp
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
            return true
        }
    }
}

/// Icone pixel-art 5x5 per HUD e fumetti.
enum Icons {
    static let heart = [".R.R.", "RRRRR", "RRRRR", ".RRR.", "..R.."]
    static let heartEmpty = [".X.X.", "X.X.X", "X...X", ".X.X.", "..X.."]
    static let apple = ["...g.", ".RRR.", "RRRRR", "RRRRR", ".RRR."]
    static let appleEmpty = ["...g.", ".XXX.", "X...X", "X...X", ".XXX."]
    static let poop = ["..b..", ".bBb.", ".BBB.", "bBBBb", "BBBBB"]
    static let zzz = ["ZZZZ.", "...Z.", "..Z..", ".Z...", "ZZZZ."]
    static let cross = ["..R..", "..R..", "RRRRR", "..R..", "..R.."]

    static let hammerUp = [".GGG.", ".GGG.", "..B..", "..B..", "..B.."]
    static let hammerDown = ["..B..", "..B..", "..B..", ".GGG.", ".GGG."]

    static let colors: [Character: NSColor] = [
        "R": NSColor(red: 1.0, green: 0.25, blue: 0.35, alpha: 1),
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
