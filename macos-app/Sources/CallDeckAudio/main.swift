import CoreAudio
import Foundation

struct MicStatus: Codable {
    var muted: Bool
    var method: String
    var available: Bool
}

enum AudioError: Error {
    case noDevice
}

func defaultInputDevice() throws -> AudioDeviceID {
    var device = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultInputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    let status = AudioObjectGetPropertyData(
        AudioObjectID(kAudioObjectSystemObject),
        &address,
        0,
        nil,
        &size,
        &device
    )
    if status != noErr || device == 0 {
        throw AudioError.noDevice
    }
    return device
}

func muteAddress() -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeInput,
        mElement: kAudioObjectPropertyElementMain
    )
}

func volumeAddress() -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyVolumeScalar,
        mScope: kAudioDevicePropertyScopeInput,
        mElement: kAudioObjectPropertyElementMain
    )
}

func supportsMute(_ device: AudioDeviceID) -> Bool {
    var address = muteAddress()
    return AudioObjectHasProperty(device, &address)
}

func readMute(_ device: AudioDeviceID) -> Bool? {
    guard supportsMute(device) else { return nil }
    var address = muteAddress()
    var muted: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted)
    return status == noErr ? muted != 0 : nil
}

func writeMute(_ device: AudioDeviceID, muted: Bool) -> Bool {
    guard supportsMute(device) else { return false }
    var address = muteAddress()
    var settable: DarwinBoolean = false
    guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else {
        return false
    }
    var value: UInt32 = muted ? 1 : 0
    let size = UInt32(MemoryLayout<UInt32>.size)
    return AudioObjectSetPropertyData(device, &address, 0, nil, size, &value) == noErr
}

func readVolume(_ device: AudioDeviceID) -> Float? {
    var address = volumeAddress()
    guard AudioObjectHasProperty(device, &address) else { return nil }
    var volume: Float32 = 0
    var size = UInt32(MemoryLayout<Float32>.size)
    let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume)
    return status == noErr ? volume : nil
}

func writeVolume(_ device: AudioDeviceID, volume: Float32) -> Bool {
    var address = volumeAddress()
    guard AudioObjectHasProperty(device, &address) else { return false }
    var value = volume
    let size = UInt32(MemoryLayout<Float32>.size)
    return AudioObjectSetPropertyData(device, &address, 0, nil, size, &value) == noErr
}

func supportDir() -> URL {
    let base = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/CallDeck", isDirectory: true)
    try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    return base
}

func savedVolumeURL() -> URL {
    supportDir().appendingPathComponent("saved-input-volume.txt")
}

func saveVolume(_ volume: Float32) {
    try? String(volume).write(to: savedVolumeURL(), atomically: true, encoding: .utf8)
}

func loadSavedVolume() -> Float32? {
    guard let raw = try? String(contentsOf: savedVolumeURL(), encoding: .utf8) else { return nil }
    return Float32(raw.trimmingCharacters(in: .whitespacesAndNewlines))
}

func currentStatus() throws -> MicStatus {
    let device = try defaultInputDevice()
    if let muted = readMute(device) {
        return MicStatus(muted: muted, method: "mute", available: true)
    }
    if let volume = readVolume(device) {
        return MicStatus(muted: volume <= 0.0001, method: "volume", available: true)
    }
    return MicStatus(muted: false, method: "unavailable", available: false)
}

func applyMute(_ muted: Bool) throws -> MicStatus {
    let device = try defaultInputDevice()
    if writeMute(device, muted: muted) {
        return try currentStatus()
    }
    if muted {
        if let volume = readVolume(device), volume > 0.0001 {
            saveVolume(volume)
        }
        _ = writeVolume(device, volume: 0)
        return MicStatus(muted: true, method: "volume", available: true)
    }
    let restore = loadSavedVolume() ?? 0.75
    _ = writeVolume(device, volume: restore)
    return MicStatus(muted: false, method: "volume", available: true)
}

func printJSON(_ status: MicStatus) {
    let encoder = JSONEncoder()
    if let data = try? encoder.encode(status), let text = String(data: data, encoding: .utf8) {
        print(text)
    }
}

let command = CommandLine.arguments.dropFirst().first ?? "status"

do {
    switch command {
    case "status":
        printJSON(try currentStatus())
    case "mute":
        printJSON(try applyMute(true))
    case "unmute":
        printJSON(try applyMute(false))
    case "toggle":
        let status = try currentStatus()
        printJSON(try applyMute(!status.muted))
    default:
        fputs("usage: CallDeckAudio status|mute|unmute|toggle\n", stderr)
        exit(2)
    }
} catch {
    printJSON(MicStatus(muted: false, method: "unavailable", available: false))
    exit(1)
}
