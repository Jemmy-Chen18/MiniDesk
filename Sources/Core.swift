import Cocoa
import CoreImage.CIFilterBuiltins
import IOKit.pwr_mgt
import Darwin

struct Pad: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var connected: Bool
    var display: UInt32?
}

struct ResultSet: Decodable {
    var devices: [Pad]?
    var error: String?
    var code: Int?
    var detail: String?
    static func read(_ data: Data?) -> Self {
        if let data, let reply = try? JSONDecoder().decode(Self.self, from: data),
           reply.devices != nil || reply.error != nil {
            guard let key = reply.error else { return reply }
            if key == "helper.error", let code = reply.code {
                return Self(error: String(format:tr(key), code, reply.detail ?? ""))
            }
            return Self(error: tr(key))
        }
        return Self(error: tr("helper.invalid"))
    }
    // A shortcut must never fall back to a different tablet.
    static func choose(_ pads: [Pad], saved: String) -> Pad? {
        if saved.isEmpty { return pads.count == 1 ? pads.first : nil }
        return pads.first { $0.id == saved }
    }
}

enum Host {
    static let macDownload = "https://tailscale.com/download/mac"
    static let iPadDownload = "https://apps.apple.com/app/id1470499037"
    static let screens = "https://apps.apple.com/app/id1663047912"
    static let tsApp = "/Applications/Tailscale.app"
    static let tsBinaries = [tsApp + "/Contents/MacOS/Tailscale", "/usr/local/bin/tailscale", "/opt/homebrew/bin/tailscale"]
    // Only fixed executables and arguments, no shell and no user-supplied paths.
    static func run(_ path: String, _ args: [String], timeout: Double = 6, cli: Bool = false) -> Data? {
        let proc = Process()
        let pipe = Pipe()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        proc.standardInput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        proc.standardOutput = pipe
        if cli {
            var env = ProcessInfo.processInfo.environment
            env["TAILSCALE_BE_CLI"] = "1"
            proc.environment = env
        }
        do { try proc.run() } catch { return nil }
        let watchdog = DispatchWorkItem { if proc.isRunning { proc.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        watchdog.cancel()
        guard proc.terminationReason == .exit && proc.terminationStatus == 0 else { return nil }
        return data
    }
    static func sidecar(_ verb: String = "list", id: String? = nil) -> ResultSet {
        guard let exe = Bundle.main.executableURL else { return ResultSet.read(nil) }
        let helper = exe.deletingLastPathComponent().appendingPathComponent("Sidecar").path
        return ResultSet.read(run(helper, [verb] + (id.map {[$0]} ?? []), timeout: id == nil ? 7 : 35))
    }
    static func usbPad() -> Bool {
        guard let d = run("/usr/sbin/ioreg", ["-p","IOUSB","-w","0"], timeout: 3) else { return false }
        return String(decoding:d,as:UTF8.self).contains("iPad@")
    }
    static func energy() -> Bool? {
        guard let data = run("/usr/bin/pmset", ["-g","custom"]) else { return nil }
        return parseSleep(String(decoding:data,as:UTF8.self))
    }
    static func parseSleep(_ text: String) -> Bool? {
        var ac = false
        for line in text.split(separator:"\n") {
            if line.hasSuffix(":") { ac = line.contains("AC Power"); continue }
            let pair = line.split(whereSeparator: { $0.isWhitespace })
            if ac, pair.count == 2, pair[0] == "sleep", let minutes = Int(pair[1]) { return minutes == 0 }
        }
        return nil
    }

    enum Service: String { case ready = "service.ready", closed = "service.closed", unknown = "service.unknown" }
    // Read just the greeting from this Mac. No authentication attempts or remote probes.
    static func sharing() -> Service {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return .unknown }
        defer { close(fd) }
        var limit = timeval(tv_sec: 2, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = UInt16(5900).bigEndian
        let status = withUnsafePointer(to: &address) { base in
            base.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd,$0,socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard status == 0 else { return errno == ECONNREFUSED ? .closed : .unknown }
        var buf = [UInt8](repeating: 0, count: 4)
        let n = recv(fd, &buf, 4, MSG_WAITALL)
        return n == 4 && buf == Array("RFB ".utf8) ? .ready : .unknown
    }

    struct Tunnel: Equatable {
        var installed: Bool
        var ip: String?
        var message: String
        var ready: Bool { ip != nil }
        static func valid(_ ip: String) -> Bool {
            let parts = ip.split(separator:".", omittingEmptySubsequences:false)
            guard parts.count == 4, parts.allSatisfy({ UInt8($0).map(String.init) == String($0) }),
                  parts[0] == "100", let second = UInt8(parts[1]) else { return false }
            return (64...127).contains(second)
        }
        static func parse(_ data: Data?) -> Self {
            guard let data, let obj = try? JSONSerialization.jsonObject(with: data) as? [String:Any],
                  let state = obj["BackendState"] as? String else {
                return Tunnel(installed:true, message:tr("tunnel.signIn"))
            }
            let me = obj["Self"] as? [String:Any]
            let addresses = (obj["TailscaleIPs"] as? [String]) ?? (me?["TailscaleIPs"] as? [String]) ?? []
            guard state == "Running", me?["Online"] as? Bool == true else {
                return Tunnel(installed:true, message:tr("tunnel.offline"))
            }
            guard let ip = addresses.first(where:valid) else { return Tunnel(installed:true, message:tr("tunnel.manual")) }
            return Tunnel(installed:true, ip:ip, message:ip)
        }
        static func check() -> Self {
            guard let path = Host.tsBinaries.first(where: { FileManager.default.isExecutableFile(atPath:$0) }) else {
                return Tunnel(installed:false, message:tr("tunnel.missing"))
            }
            return parse(Host.run(path,["status","--json","--peers=false"],timeout:5,cli:true))
        }
    }
    static func connection(ip: String?, service: Service, user: String) -> String? {
        guard let ip, Tunnel.valid(ip), service == .ready, !user.isEmpty else { return nil }
        let plain = CharacterSet(charactersIn:"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        guard let encoded = user.addingPercentEncoding(withAllowedCharacters:plain) else { return nil }
        return "vnc://\(encoded)@\(ip):5900"
    }
    static func qr(_ text: String) -> CGImage? {
        let gen = CIFilter.qrCodeGenerator()
        gen.message = Data(text.utf8)
        gen.correctionLevel = "M"
        guard let code = gen.outputImage else { return nil }
        let image = code.transformed(by:CGAffineTransform(scaleX:8,y:8))
        return CIContext(options:[.useSoftwareRenderer:true]).createCGImage(image, from:image.extent)
    }
}

struct Monitor {
    let id: CGDirectDisplayID
    let name: String
    static func online() -> Set<UInt32> {
        var count:UInt32 = 0
        var ids = [CGDirectDisplayID](repeating:0, count:32)
        guard CGGetOnlineDisplayList(32,&ids,&count) == .success else { return [] }
        return Set(ids.prefix(Int(count))).subtracting([0])
    }
    static func identify(pad: Pad, ids: Set<UInt32>, names: [Monitor], before: Set<UInt32>?) -> UInt32? {
        guard pad.connected else { return nil }
        if let id = pad.display, ids.contains(id) { return id }
        let matches = names.filter { ids.contains($0.id) && $0.name == pad.name }
        if matches.count == 1 { return matches[0].id }
        // Only infer a new display during our own single-screen connection.
        if let before, before.count == 1, ids.count == 2, before.isSubset(of: ids) {
            return ids.subtracting(before).first
        }
        return nil
    }
    @MainActor static func arrange(_ pad: Pad, mirror: Bool, before: Set<UInt32>? = nil) -> String {
        let ids = online()
        let names = NSScreen.screens.compactMap { screen -> Monitor? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {return nil}
            return Monitor(id:number.uint32Value,name:screen.localizedName)
        }
        guard ids.count == 2, let tablet = identify(pad:pad,ids:ids,names:names,before:before),
              let other = ids.first(where: {$0 != tablet}) else {
            return tr("mode.manual")
        }
        if let before, before.count != 1 || !before.contains(other) {
            return tr("mode.unchanged")
        }
        let isMirror = CGDisplayIsInMirrorSet(tablet) != 0
        if isMirror == mirror { return mirror ? tr("mode.mirrored") : tr("mode.extended") }
        let source:UInt32 = mirror ? other : kCGNullDirectDisplay
        let target = !mirror && CGDisplayMirrorsDisplay(other) == tablet ? other : tablet
        var cfg: CGDisplayConfigRef?
        let error = tr("mode.failed")
        guard CGBeginDisplayConfiguration(&cfg) == .success else {return error}
        guard CGConfigureDisplayMirrorOfDisplay(cfg, target, source) == .success else {
            CGCancelDisplayConfiguration(cfg); return error
        }
        guard CGCompleteDisplayConfiguration(cfg,.forSession) == .success else {return error}
        return mirror ? tr("mode.sentMirror") : tr("mode.sentExtend")
    }
}

final class StayAwake {
    private var token: IOPMAssertionID?
    func stop() {
        if let token { IOPMAssertionRelease(token) }
        token = nil
    }
    func start(hours: Int) -> Bool {
        stop()
        var newID = IOPMAssertionID()
        let result = IOPMAssertionCreateWithDescription("PreventUserIdleSystemSleep" as CFString,
            tr("power.reason") as CFString, nil, nil, nil, Double(hours*3600),
            "TimeoutActionRelease" as CFString, &newID)
        if result == kIOReturnSuccess { token = newID; return true }
        return false
    }
    deinit { stop() }
}
