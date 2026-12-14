// Pure logic checks and a local QR round trip, without enabling any services.
import Foundation
import CoreImage

@main
struct Checks {
    static var count = 0
    static func test(_ ok: @autoclosure () -> Bool, _ description: String) {
        guard ok() else { fatalError(description) }
        count += 1
    }
    static func main() {
        test(Language.resolve(saved:nil,preferred:["zh-CN","en"]) == .chinese, "Chinese system language")
        test(Language.resolve(saved:nil,preferred:["fr","en-GB"]) == .english, "English fallback")
        test(Language.resolve(saved:"zh-Hans",preferred:["en"]) == .chinese, "saved language")
        test(Language.resolve(saved:"en",preferred:["zh-Hans"]) == .english, "English override")
        let english = Language.dictionaries[.english] ?? [:]
        let chinese = Language.dictionaries[.chinese] ?? [:]
        test(!english.isEmpty && Set(english.keys) == Set(chinese.keys), "matching localization keys")
        test(Language.english.string("pad.connect") == "Connect iPad", "English interface")
        test(Language.chinese.string("pad.connect") == "连接 iPad", "Chinese interface")
        for lang in Language.allCases {
            let guide = Bundle.main.url(forResource:lang.guide, withExtension:"html")
            test(guide != nil, "bundled guide for " + lang.rawValue)
            let strings = Language.dictionaries[lang] ?? [:]
            test(strings.values.allSatisfy { !$0.isEmpty }, "nonempty translations")
            test(String(format:lang.string("time.hours"), 72).contains("72"), "duration format")
            test(String(format:lang.string("helper.error"), 13, "details").contains("details"), "error message")
        }
        let issue = ResultSet.read(Data(#"{"error":"helper.error","code":13,"detail":"test"}"#.utf8))
        test(issue.error?.contains("13") == true && issue.error?.contains("test") == true, "helper error detail")
        let first = Pad(id:"01",name:"Test Pad",connected:true)
        let second = Pad(id:"02",name:"Test Pad",connected:false)
        let pads = [first,second]
        test(ResultSet.choose([],saved:"") == nil,"empty")
        test(ResultSet.choose([first],saved:"") == first,"single")
        test(ResultSet.choose(pads,saved:"") == nil,"do not guess")
        test(ResultSet.choose(pads,saved:"02") == second,"duplicate names")
        test(ResultSet.choose([second],saved:"01") == nil,"no fallback")
        test(ResultSet.read(Data("{}".utf8)).error != nil,"empty reply")
        test(ResultSet.read(Data("[]".utf8)).error != nil,"unexpected reply")
        test(ResultSet.read(nil).error != nil,"unavailable framework")
        test(ResultSet.read(Data(#"{"devices":[{"id":"01","name":"Test Pad","connected":true}]}"#.utf8)).devices == [first],"parse devices")
        test(Monitor.identify(pad:first,ids:[1,2],names:[],before:[1]) == 2,"new display")
        test(Monitor.identify(pad:first,ids:[1,2],names:[],before:nil) == nil,"no blind reconfiguration")
        test(Monitor.identify(pad:first,ids:[1,2,3],names:[],before:[1]) == nil,"ambiguous layout")
        test(Monitor.identify(pad:second,ids:[1,2],names:[],before:[1]) == nil,"disconnected")
        test(Monitor.identify(pad:first,ids:[1,2],names:[Monitor(id:1,name:first.name)],before:nil) == 1,"name lookup")
        test(Host.parseSleep("AC Power:\n displaysleep 10\n sleep 0") == true,"stay awake")
        test(Host.parseSleep("Battery Power:\n sleep 0\nAC Power:\n sleep 1") == false,"AC sleep")
        test(Host.parseSleep("Battery Power:\n sleep 1") == nil,"missing AC status")
        for s in ["100.63.1.1","100.128.1.1","10.0.0.1","8.8.8.8","100.96.4.256","100.78.1.1:80","100.68.1.1/24","100.69.2.3@host","100.68.1.000","100.64.1.1\n"] {
            test(!Host.Tunnel.valid(s),"reject invalid host")
        }
        for s in ["100.64.0.1","100.127.255.254","100.88.1.1"] { test(Host.Tunnel.valid(s),"accept private host") }
        let good = Host.Tunnel.parse(Data(#"{"BackendState":"Running","TailscaleIPs":["fd7a::ab","100.75.4.1"],"Self":{"Online":true}}"#.utf8))
        test(good.ip == "100.75.4.1","private ipv4")
        test(Host.Tunnel.parse(Data(#"{"BackendState":"Running","Self":{"Online":true,"TailscaleIPs":["100.75.4.1"]}}"#.utf8)).ready,"Self fallback")
        for s in [#"{"BackendState":"Stopped","Self":{"Online":true},"TailscaleIPs":["100.75.4.1"]}"#,
                  #"{"BackendState":"Running","Self":{"Online":false},"TailscaleIPs":["100.75.4.1"]}"#,
                  #"{"BackendState":"Running","Self":{"Online":true},"TailscaleIPs":["203.0.113.1"]}"#,
                  #"{"BackendState":"Running","Self":{"Online":true},"TailscaleIPs":[]}"#,"bad response"] {
            test(!Host.Tunnel.parse(Data(s.utf8)).ready,"offline, invalid or unconfirmed")
        }
        test(Host.connection(ip:good.ip,service:.closed,user:"me") == nil,"no service")
        test(Host.connection(ip:good.ip,service:.unknown,user:"me") == nil,"unconfirmed service")
        test(Host.connection(ip:nil,service:.ready,user:"me") == nil,"no tunnel")
        test(Host.connection(ip:good.ip,service:.ready,user:"") == nil,"no user")
        let link = Host.connection(ip:good.ip,service:.ready,user:"demo")!
        test(link == "vnc://demo@100.75.4.1:5900","format")
        let quoted = Host.connection(ip:good.ip,service:.ready,user:"test@x:y")!
        test(URL(string:quoted)?.password == nil && URL(string:quoted)?.host == good.ip, "escape reserved characters")
        let detector = CIDetector(ofType:CIDetectorTypeQRCode,context:CIContext(options:[.useSoftwareRenderer:true]), options:nil)
        for url in [link,Host.iPadDownload,Host.screens] {
            guard let qr = Host.qr(url) else { fatalError("QR encoding") }
            let cg = CIImage(cgImage:qr)
            let white = CIImage(color:.white).cropped(to:cg.extent.insetBy(dx:-40,dy:-40))
            let input = cg.composited(over:white).transformed(by:CGAffineTransform(translationX:40,y:40))
            let feature = detector?.features(in:input).first as? CIQRCodeFeature
            test(feature?.messageString == url,"QR round trip")
        }
        print("PASS \(count) checks including three QR round trips.")
    }
}
