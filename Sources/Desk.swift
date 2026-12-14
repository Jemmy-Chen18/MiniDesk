import SwiftUI
import Carbon.HIToolbox
import ServiceManagement

@MainActor
final class Desk: ObservableObject {
    @Published private(set) var language = Language.current
    func switchLanguage() {
        let next: Language = language == .english ? .chinese : .english
        UserDefaults.standard.set(next.rawValue, forKey: Language.preference)
        language = next
        notice = ""
        remoteNotice = ""
        NotificationCenter.default.post(name:.languageChanged,object:nil)
        if page == 1 { remote() }
    }
    @Published var page = 0
    @Published var confirmQuit = false
    @Published var confirmDisconnect = false
    @Published var pads: [Pad] = []
    @Published var selected = ""
    @Published var usb = false
    @Published var busy = false
    @Published var notice = ""
    @Published var hotkey = false
    @Published var mirror = UserDefaults.standard.object(forKey:"Mirror") as? Bool ?? true {
        didSet { UserDefaults.standard.set(mirror,forKey:"Mirror") }
    }
    @Published var login = SMAppService.mainApp.status == .enabled
    @Published var auto = UserDefaults.standard.bool(forKey:"Auto") {
        didSet { UserDefaults.standard.set(auto,forKey:"Auto") }
    }
    @Published var checking = false
    @Published var tunnel = Host.Tunnel(installed:false,message:tr("remote.wait"))
    @Published var service: Host.Service = .unknown
    @Published var noSleep: Bool?
    @Published var until: Date?
    @Published var hours = 8
    @Published var remoteNotice = ""
    @Published var qrTab = 0
    @Published var saved = UserDefaults.standard.string(forKey:"DeviceID") ?? ""
    let awake = StayAwake()
    private var pendingKey = false
    private var inTransition = false
    private var showingIssue = false
    private var startupUntil: Date?
    private var timeout: Timer?
    var current: Pad? { pads.first { $0.id == selected } }
    var link: String? { Host.connection(ip:tunnel.ip,service:service,user:NSUserName()) }
    var launchMessage: String {
        if let until { return tr("power.until") + until.formatted(.dateTime.month().day().hour().minute().locale(Locale(identifier:language.rawValue))) }
        return noSleep == true ? tr("power.on") : (noSleep == false ? tr("power.off") : tr("power.unknown"))
    }
    func update(_ reply: ResultSet) {
        pads = reply.devices ?? []
        if current == nil {
            selected = ResultSet.choose(pads,saved:saved)?.id ?? pads.first(where:{$0.connected})?.id ?? ""
        }
        if let msg = reply.error { notice = msg }
    }
    func begin() {
        if auto && !saved.isEmpty { startupUntil = Date().addingTimeInterval(60) }
        refresh()
    }
    func revisitLocalPage() {
        if showingIssue { showingIssue = false; return }
        if !busy { refresh() }
    }
    private func reportIssue() {
        if page != 0 { showingIssue = true; page = 0 }
        NotificationCenter.default.post(name:.showDesk,object:nil)
    }
    func refresh(shortcut: Bool = false) {
        if busy { if shortcut && !inTransition { pendingKey = true }; return }
        busy = true
        if shortcut { startupUntil = nil }
        notice = ""
        Task {
            let pair = await Task.detached { (Host.sidecar(), Host.usbPad()) }.value
            usb = pair.1
            update(pair.0)
            busy = false
            let direct = shortcut || pendingKey
            pendingKey = false
            if direct || (auto && (startupUntil ?? .distantPast) > Date()) {
                if let pad = ResultSet.choose(pads, saved:saved) {
                    startupUntil = nil
                    selected = pad.id
                    if pad.connected { remember(pad); notice = tr("connect.already"); return }
                    change(pad, connect:true, viaKey:direct)
                } else if direct {
                    if notice.isEmpty {
                        notice = saved.isEmpty ? tr("connect.select") : tr("connect.notFound")
                    }
                    reportIssue()
                } else if auto && pair.0.error == nil {
                    try? await Task.sleep(for:.seconds(4))
                    if auto && startupUntil != nil { refresh() }
                }
            }
        }
    }
    func remember(_ p: Pad) {
        saved = p.id
        UserDefaults.standard.set(saved,forKey:"DeviceID")
    }
    func forget() {
        startupUntil = nil
        saved = ""
        auto = false
        UserDefaults.standard.removeObject(forKey:"DeviceID")
        notice = tr("connect.forgot")
    }
    func change(_ p: Pad, connect: Bool, viaKey: Bool = false) {
        guard !busy else { return }
        startupUntil = nil
        inTransition = true
        busy = true
        let old = Monitor.online()
        let desired = mirror
        notice = connect ? tr("connect.start") : tr("connect.stop")
        Task {
            defer { busy = false; inTransition = false }
            let reply = await Task.detached { Host.sidecar(connect ? "connect" : "disconnect",id:p.id) }.value
            if let err = reply.error { notice = err; if viaKey { reportIssue() }; return }
            for _ in 0..<4 {
                try? await Task.sleep(for:.milliseconds(850))
                let check = await Task.detached { Host.sidecar() }.value
                update(check)
                if let issue = check.error { notice = issue; if viaKey { reportIssue() }; return }
                let pad = pads.first { $0.id == p.id }
                if connect, let pad, pad.connected {
                    selected = p.id
                    remember(pad)
                    try? await Task.sleep(for:.milliseconds(700))
                    notice = Monitor.arrange(pad, mirror:desired, before:old)
                    return
                }
                if !connect && pad?.connected != true { notice = tr("connect.ended"); return }
            }
            notice = tr("connect.unknown")
            if viaKey { reportIssue() }
        }
    }
    func loginItem(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            login = SMAppService.mainApp.status == .enabled
            notice = login == on ? tr("login.updated") : tr("login.approve")
            if !login && on { SMAppService.openSystemSettingsLoginItems() }
        } catch { notice = tr("login.failed") }
    }
    func remote() {
        guard !checking else {return}
        checking = true
        remoteNotice = ""
        login = SMAppService.mainApp.status == .enabled
        Task {
            let info = await Task.detached { (Host.Tunnel.check(), Host.sharing(), Host.energy()) }.value
            tunnel = info.0; service = info.1; noSleep = info.2
            qrTab = link != nil ? 2 : (tunnel.ready ? 1 : 0)
            checking = false
        }
    }
    func hold() {
        timeout?.invalidate()
        remoteNotice = ""
        if until != nil { awake.stop(); until = nil; return }
        guard awake.start(hours:hours) else { remoteNotice = tr("power.failed"); return }
        until = Date().addingTimeInterval(Double(hours * 3600))
        timeout = Timer.scheduledTimer(withTimeInterval:Double(hours*3600),repeats:false) { [weak self] _ in
            Task { @MainActor in self?.awake.stop(); self?.until = nil }
        }
    }
    func copy() {
        guard let link else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link,forType:.string)
        remoteNotice = tr("link.copied")
    }
    func url(_ text:String) {
        if let link = URL(string:text) { NSWorkspace.shared.open(link) }
    }
    func settings(_ name:String) { url("x-apple.systempreferences:com.apple." + name + "-Settings.extension") }
    func tailscale() {
        if FileManager.default.fileExists(atPath:Host.tsApp) {
            NSWorkspace.shared.open(URL(fileURLWithPath:Host.tsApp))
        } else { url(Host.macDownload) }
    }
}

