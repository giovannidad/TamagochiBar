import Foundation

enum Stage: String, Codable { case egg, baby, child, adult, dead }
enum ActionResult { case ok, refused }
enum PetEvent { case hatched, evolved, pooped, gotSick, died }

/// Piccolo generatore deterministico: lo stesso seed produce sempre la stessa creatura.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }
    mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

struct PetState: Codable {
    var seed: UInt64
    var stage: Stage = .egg
    var eggSeconds = 0.0
    var ageSeconds = 0.0
    var fullness = 70.0      // 0...100 (sazietà)
    var happiness = 70.0     // 0...100
    var energy = 100.0       // 0...100
    var poops = 0
    var sleeping = false
    var sick = false
    var sickSeconds = 0.0
    var starvingSeconds = 0.0
    var poopTimer = 0.0
    var generation = 1
    var lastUpdate = Date()
    var hatchedAt: Date? = nil   // nascita (orologio reale), per il contatore dei giorni
    var diedAt: Date? = nil
}

final class Pet {
    // Tempi di gioco (secondi reali)
    static let hatchTime = 30.0
    static let babyToChild = 3600.0       // 1 ora
    static let childToAdult = 86400.0     // 1 giorno
    static let starveDeath = 1800.0       // 30 min a stomaco vuoto
    static let sickDeath = 1200.0         // 20 min malato senza cure

    /// Giorni di vita sull'orologio reale (24 ore ciascuno), contando il giorno della nascita come giorno 1.
    /// Da morto il contatore si ferma al giorno della morte.
    var days: Int {
        guard let born = state.hatchedAt else { return 1 }
        let end = state.diedAt ?? Date()
        return max(0, Int(end.timeIntervalSince(born) / 86400)) + 1
    }

    private(set) var state: PetState
    var onEvent: ((PetEvent) -> Void)?
    private let persist: Bool
    private var lastSave = Date.distantPast

