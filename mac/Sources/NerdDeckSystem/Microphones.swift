import CoreAudio
import Foundation
import os

private let logger = Logger(subsystem: "io.github.krcalcn.nerddeck", category: "microphones")

protocol InputDevice {
    var id: String { get }
    /// False for virtual inputs such as eqMac, whose sound comes from somewhere else.
    var isReal: Bool { get }
    var isSelected: Bool { get }
    var isInUse: Bool { get }
    func readMute() -> Bool?
    func readVolume() -> Float?
    func write(mute: Bool) -> Bool
    func write(volume: Float) -> Bool
}

/// Mutes every microphone together, and knows whether anyone can hear the user.
@MainActor
public final class Microphones {
    public private(set) var isMuted = false {
        didSet {
            if isMuted != oldValue { onChange?(isMuted) }
        }
    }
    public var onChange: ((Bool) -> Void)?

    private static let usableVolume: Float = 0.75

    private let devices: () -> [any InputDevice]
    private let saved: UserDefaults
    private var selected: Reading?
    private var looksUnmuted = false

    public convenience init() {
        self.init(devices: SystemInput.all, saved: .standard)
    }

    init(devices: @escaping () -> [any InputDevice], saved: UserDefaults) {
        self.devices = devices
        self.saved = saved
        refresh()
    }

    /// Notices changes made elsewhere, such as with the keyboard's mute key.
    public func refresh() {
        let mics = devices()
        if let now = mics.first(where: \.isSelected).map(Reading.init), let before = selected, now.id == before.id {
            // A mic that is going away can stop answering or answer wrongly for a moment.
            // Taking that for an unmute would turn on the mic that replaces it.
            guard now.isComplete(comparedTo: before) else {
                isMuted = Self.areMuted(mics)
                return
            }
            if now.isSilent != before.isSilent {
                if !now.isSilent && !looksUnmuted {
                    looksUnmuted = true
                    isMuted = Self.areMuted(mics)
                    return
                }
                logger.notice("\(now.isSilent ? "Muted" : "Unmuted", privacy: .public) outside NerdDeck")
                silence(now.isSilent, mics.filter { !$0.isSelected })
            }
        }
        note(mics)
    }

    public func toggle() throws {
        let mics = devices()
        guard !mics.isEmpty else { throw ActionFailure(message: "There is no microphone.") }
        let mute = !Self.areMuted(mics)
        logger.notice("\(mute ? "Muting" : "Unmuting", privacy: .public) from the board")
        silence(mute, mics)
        // Otherwise some mics would stay muted with no warning, and the next tap would only try to mute again.
        if mute && !Self.areMuted(mics) { silence(false, mics) }
        note(mics)
        if isMuted != mute {
            throw ActionFailure(message: mute ? "This microphone cannot be muted." : "The microphone did not turn back on.")
        }
    }

    private func note(_ mics: [any InputDevice]) {
        selected = mics.first(where: \.isSelected).map(Reading.init)
        looksUnmuted = false
        isMuted = Self.areMuted(mics)
    }

    /// True only if no real microphone that could be heard is live.
    private static func areMuted(_ mics: [any InputDevice]) -> Bool {
        let real = mics.filter(\.isReal)
        // A virtual input could carry any of the real ones.
        let behindVirtual = !real.contains(where: \.isSelected)
        let heard = behindVirtual ? real : real.filter { $0.isSelected || $0.isInUse }
        return !heard.isEmpty && heard.allSatisfy(\.isSilent)
    }

    private func silence(_ mute: Bool, _ mics: [any InputDevice]) {
        for mic in mics where mic.isReal && mic.isSilent != mute {
            let key = "volumeBeforeMute.\(mic.id)"
            if mute {
                if mic.readMute() != nil {
                    _ = mic.write(mute: true)
                } else if let volume = mic.readVolume() {
                    saved.set(volume, forKey: key)
                    _ = mic.write(volume: 0)
                }
            } else {
                if mic.readMute() == true { _ = mic.write(mute: false) }
                if mic.readVolume() == 0 {
                    let earlier = saved.float(forKey: key)
                    _ = mic.write(volume: earlier > 0 ? earlier : Self.usableVolume)
                }
            }
        }
    }
}

/// What a mic's controls said, with nil for one it does not have or that did not answer.
private struct Reading {
    var id: String
    var mute: Bool?
    var volume: Float?

    var isSilent: Bool { mute == true || volume == 0 }

    init(_ mic: any InputDevice) {
        (id, mute, volume) = (mic.id, mic.readMute(), mic.readVolume())
    }

    func isComplete(comparedTo earlier: Reading) -> Bool {
        (mute != nil || earlier.mute == nil) && (volume != nil || earlier.volume == nil)
    }
}

private extension InputDevice {
    var isSilent: Bool { readMute() == true || readVolume() == 0 }
}

private struct SystemInput: InputDevice {
    let device: AudioObjectID
    let id: String
    let isReal: Bool
    let isSelected: Bool

    var isInUse: Bool {
        Self.number(device, kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal) == 1
    }

    static func all() -> [any InputDevice] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return [] }
        var devices = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &devices) == noErr else { return [] }
        let selected = number(system, kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal)
        return devices.prefix(Int(size) / MemoryLayout<AudioObjectID>.size).filter(hasInput).map { device in
            let kind = number(device, kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal)
            return SystemInput(
                device: device, id: uid(device) ?? "unknown",
                isReal: kind != kAudioDeviceTransportTypeVirtual && kind != kAudioDeviceTransportTypeAggregate,
                isSelected: device == selected
            )
        }
    }

    func readMute() -> Bool? {
        guard canSet(kAudioDevicePropertyMute) else { return nil }
        return Self.number(device, kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput).map { $0 != 0 }
    }

    func readVolume() -> Float? {
        guard canSet(kAudioDevicePropertyVolumeScalar) else { return nil }
        return Self.number(device, kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeInput)
            .map(Float.init(bitPattern:))
    }

    func write(mute: Bool) -> Bool {
        write(kAudioDevicePropertyMute, mute ? 1 : 0)
    }

    func write(volume: Float) -> Bool {
        write(kAudioDevicePropertyVolumeScalar, volume.bitPattern)
    }

    private func canSet(_ selector: AudioObjectPropertySelector) -> Bool {
        var place = Self.address(selector, kAudioObjectPropertyScopeInput)
        var settable: DarwinBoolean = false
        return AudioObjectHasProperty(device, &place)
            && AudioObjectIsPropertySettable(device, &place, &settable) == noErr
            && settable.boolValue
    }

    /// Every value used here is four bytes, including volumes.
    private func write(_ selector: AudioObjectPropertySelector, _ value: UInt32) -> Bool {
        var place = Self.address(selector, kAudioObjectPropertyScopeInput), value = value
        return AudioObjectSetPropertyData(device, &place, 0, nil, 4, &value) == noErr
    }

    private static func address(
        _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func number(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope
    ) -> UInt32? {
        var place = address(selector, scope), value: UInt32 = 0, size: UInt32 = 4
        guard AudioObjectGetPropertyData(object, &place, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func hasInput(_ device: AudioObjectID) -> Bool {
        var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput), size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &size) == noErr && size > 0
    }

    private static func uid(_ device: AudioObjectID) -> String? {
        var place = address(kAudioDevicePropertyDeviceUID, kAudioObjectPropertyScopeGlobal)
        var text = "" as CFString, size = UInt32(MemoryLayout<CFString>.size)
        let status = withUnsafeMutablePointer(to: &text) { AudioObjectGetPropertyData(device, &place, 0, nil, &size, $0) }
        return status == noErr ? text as String : nil
    }
}
