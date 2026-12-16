import Cocoa
import Foundation

// CLI test fixture, no access to the user's camera or microphone.
let server=StreamServer()
let scene=rehearsal()
let start=ProcessInfo.processInfo.systemUptime
let limit=Double(CommandLine.arguments.dropFirst().first ?? "45") ?? 45
server.notify={message,active in
    print(message);fflush(stdout)
    if !active {exit(1)}
}
server.start()
let timer=Timer(timeInterval:1/30,repeats:true){_ in
    let elapsed=ProcessInfo.processInfo.systemUptime-start
    if elapsed>limit {server.stop();exit(0)}
    let t=elapsed.truncatingRemainder(dividingBy:10)
    let frame=t<5 ? scene.render(t-0.8) : scene.render(t-5,returning:true)
    server.offer(frame)
}
RunLoop.main.add(timer,forMode:.common)
RunLoop.main.run()