extension Notification.Name {
    static let languageChanged = Notification.Name("MiniDesk.LanguageChanged")
    static let showDesk = Notification.Name("MiniDesk.Show")
    static let shortcut = Notification.Name("MiniDesk.Connect")
}

@main @MainActor
final class MiniDesk: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var desk: Desk!
    private var item: NSStatusItem!
    private var panel: NSWindow!
    private var shortcutRef: EventHotKeyRef?
    static func main() {
        let app = NSApplication.shared
        let delegate = MiniDesk()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        desk = Desk()
        panel = NSWindow(contentRect:NSRect(x:0,y:0,width:648,height:532),
            styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.title = "MiniDesk"
        panel.contentView = NSHostingView(rootView:Home(d:desk))
        panel.center()
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        if let b = item.button {
            b.image = NSImage(systemSymbolName:"ipad.landscape",accessibilityDescription:"MiniDesk")
            b.toolTip = tr("menu.hint")
            b.target = self; b.action = #selector(show)
        }
        var eventType = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        let ok = InstallEventHandler(GetApplicationEventTarget(), { _,event,_ in
            guard let event else {return OSStatus(eventNotHandledErr)}
            var key = EventHotKeyID()
            guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,
                    MemoryLayout<EventHotKeyID>.size,nil,&key) == noErr, key.signature == 0x4D44534B, key.id == 1 else { return OSStatus(eventNotHandledErr) }
            NotificationCenter.default.post(name:.shortcut,object:nil)
            return noErr
        },1,&eventType,nil,nil)
        let id = EventHotKeyID(signature:0x4D44534B,id:1)
        desk.hotkey = ok == noErr && RegisterEventHotKey(UInt32(kVK_ANSI_I),UInt32(controlKey|optionKey|cmdKey),id,
            GetApplicationEventTarget(),0,&shortcutRef) == noErr
        NotificationCenter.default.addObserver(self,selector:#selector(presentIssue),name:.showDesk,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(connect),name:.shortcut,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(updateHint),name:.languageChanged,object:nil)
        desk.begin()
        show()
    }
    @objc private func updateHint() { item.button?.toolTip = tr("menu.hint") }
    @objc private func connect() { desk.refresh(shortcut:true) }
    @objc private func presentIssue() {
        if !panel.isVisible { panel.center() }
        if panel.isMiniaturized {panel.deminiaturize(nil)}
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    @objc private func show() {
        presentIssue()
        if desk.page == 1 {desk.remote()} else if !desk.busy {desk.refresh()}
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool { show(); return true }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {false}
    func applicationWillTerminate(_ notification: Notification) {
        if let shortcutRef { UnregisterEventHotKey(shortcutRef) }
        desk.awake.stop()
    }
}
