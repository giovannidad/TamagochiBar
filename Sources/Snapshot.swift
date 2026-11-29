import AppKit

/// Modalità di test senza Touch Bar: `Tamagochi --snapshot <cartella>` salva due PNG con la scena.
func runSnapshot(dir: String) {
    _ = NSApplication.shared
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

    func scene(_ state: PetState, frame: Int = 9, anim: Anim? = nil, x: Int = 90) -> SceneView {
        let v = SceneView(pet: Pet(state: state, persist: false))
        v.frameCount = frame
        v.petX = x
        if let anim { v.trigger(anim) }
        return v
    }
    func write(_ views: [SceneView], to name: String) {
        let s = 3, gap = 3
        let w = Int(views[0].viewWidth), h = 30
        let totalH = views.count * (h + gap)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * s, pixelsHigh: totalH * s,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        NSColor(white: 0.25, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: w * s, height: totalH * s).fill()
        for (i, v) in views.enumerated() {
            ctx.cgContext.saveGState()
            ctx.cgContext.translateBy(x: 0, y: CGFloat((views.count - 1 - i) * (h + gap) * s))
            ctx.cgContext.scaleBy(x: CGFloat(s), y: CGFloat(s))
            v.displayIgnoringOpacity(v.bounds, in: ctx)
            ctx.cgContext.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/" + name))
    }

    // Anteprima dell'icona bianca della barra dei menu (uovo, baby, bambino, adulti diversi)
    do {
        let scale: CGFloat = 6
        var icons: [Sprite] = [Sprite.egg(seed: 1000)]
        for n in [8, 10, 14] { icons.append(Sprite.creature(seed: 424242, size: n)) }
        for i in 0..<5 { icons.append(Sprite.creature(seed: UInt64(1000 + i * 7919), size: 14)) }
        let cellW = Int(24 * scale), height = Int(26 * scale)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cellW * icons.count, pixelsHigh: height,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        NSColor(white: 0.12, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: cellW * icons.count, height: height).fill()
        for (i, sp) in icons.enumerated() {
            let tpl = sp.templateImage(cell: 1.5)
            let white = NSImage(size: tpl.size, flipped: false) { r in
                tpl.draw(in: r)
                NSColor.white.set()
                r.fill(using: .sourceAtop)
                return true
            }
            let w = tpl.size.width * scale, h = tpl.size.height * scale
            white.draw(in: NSRect(x: CGFloat(i * cellW) + (CGFloat(cellW) - w) / 2, y: (CGFloat(height) - h) / 2, width: w, height: h))
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/menubar.png"))
    }

    // Galleria: stessi stadi, semi diversi
    var gallery: [SceneView] = []
    for i in 0..<10 {
        let st = PetState(seed: UInt64(1000 + i * 7919), stage: .adult, fullness: 80, happiness: 80)
        gallery.append(scene(st, x: 90))
    }
    write(gallery, to: "gallery.png")

    // Stati
    let seed: UInt64 = 424242
    var states: [SceneView] = []
    states.append(scene(PetState(seed: seed, stage: .egg, eggSeconds: 5), frame: 1, x: 90))
    states.append(scene(PetState(seed: seed, stage: .egg, eggSeconds: 25), frame: 2, x: 90))
    states.append(scene(PetState(seed: seed, stage: .baby, fullness: 80, happiness: 85)))
    states.append(scene(PetState(seed: seed, stage: .child, fullness: 80, happiness: 85)))
    states.append(scene(PetState(seed: seed, stage: .adult, fullness: 80, happiness: 85)))
    states.append(scene(PetState(seed: seed, stage: .adult, fullness: 80, happiness: 85, energy: 40, sleeping: true)))
    states.append(scene(PetState(seed: seed, stage: .adult, fullness: 15, happiness: 20, poops: 2, sick: true)))
    states.append(scene(PetState(seed: seed, stage: .adult, fullness: 15, happiness: 45, poops: 3), frame: 16))
    states.append(scene(PetState(seed: seed, stage: .adult, fullness: 60, happiness: 80), frame: 10, anim: .eat))
    states.append(scene(PetState(seed: seed, stage: .child, fullness: 60, happiness: 80), frame: 10, anim: .cuddle))
    for bp in 0..<3 {
        let v = scene(PetState(seed: seed, stage: .adult, fullness: 80, happiness: 85), frame: 9, x: 70)
        v.working = true
        v.blueprintIndex = bp
        v.workProgress = [40, 55, 38][bp]
        v.workTick = 3
        states.append(v)
    }
    states.append(scene(PetState(seed: seed, stage: .dead)))
    write(states, to: "states.png")
}
