// Status of each (mostly future) input modality, mirroring
// backend/lucidos/input_fusion. Keyboard is the only real source in V1;
// gaze, EMG, and silent speech drive the dummy dashboard panels only.

import Foundation

enum InputDeviceAvailability: String, Codable {
    case active          // real device, currently delivering events
    case stub            // dummy panel only (V1 for gaze/EMG/silent)
    case disconnected
}

struct InputDeviceState: Codable, Equatable {
    var name: String
    var availability: InputDeviceAvailability
    var detail: String

    static let keyboardDefault = InputDeviceState(
        name: "Keyboard", availability: .active, detail: "hotkeys armed"
    )
    static let gazeStub = InputDeviceState(
        name: "Gaze", availability: .stub, detail: "Stage 2 — XREAL Eye 6DoF"
    )
    static let emgStub = InputDeviceState(
        name: "EMG", availability: .stub, detail: "Stage 3 — wristband gestures"
    )
    static let silentSpeechStub = InputDeviceState(
        name: "Silent input", availability: .stub, detail: "Stage 4 — silent speech"
    )
}
