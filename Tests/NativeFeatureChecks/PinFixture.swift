import AppKit
import Darwin
import Foundation

@main struct PinFixture {
    @MainActor static var window: NSWindow?
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let w = NSWindow(contentRect: NSRect(x: -6000,y: -6000,width:260,height:400),styleMask:[.titled,.resizable,.closable],backing:.buffered,defer:false)
        w.title = "Mac 工具箱窗口测试"
        w.orderBack(nil)
        w.setFrameOrigin(NSPoint(x:-6000,y:-6000))
        window = w
        if CommandLine.arguments.count > 2 {
            let delayed = Timer(timeInterval:0.3,repeats:false) { _ in
                _ = dlopen(CommandLine.arguments[2],RTLD_NOW | RTLD_GLOBAL)
            }
            RunLoop.main.add(delayed,forMode:.common)
        }
        let url = URL(fileURLWithPath:CommandLine.arguments[1])
        let timer = Timer(timeInterval:0.1,repeats:true) { _ in
            MainActor.assumeIsolated {
                let data: [String:Any] = ["level":w.level,"frame":[w.frame.minX,w.frame.minY,w.frame.width,w.frame.height],"sanitized":getenv("MAC_TOOLBOX_BRIDGE_PATH") == nil]
                if let bytes = try? JSONSerialization.data(withJSONObject:data) { try? bytes.write(to:url,options:.atomic) }
            }
        }
        RunLoop.main.add(timer,forMode:.common)
        NSApplication.shared.run()
    }
}
