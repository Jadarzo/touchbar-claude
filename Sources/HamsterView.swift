import AppKit
import Darwin

/// A hamster in a wheel at the left of the bar, drawn by `HamsterScene`. It runs faster the busier
/// the CPU is, naps when the Mac is idle and jumps when tapped. `step()` is driven by the app's
/// frame timer, so the hamster pauses whenever the bar's own animation does.
final class HamsterView: NSView {
    private var state = HamsterState()
    private let cpu = HamsterCPULoad()
    private var targetLoad: CGFloat = 0
    private var lastFrame = CACurrentMediaTime()
    private var lastSample: CFTimeInterval = 0
    private var jumpStart: CFTimeInterval?
    private var pokedUntil: CFTimeInterval = 0
    private var frameCount = 0

    init() {
        super.init(frame: NSRect(origin: .zero, size: HamsterScene.size))
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: HamsterScene.size.width),
            heightAnchor.constraint(equalToConstant: HamsterScene.size.height),
        ])
        let tap = NSClickGestureRecognizer(target: self, action: #selector(poke))
        tap.allowedTouchTypes = .direct
        addGestureRecognizer(tap)
        _ = cpu.sample()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: NSSize { HamsterScene.size }
    override func draw(_ dirtyRect: NSRect) { HamsterScene.draw(state, in: bounds) }

    func step() {
        let now = CACurrentMediaTime()
        if now - lastSample >= 1 {
            lastSample = now
            targetLoad = CGFloat(cpu.sample())
        }
        let dt = CGFloat(min(now - lastFrame, 0.2))
        lastFrame = now

        var s = state
        s.time += dt
        s.load += (targetLoad - s.load) * min(1, dt * 2.5)

        let poked = now < pokedUntil
        // Hysteresis so it doesn't flicker between napping and running around ~10 %.
        if s.asleep, s.load > 0.18 || poked { s.asleep = false }
        if !s.asleep, s.load < 0.10, !poked { s.asleep = true }

        if !s.asleep {
            let pace = max(s.load, poked ? 0.35 : 0)
            s.wheelAngle -= dt * (2.0 + 16 * pace)
            s.legPhase += dt * (9 + 30 * pace)
        }

        if let start = jumpStart {
            let progress = CGFloat((now - start) / 0.55)
            if progress >= 1 { s.jump = 0; jumpStart = nil } else { s.jump = progress }
        }

        state = s
        // Asleep, only the breathing and the Zz move: a third of the frames is plenty.
        frameCount += 1
        if !s.asleep || s.jump > 0 || frameCount % 3 == 0 { needsDisplay = true }
    }

    @objc private func poke() {
        jumpStart = CACurrentMediaTime()
        pokedUntil = CACurrentMediaTime() + 4
    }
}

/// Whole-machine CPU busy fraction (0...1) between two calls.
final class HamsterCPULoad {
    private var prevBusy = 0.0
    private var prevTotal = 0.0

    func sample() -> Double {
        var cpuCount = natural_t(0)
        var infoCount = mach_msg_type_number_t(0)
        var info: processor_info_array_t?
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return 0 }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }

        var busy = 0.0
        var total = 0.0
        for cpu in 0..<Int(cpuCount) {
            let base = cpu * Int(CPU_STATE_MAX)
            let user = Double(info[base + Int(CPU_STATE_USER)])
            let system = Double(info[base + Int(CPU_STATE_SYSTEM)])
            let nice = Double(info[base + Int(CPU_STATE_NICE)])
            let idle = Double(info[base + Int(CPU_STATE_IDLE)])
            busy += user + system + nice
            total += user + system + nice + idle
        }
        defer { prevBusy = busy; prevTotal = total }
        let deltaTotal = total - prevTotal
        guard prevTotal > 0, deltaTotal > 0 else { return 0 }
        return min(1, max(0, (busy - prevBusy) / deltaTotal))
    }
}
