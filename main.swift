import SwiftUI
import AVFoundation
import ServiceManagement

let accent=Color(red:1,green:0.43,blue:0.32)
struct Action:ButtonStyle {
    var hot=false
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(size:13,weight:.semibold))
            .foregroundStyle(hot ? Color.black : Color.white)
            .padding(.horizontal,15).frame(height:36)
            .background(hot ? accent : Color.white.opacity(0.10),in:RoundedRectangle(cornerRadius:9))
            .opacity(configuration.isPressed ? 0.64 : 1)
    }
}
struct Panel:View {
    @ObservedObject var s:Studio
    @ViewBuilder var roomButtons:some View {
        if s.timerValue>0 || s.scanning {
            Button(s.scanning ? "Finish scan" : "Cancel timer"){s.capture()}.buttonStyle(Action(hot:true))
        } else {
            Button("Scan room"){s.capture(true)}.buttonStyle(Action(hot:s.room==nil)).disabled(!s.canTeach || s.sending || s.streaming)
                .help("Step out for 5 seconds, then slowly pan for 12 seconds. Stop output before scanning.")
            Button("Photo · 5s"){s.capture()}.buttonStyle(Action()).disabled(!s.canTeach || s.sending || s.streaming)
                .help("Single empty-room photo for a fixed camera.")
        }
    }
    func teachButton(_ t:Target)->some View {
        let label=s.buttonTitle(t)
        let missing=s.library.saved[t]==nil
        let remove="Forget "+t.rawValue+" sign"
        return Button(label,action:{s.teach(t)})
            .buttonStyle(Action(hot:missing && s.canTeach))
            .disabled(!s.canTeach).opacity(s.canTeach ? 1 : 0.45)
            .help("Click to record. Right-click to forget.")
            .contextMenu {
                Button(remove,action:{s.forget(t)}).disabled(missing)
            }
    }
    var body:some View {
        VStack(spacing:15) {
            HStack(spacing:10){
                Image(systemName:"bird.fill").font(.title).foregroundStyle(accent)
                Text("Crowfall 2.1.1").font(.system(size:23,weight:.bold,design:.rounded))
                Spacer()
                if s.mode == .camera {
                    if s.lesson != nil {
                        Button("Cancel recording"){s.cancelLesson()}.buttonStyle(Action(hot:true))
                    } else {
                        teachButton(.vanish)
                        teachButton(.back)
                    }
                    Spacer()
                }
                Button {s.openOutput()} label:{Image(systemName:"rectangle.on.rectangle").font(.title3)}
                    .buttonStyle(.plain).help("Open clean video window for sharing").accessibilityLabel("Open video window")
                Circle().fill(s.streaming || s.sending ? Color.green : .secondary).frame(width:7,height:7)
                Button(s.streaming ? "Stream on" : "LemurCam"){s.cameraPanel.toggle()}
                    .buttonStyle(Action()).popover(isPresented:$s.cameraPanel){OutputPanel(s:s,link:s.link)}
                Button {s.help.toggle()} label:{Image(systemName:"questionmark.circle").font(.title2)}
                    .buttonStyle(.plain).popover(isPresented:$s.help){
                        VStack(alignment:.leading,spacing:12){
                            Text("Camera setup").font(.headline)
                            Text("Turn off Center Stage, Reactions and background effects. For a fixed view, use Photo. For movement, click Scan room and step out. After 5 seconds, slowly pan the camera left and right for 12 seconds, keeping yourself out of view. Return to the middle.")
                            Text("Click Record Vanish or Record Return. After 3 seconds hold one or two hands still until saved. 1H and 2H show the hand count. Click to replace, or right-click to forget. Only joint coordinates are saved on this Mac. Record both signs and capture the empty room to activate them. Space works as a fallback.")
                            Text("Use Sensitivity to practice either sign, change how closely you need to match it or shorten the hold time.")
                            Text("Tracking and calls").font(.headline)
                            Text("Tracking follows scanned angles. View held means no clear match. Pan back to a scanned angle. After setup use LemurCam → Start stream, then choose LemurCam as the camera in your call.")
                            Text("Scans stay in memory. Stop the camera to clear them. Close the window to leave Crowfall in the menu bar.")
                        }.padding(20).frame(width:360)
                    }
            }
            ZStack {
                Image(decorative:s.image,scale:1).resizable().aspectRatio(16.0/9.0,contentMode:.fit).frame(width:800,height:450)
                if s.lesson != nil {
                    Canvas { ctx,_ in
                        for hand in s.dots {
                            for (i,p) in hand.enumerated(){
                                let a=CGPoint(x:p.x*0.625,y:p.y*0.625)
                                if i>0 {
                                    let prev=hand[i%4==1 ? 0 : i-1]
                                    var line=Path();line.move(to:a);line.addLine(to:CGPoint(x:prev.x*0.625,y:prev.y*0.625))
                                    ctx.stroke(line,with:.color(.white.opacity(0.8)),lineWidth:2)
                                }
                                ctx.fill(Path(ellipseIn:CGRect(x:a.x-4,y:a.y-4,width:8,height:8)),with:.color(accent))
                            }
                        }
                    }.frame(width:800,height:450)
                    VStack {
                        Text(s.tip).font(.headline).padding(12).background(.black.opacity(0.8),in:Capsule())
                        Spacer()
                    }.padding(14).frame(width:800,height:450)
                }
                if s.scanning || !s.tracking.isEmpty {
                    VStack{
                        HStack{
                            Text(s.scanning ? s.scanText : s.tracking).font(.headline).padding(10)
                                .background(.black.opacity(0.72),in:Capsule())
                            Spacer()
                        }
                        Spacer()
                    }.padding(14).frame(width:800,height:450)
                }
                if s.timerValue>0 {Text("\(s.timerValue)").font(.system(size:100,weight:.bold,design:.rounded)).shadow(radius:10)}
            }.clipShape(RoundedRectangle(cornerRadius:14))
            HStack(spacing:10){
                Circle().fill(s.phase == .hidden ? Color.purple : accent).frame(width:8,height:8)
                Text(s.label).font(.headline)
                Text(s.hint).foregroundStyle(s.warning.isEmpty ? Color.secondary : .orange).lineLimit(2)
                Spacer()
                if s.mode == .camera {
                    Text(s.sign).font(.caption)
                    ProgressView(value:s.progress).frame(width:60).tint(accent)
                }
            }.frame(height:31)
            Divider()
            HStack(spacing:10){
                if s.mode == .demo {
                    Picker("Camera",selection:$s.selection){
                        if s.devices.isEmpty {Text("Default camera").tag("")}
                        ForEach(s.devices,id:\.uniqueID){Text($0.localizedName).tag($0.uniqueID)}
                    }.labelsHidden().frame(maxWidth:205)
                    Button("Start camera"){s.start()}.buttonStyle(Action(hot:true))
                    Button(s.looping ? "Stop loop" : "Loop demo"){
                        s.looping.toggle()
                    }.buttonStyle(Action())
                } else {
                    Button(s.mode == .starting ? "Cancel" : "Stop camera"){s.reset()}.buttonStyle(Action())
                    if s.mode == .camera {
                        roomButtons
                        Toggle("Gestures",isOn:$s.gestures).toggleStyle(.switch).controlSize(.small).tint(accent)
                    }
                }
                if s.mode != .starting {
                    Button { s.gesturePanel.toggle() } label: {
                        Label("Sensitivity",systemImage:"slider.horizontal.3")
                    }.buttonStyle(.plain).font(.callout)
                        .disabled(s.busy).help("Tune sensitivity and hold time, or practice your signs.")
                        .popover(isPresented:$s.gesturePanel){GesturePanel(s:s)}
                }
                Spacer()
                if s.ready {
                    Button {s.looping=false;s.trigger()} label:{
                        Label(s.phase == .hidden || s.phase == .forming ? "Return" : "Vanish",systemImage:s.phase == .hidden ? "hand.raised.fill" : "bird.fill")
                    }.keyboardShortcut(.space,modifiers:[]).buttonStyle(Action(hot:s.mode == .camera))
                        .disabled(s.busy).opacity(s.busy ? 0.45 : 1)
                }
            }.frame(height:40)
        }.padding(20).frame(width:840)
            .background(Color(red:0.071,green:0.071,blue:0.094))
            .preferredColorScheme(.dark)
    }
}
class Delegate:NSObject,NSApplicationDelegate {
    var window:NSWindow!
    let studio=Studio()
    var item:NSStatusItem!
    @objc func openPanel(){window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)}
    @objc func stopOutput(){if studio.streaming {studio.toggleStream()}}
    @objc func change(){studio.trigger()}
    @objc func stopCamera(){studio.reset()}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{openPanel();return true}
    func applicationDidFinishLaunching(_ notification:Notification){
        let menu=NSMenu(),main=NSMenuItem()
        menu.addItem(main);let sub=NSMenu()
        sub.addItem(withTitle:"Quit Crowfall",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        main.submenu=sub;NSApp.mainMenu=menu
        let panel=NSHostingController(rootView:Panel(s:studio))
        window=NSWindow(contentViewController:panel)
        window.title="Crowfall 2.1.1";window.isReleasedWhenClosed=false
        item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image=NSImage(systemSymbolName:"bird.fill",accessibilityDescription:"Crowfall 2.1")
        let extras=NSMenu()
        for (title,action) in [("Show Crowfall 2.1",#selector(openPanel)),("Vanish / Return",#selector(change)),("Stop stream",#selector(stopOutput)),("Stop camera",#selector(stopCamera))] {
            extras.addItem(withTitle:title,action:action,keyEquivalent:"").target=self
        }
        extras.addItem(.separator())
        extras.addItem(withTitle:"Quit Crowfall 2.1",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        item.menu=extras
        window.styleMask=[.titled,.closable,.miniaturizable]
        window.appearance=NSAppearance(named:.darkAqua)
        window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {false}
    func applicationWillTerminate(_ notification:Notification){studio.reset()}
}
let app=NSApplication.shared
app.setActivationPolicy(.regular)
let delegate=Delegate()
app.delegate=delegate
app.run()
