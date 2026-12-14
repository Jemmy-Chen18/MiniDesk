import SwiftUI

private let sea = Color(red:0.03,green:0.46,blue:0.49)
private let sky = Color(red:0.13,green:0.35,blue:0.67)

private struct Card<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment:.leading,spacing:12,content:content)
            .padding(16).frame(maxWidth:.infinity,alignment:.leading)
            .background(.background,in:RoundedRectangle(cornerRadius:15))
            .overlay(RoundedRectangle(cornerRadius:15).stroke(.primary.opacity(0.09)))
    }
}

private struct Status: View {
    let live: Bool
    let text: String
    var body: some View {
        HStack(spacing:6) {
            Circle().fill(live ? .green : .secondary.opacity(0.5)).frame(width:7,height:7)
            Text(text).lineLimit(1).font(.system(size:12,weight:.medium)).foregroundStyle(.secondary)
        }
    }
}

struct Home:View {
    @ObservedObject var d: Desk
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:12) {
                Image(systemName:"macmini").font(.system(size:23, weight:.medium))
                    .foregroundStyle(.white).frame(width:43,height:43)
                    .background(LinearGradient(colors:[sky,sea],startPoint:.topLeading,endPoint:.bottomTrailing),
                                in:RoundedRectangle(cornerRadius:12))
                VStack(alignment:.leading,spacing:1) {
                    Text("MiniDesk").font(.system(size:21,weight:.bold,design:.rounded))
                    Text("Mac mini  /  iPad Pro").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Picker(tr("tab.title"),selection:$d.page) {
                    Text(tr("tab.near")).tag(0)
                    Text(tr("tab.away")).tag(1)
                }.labelsHidden().pickerStyle(.segmented).frame(width:216).controlSize(.large)
                    .onChange(of:d.page) { _,new in
                        if new == 1 {d.remote()} else {d.revisitLocalPage()}
                    }
                Button {
                    if d.page == 0 { d.refresh() } else { d.remote() }
                } label: {
                    Image(systemName:"arrow.clockwise").frame(width:20,height:20)
                }.help(tr("refresh")).disabled(d.page == 0 ? d.busy : d.checking)
            }
            if d.page == 0 { local } else { remote }
            Spacer(minLength:0)
            HStack(spacing:10) {
                Button {
                    if let url = Bundle.main.url(forResource:d.language.guide,withExtension:"html") {NSWorkspace.shared.open(url)}
                } label: { Label(tr("help"),systemImage:"questionmark.circle") }
                Divider().frame(height:13)
                Button(tr("language.switch")) { d.switchLanguage() }
                    .disabled(d.busy || d.checking).foregroundStyle(.link)
                Spacer()
                Text(d.until != nil ? tr("footer.awake") : tr("footer.idle")).foregroundStyle(.secondary)
                Divider().frame(height:13)
                Button(tr("quit")) {
                    if d.until != nil { d.confirmQuit = true } else {NSApp.terminate(nil)}
                }
            }.font(.callout).buttonStyle(.plain)
        }.padding(.horizontal,22).padding(.vertical,18).frame(width:648,height:532,alignment:.top)
        .background(Color(nsColor:.windowBackgroundColor))
        .tint(sea)
        .environment(\.locale, Locale(identifier:d.language.rawValue))
        .alert(tr("quit.confirm"), isPresented:$d.confirmQuit) {
            Button(tr("cancel"),role:.cancel) {}
            Button(tr("quit"),role:.destructive) {NSApp.terminate(nil)}
        } message:{Text(tr("quit.note"))}
        .alert(tr("disconnect.confirm"), isPresented:$d.confirmDisconnect) {
            Button(tr("cancel"),role:.cancel) {}
            Button(tr("disconnect"),role:.destructive) { if let p = d.current { d.change(p,connect:false) } }
        } message:{ Text(tr("disconnect.note")) }
    }

    private var local:some View {
        VStack(spacing:12) {
            Card {
                HStack(spacing:14) {
                    Image(systemName:"ipad.landscape").font(.system(size:32,weight:.medium)).foregroundStyle(sea)
                    VStack(alignment:.leading,spacing:5) {
                        Text(d.current?.name ?? (d.pads.isEmpty ? tr("pad.connectTitle") : tr("pad.selectTitle")))
                            .font(.title2.bold()).lineLimit(1).truncationMode(.middle)
                        HStack(spacing:14) {
                            Status(live:d.current?.connected == true, text:d.current?.connected == true ? tr("pad.connected") :
                                (d.pads.isEmpty ? tr("pad.none") : tr("pad.available")))
                            Status(live:d.usb,text:d.usb ? tr("usb.yes") : tr("usb.no"))
                        }
                    }
                    Spacer(minLength:4)
                    if d.busy { ProgressView().controlSize(.small) }
                    Button(tr("settings.display")) { d.settings("Displays") }
                }
                Divider()
                HStack(spacing:10) {
                    Picker("iPad",selection:$d.selected) {
                        if d.selected.isEmpty {Text(d.pads.isEmpty ? tr("pad.wait") : tr("pad.choose")).tag("")}
                        ForEach(d.pads) { p in Text(p.name + (p.id == d.saved ? "  ★" : "")).tag(p.id) }
                    }.labelsHidden().frame(maxWidth:.infinity).disabled(d.busy || d.pads.isEmpty)
                    Picker(tr("mode"),selection:$d.mirror) {
                        Text(tr("mode.mirror")).tag(true); Text(tr("mode.extend")).tag(false)
                    }.pickerStyle(.segmented).labelsHidden().frame(width:152).disabled(d.busy)
                    if let p = d.current, p.connected {
                        Button(tr("mode.apply")) {
                            d.remember(p)
                            d.notice = Monitor.arrange(p,mirror:d.mirror)
                        }.buttonStyle(.borderedProminent).disabled(d.busy)
                        Button(tr("disconnect")) { d.confirmDisconnect = true }.disabled(d.busy)
                    } else {
                        Button(tr("pad.connect")) { if let p = d.current {d.change(p,connect:true)} }
                            .buttonStyle(.borderedProminent).disabled(d.current == nil || d.busy)
                    }
                }.controlSize(.large)
                Text(localHint).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                    .frame(maxWidth:.infinity,minHeight:46,alignment:.topLeading).help(localHint)
            }
            Card {
                HStack {
                    Text(tr("shortcut.title")).font(.headline)
                    Spacer()
                    if !d.saved.isEmpty { Button(tr("shortcut.forget")) {d.forget()}.buttonStyle(.link).disabled(d.busy) }
                    if let p = d.current, p.id != d.saved {
                        Button(tr("shortcut.remember")) { d.remember(p); d.notice = tr("shortcut.saved") }.disabled(d.busy)
                    }
                    Text(d.hotkey ? "⌃  ⌥  ⌘  I" : tr("shortcut.busy")).font(.system(size:14,weight:.semibold))
                        .padding(.horizontal,10).padding(.vertical,5).background(.quaternary,in:RoundedRectangle(cornerRadius:6))
                }
                Text(d.hotkey ? tr("shortcut.tip") : tr("shortcut.failure"))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Divider()
                HStack {
                    Toggle(tr("login.open"),isOn:Binding(get:{d.login},set:{d.loginItem($0)}))
                    Spacer()
                    Toggle(tr("login.connect"),isOn:$d.auto).disabled(d.saved.isEmpty)
                }.toggleStyle(.switch).controlSize(.small)
                Text(tr("boot.note"))
                    .foregroundStyle(.secondary).font(.callout)
            }
        }
    }
    private var localHint: String {
        if !d.notice.isEmpty { return d.notice }
        if d.busy {return tr("pad.read")}
        if d.current?.connected == true {return tr("mode.help")}
        if d.pads.isEmpty {return tr("pad.help")}
        return tr("pad.explain")
    }

    private func step(_ title:String,_ value:String,_ ready:Bool,_ button:String,_ action:@escaping ()->Void) -> some View {
        HStack {
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(.headline)
                Status(live:ready,text:d.checking ? tr("remote.checking") : value)
            }
            Spacer()
            Button(button, action:action)
        }
    }
    private var remote:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(alignment:.top,spacing:12) {
                Card {
                    step(tr("remote.vpn"),d.tunnel.message,d.tunnel.ready,d.tunnel.installed ? tr("remote.open") : tr("remote.download"),d.tailscale)
                    Text(tr("remote.vpnTip")).font(.callout).foregroundStyle(.secondary)
                    Divider()
                    step(tr("remote.sharing"),tr(d.service.rawValue),d.service == .ready,tr("remote.sharingButton")) { d.settings("Sharing") }
                    Text(tr("remote.sharingTip")).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    Divider()
                    step(tr("remote.sleep"),d.launchMessage,d.noSleep == true || d.until != nil,tr("remote.energy")) { d.settings("Battery") }
                    HStack {
                        Picker(tr("time.duration"),selection:$d.hours) {
                            ForEach([2,8,24,72],id:\.self) {n in Text(String(format: tr("time.hours"), n)).tag(n)}
                        }.labelsHidden().frame(width:110).disabled(d.until != nil)
                        Spacer()
                        Button(d.until == nil ? tr("time.start") : tr("time.end")) {d.hold()}
                    }
                    Text(tr("time.note")).font(.callout).foregroundStyle(.secondary)
                }.frame(width:340)
                Card {
                    Text(tr("qr.title")).font(.headline)
                    Picker(tr("qr.label"),selection:$d.qrTab) {
                        Text(tr("qr.vpn")).tag(0); Text(tr("qr.client")).tag(1); Text(tr("qr.connect")).tag(2)
                    }.labelsHidden().pickerStyle(.segmented)
                    qrArea.frame(maxWidth:.infinity,minHeight:145,maxHeight:145)
                    Text(qrCaption).font(.callout).foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:36,alignment:.center).multilineTextAlignment(.center).lineLimit(3)
                    HStack {
                        Spacer()
                        Button(tr("qr.copy")) {d.copy()}.disabled(d.link == nil || d.checking)
                        Spacer()
                    }
                }
            }
            if !d.remoteNotice.isEmpty {
                Text(d.remoteNotice).font(.callout)
            } else {
                Text(tr("remote.check"))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
    private var qrCaption: String {
        switch d.qrTab {
        case 0: return tr("qr.getVPN")
        case 1: return tr("qr.getClient")
        default: return d.link == nil ? tr("qr.wait") : tr("qr.user") + NSUserName() + tr("qr.privacy")
        }
    }
    @ViewBuilder private var qrArea:some View {
        let value:String? = d.qrTab == 0 ? Host.iPadDownload : d.qrTab == 1 ? Host.screens : (d.checking ? nil : d.link)
        if let value, let image = Host.qr(value) {
            Image(decorative:image,scale:1).interpolation(.none).resizable().scaledToFit()
                .frame(width:118,height:118).padding(13).background(.white,in:RoundedRectangle(cornerRadius:9))
                .accessibilityLabel(qrCaption)
        } else {
            VStack(spacing:8) {
                Image(systemName:"qrcode").font(.largeTitle)
                Text(tr("qr.pending")).font(.callout)
            }.foregroundStyle(.secondary)
        }
    }
}
