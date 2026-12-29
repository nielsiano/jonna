#if os(macOS)
import AppKit
#else
import AudioToolbox
#endif

enum Cue {
    case countdown, stepStart, lap

    /// Set by the debug snapshot renderer, which fast-forwards rides and would otherwise beep non-stop.
    static var muted = false

    func play() {
        guard !Cue.muted else { return }
        #if os(macOS)
        let name: NSSound.Name = switch self {
        case .countdown: "Tink"
        case .stepStart: "Glass"
        case .lap: "Pop"
        }
        // Copy so overlapping cues don't cut each other off.
        (NSSound(named: name)?.copy() as? NSSound)?.play()
        #else
        let id: SystemSoundID = switch self {
        case .countdown: 1103
        case .stepStart: 1057
        case .lap: 1104
        }
        AudioServicesPlaySystemSound(id)
        #endif
    }
}