    static let saveURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Tamagochi", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("state.json")
    }()

    init(state: PetState? = nil, persist: Bool = true) {
        self.persist = persist
        if let state {
            self.state = state
        } else if persist, let data = try? Data(contentsOf: Pet.saveURL),
                  let loaded = try? Pet.decoder.decode(PetState.self, from: data) {
            self.state = loaded
        } else {
            self.state = Pet.freshEgg(generation: 1)
        }
        // Salvataggi di versioni precedenti: ricostruisce la data di nascita dall'età.
        if alive && self.state.hatchedAt == nil {
            self.state.hatchedAt = self.state.lastUpdate.addingTimeInterval(-self.state.ageSeconds)
        }
        if persist { update() }
    }

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
    }()
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e
    }()

    static func freshEgg(generation: Int) -> PetState {
        PetState(seed: UInt64.random(in: 1...UInt64.max), generation: generation)
    }

    var stage: Stage { state.stage }
    var alive: Bool { state.stage == .baby || state.stage == .child || state.stage == .adult }

    func save() {
        guard persist else { return }
        lastSave = Date()
        if let data = try? Pet.encoder.encode(state) { try? data.write(to: Pet.saveURL, options: .atomic) }
    }

    // MARK: Simulazione

    func update(now: Date = Date()) {
        let delta = now.timeIntervalSince(state.lastUpdate)
        state.lastUpdate = now
        if delta > 0 {
            if delta > 30 {
                // L'app era chiusa (o il Mac spento): il pet "sonnecchia" a ritmo ridotto e non può morire.
                simulate(min(delta, 12 * 3600) / 6, offline: true)
            } else {
                simulate(delta, offline: false)
            }
        }
        if now.timeIntervalSince(lastSave) > 60 { save() }
    }

    /// Alla ripresa dopo una pausa del sistema: il tempo trascorso non conta, il pet era sospeso.
    func skipElapsedTime(to now: Date = Date()) {
        state.lastUpdate = now
    }

    private func simulate(_ seconds: Double, offline: Bool) {
        var left = seconds
        while left > 0 {
            let dt = min(left, 5)
            step(dt, offline: offline)
            left -= dt
        }
    }

    private func step(_ dt: Double, offline: Bool) {
        switch state.stage {
        case .dead: return
        case .egg:
            state.eggSeconds += dt
            if state.eggSeconds >= Pet.hatchTime {
                state.stage = .baby
                state.hatchedAt = Date()
                state.ageSeconds = 0
                onEvent?(.hatched)
            }
            return
        default: break
        }

        state.ageSeconds += dt
        if state.stage == .baby && state.ageSeconds >= Pet.babyToChild {
            state.stage = .child; onEvent?(.evolved)
        } else if state.stage == .child && state.ageSeconds >= Pet.childToAdult {
            state.stage = .adult; onEvent?(.evolved)
        }

        // Bisogni
        let sleepFactor = state.sleeping ? 0.5 : 1.0
        state.fullness = max(0, state.fullness - dt / 40 * sleepFactor)

        var drain = 1.0 / 50
        if state.poops > 0 { drain += Double(min(state.poops, 3)) / 100 }
        if state.fullness < 25 { drain += 1.0 / 60 }
        if state.sick { drain += 1.0 / 60 }
        if state.sleeping { drain *= 0.3 }
        state.happiness = max(0, state.happiness - dt * drain)

        if state.sleeping {
            state.energy = min(100, state.energy + dt / 6)
            if state.energy >= 100 { state.sleeping = false }
        } else {
            state.energy = max(0, state.energy - dt / 60)
            if state.energy <= 0 { state.sleeping = true }
        }

        // Cacca
        if !state.sleeping {
            state.poopTimer += dt
            if state.poopTimer >= 240 {
                state.poopTimer = 0
                if !offline && state.fullness > 20 && state.poops < 4 {
                    state.poops += 1
                    onEvent?(.pooped)
                }
            }
        }

        // Malattia
        if !offline && !state.sick {
            let perSecond = state.poops >= 2 ? 1.0 / 1500 : 1.0 / 12000
            if Double.random(in: 0..<1) < perSecond * dt {
                state.sick = true
                state.sickSeconds = 0
                onEvent?(.gotSick)
            }
        }
        if state.sick {
            state.sickSeconds += dt
            if offline { state.sickSeconds = min(state.sickSeconds, Pet.sickDeath - 60) }
            else if state.sickSeconds >= Pet.sickDeath { die(); return }
        }

        // Fame
        if state.fullness <= 0 {
            state.starvingSeconds += dt
            if offline { state.starvingSeconds = min(state.starvingSeconds, Pet.starveDeath - 60) }
            else if state.starvingSeconds >= Pet.starveDeath { die(); return }
        } else {
            state.starvingSeconds = 0
        }

    }

    private func die() {
        state.stage = .dead
        state.diedAt = Date()
        state.sleeping = false
        save()
        onEvent?(.died)
    }

    // MARK: Azioni (tutte attivate da un tocco)

    func feed() -> ActionResult {
        guard alive, !state.sleeping, state.fullness < 95 else { return .refused }
        state.fullness = min(100, state.fullness + 30)
        state.happiness = min(100, state.happiness + 3)
        save(); return .ok
    }

    func play() -> ActionResult {
        guard alive, !state.sleeping, !state.sick, state.fullness > 15, state.energy > 10 else { return .refused }
        state.happiness = min(100, state.happiness + 25)
        state.fullness = max(0, state.fullness - 8)
        state.energy = max(0, state.energy - 10)
        save(); return .ok
    }

    func clean() -> ActionResult {
        guard alive, state.poops > 0 else { return .refused }
        state.poops = 0
        state.happiness = min(100, state.happiness + 5)
        save(); return .ok
    }

    func toggleLight() -> ActionResult {
        guard alive else { return .refused }
        if state.sleeping {
            state.sleeping = false
        } else {
            guard state.energy < 90 else { return .refused }
            state.sleeping = true
        }
        save(); return .ok
    }

    func cure() -> ActionResult {
        guard alive, state.sick else { return .refused }
        state.sick = false
        state.sickSeconds = 0
        state.happiness = max(0, state.happiness - 5)
        save(); return .ok
    }

    func cuddle() -> ActionResult {
        guard alive, !state.sleeping else { return .refused }
        state.happiness = min(100, state.happiness + 5)
        state.energy = max(0, state.energy - 0.5)
        return .ok
    }

    func warmEgg() {
        guard state.stage == .egg else { return }
        state.eggSeconds += 4
    }

    func newEgg() -> ActionResult {
        guard state.stage == .dead else { return .refused }
        state = Pet.freshEgg(generation: state.generation + 1)
        save(); return .ok
    }
}
