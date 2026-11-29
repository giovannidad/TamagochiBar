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
        for st in 0...2 { icons.append(Sprite.creature(seed: 424242, stage: st)) }
        for i in 0..<5 { icons.append(Sprite.creature(seed: UInt64(1000 + i * 7919), stage: 2)) }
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
            let tpl = sp.templateImage(cell: 0.75 * scale)
            let white = NSImage(size: tpl.size, flipped: false) { r in
                tpl.draw(in: r)
                NSColor.white.set()
                r.fill(using: .sourceAtop)
                return true
            }
            let w = tpl.size.width, h = tpl.size.height
            white.draw(in: NSRect(x: CGFloat(i * cellW) + (CGFloat(cellW) - w) / 2, y: (CGFloat(height) - h) / 2, width: w, height: h))
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/menubar.png"))
    }

    // Linee evolutive: un esemplare per tipo (e uno cromatico), uovo + 3 stadi
    do {
        func seed(for type: CreatureType, shiny: Bool) -> UInt64 {
            var sd: UInt64 = 100
            while true {
                let c = Creature(seed: sd)
                if c.type == type && c.shiny == shiny { return sd }
                sd += 1
            }
        }
        var rowsList: [UInt64] = CreatureType.allCases.map { seed(for: $0, shiny: false) }
        rowsList.append(seed(for: .elettro, shiny: true))
        rowsList.append(seed(for: .fuoco, shiny: true))
        let cell: CGFloat = 4, cellW = Int(34 * cell), cellH = Int(32 * cell)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cellW * 4, pixelsHigh: cellH * rowsList.count,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        NSColor(white: 0.1, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: cellW * 4, height: cellH * rowsList.count).fill()
        for (ri, sd) in rowsList.enumerated() {
            let pal = Palette(seed: sd)
            let sprites = [Sprite.egg(seed: sd)] + (0...2).map { Sprite.creature(seed: sd, stage: $0) }
            for (ci, sp) in sprites.enumerated() {
                let img = sp.image(cell: cell, pad: 0, palette: pal)
                let x = CGFloat(ci * cellW) + (CGFloat(cellW) - img.size.width) / 2
                let y = CGFloat((rowsList.count - 1 - ri) * cellH) + CGFloat(cellH) - img.size.height - 8
                img.draw(in: NSRect(x: x, y: y, width: img.size.width, height: img.size.height))
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/evolutions.png"))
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
    for (variant, t) in [(1, 11), (2, 9), (3, 8)] {
        let v = scene(PetState(seed: seed, stage: .adult, fullness: 80, happiness: 85), frame: 9, x: 90)
        v.trigger(.play)
        v.playVariant = variant
        v.playDir = 1
        v.frameCount = 9 + t
        states.append(v)
    }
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
