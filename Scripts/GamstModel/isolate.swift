// Offline pass through Apple's AUSoundIsolation (Voice Isolation): the voice
// kept, wind, traffic and music taken out. Usage: isolate in.wav out.wav
import AVFoundation
import AudioToolbox

let args = CommandLine.arguments
let input = URL(fileURLWithPath: args[1]), output = URL(fileURLWithPath: args[2])
let file = try AVAudioFile(forReading: input)
let format = file.processingFormat
let engine = AVAudioEngine()
let player = AVAudioPlayerNode()
let desc = AudioComponentDescription(
    componentType: kAudioUnitType_Effect, componentSubType: 0x766f_6973,  // 'vois'
    componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
let isolation = AVAudioUnitEffect(audioComponentDescription: desc)
engine.attach(player)
engine.attach(isolation)
engine.connect(player, to: isolation, format: format)
engine.connect(isolation, to: engine.mainMixerNode, format: format)
try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 1024)
if let tree = isolation.auAudioUnit.parameterTree {
    for p in tree.allParameters { print("param", p.identifier, p.displayName, p.value, p.minValue, p.maxValue) }
}
try engine.start()
player.scheduleFile(file, at: nil)
player.play()
let out = try AVAudioFile(forWriting: output, settings: engine.manualRenderingFormat.settings)
let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 1024)!
let total = file.length + AVAudioFramePosition(format.sampleRate * 0.5)
while engine.manualRenderingSampleTime < total {
    let frames = AVAudioFrameCount(min(1024, total - engine.manualRenderingSampleTime))
    let status = try engine.renderOffline(frames, to: buffer)
    switch status {
    case .success: try out.write(from: buffer)
    case .insufficientDataFromInputNode, .cannotDoInCurrentContext: continue
    case .error: fatalError("render error")
    @unknown default: fatalError("unknown")
    }
}
print("latency", isolation.auAudioUnit.latency, "frames", engine.manualRenderingSampleTime)
