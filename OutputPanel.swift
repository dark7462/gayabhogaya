import SwiftUI
import ServiceManagement

struct OutputPanel:View {
    @ObservedObject var s:Studio
    @ObservedObject var link:LemurLink
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            HStack{
                Label("LemurCam",systemImage:"video.fill").font(.title2.bold())
                Spacer()
                Text("720p  ·  30 fps").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Image(systemName:link.deviceAvailable ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(link.deviceAvailable ? .green : .orange)
                Text(link.deviceAvailable ? "Camera available" : "Camera unavailable").font(.headline)
                Spacer()
                if !link.installed {
                    Link("Get LemurCam",destination:URL(string:"https://lemur.cam/")!)
                } else if !link.deviceAvailable {
                    Button("Open Extensions"){link.openSettings()}
                }
            }
            if !link.deviceAvailable && link.installed {
                Text("Enable LemurCam under Camera Extensions in System Settings. On Macs grouped by app, look for LemurCam in the Extensions list.")
                    .font(.callout).fixedSize(horizontal:false,vertical:true)
            }
            if link.needsReload {
                HStack {
                    Text("Restart LemurCam once to load the saved source.").fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    Button("Reload source"){link.reload()}.disabled(link.launching)
                }.font(.callout)
            }
            VStack(alignment:.leading,spacing:8){
                HStack{
                    Circle().fill(s.streaming ? Color.green : Color.secondary).frame(width:7,height:7)
                    Text(s.streamStatus).font(.headline).lineLimit(2)
                    Spacer()
                }
                HStack{
                    Text(StreamServer.address).font(.system(size:12,design:.monospaced)).textSelection(.enabled)
                    Spacer()
                    Button(link.copied ? "Copied" : "Copy URL"){
                        NSPasteboard.general.clearContents()
                        link.copied=NSPasteboard.general.setString(StreamServer.address,forType:.string)
                        DispatchQueue.main.asyncAfter(deadline:.now()+2){link.copied=false}
                    }.controlSize(.small)
                }
                HStack{
                    Button(s.streaming ? "Stop stream" : "Start stream"){s.toggleStream()}
                        .buttonStyle(.borderedProminent).tint(accent)
                        .disabled(!s.streaming && (s.mode == .starting || s.scanning || s.timerValue>0 || s.checking))
                    Button(link.testing ? "Cancel check" : "Check output"){
                        if link.testing {link.stopTest()} else {link.test()}
                    }.disabled(!s.streaming || !link.deviceAvailable)
                    Spacer()
                    Button("Open LemurCam"){link.open()}.disabled(!link.installed || link.launching)
                }
                if let frame=link.monitor {
                    Image(decorative:frame,scale:1).resizable().aspectRatio(contentMode:.fit)
                        .frame(maxWidth:.infinity,maxHeight:110).clipShape(RoundedRectangle(cornerRadius:6))
                        .accessibilityLabel("Sample from LemurCam")
                }
                if !link.result.isEmpty {
                    Text(link.result).font(.callout).foregroundStyle(link.verified ? Color.green : Color.primary)
                        .fixedSize(horizontal:false,vertical:true)
                }
            }.padding(12).background(.quaternary,in:RoundedRectangle(cornerRadius:12))
            if s.mode == .demo {
                Text("Try Loop demo first. Switching to your camera stops the demo stream. Scan the room before streaming again.")
                    .fixedSize(horizontal:false,vertical:true)
            } else if s.room==nil {
                Text("Capture the empty room before streaming to use Vanish.").foregroundStyle(.orange)
            }
            Text("Select Crowfall in LemurCam, then choose LemurCam in your call. If Crowfall is missing, add the URL as an RTSP camera.")
                .fixedSize(horizontal:false,vertical:true)
            Text("While streaming, local apps can read this video. Use your usual microphone for audio.").font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
            Divider()
            DisclosureGroup("More options",isExpanded:$link.advanced){
                VStack(alignment:.leading,spacing:8){
                    if Native.hasProfile {
                        Text(s.cameraMessage)
                        HStack{
                            Button("Install"){s.native.configure()}
                            Button("Remove"){if s.sending{s.toggleFeed()};s.native.configure(remove:true)}
                            Button(s.sending ? "Stop output" : "Start output"){s.toggleFeed()}
                                .disabled(s.mode != .camera || s.busy)
                        }
                    }
                    HStack{
                        Button("Clean video window"){s.cameraPanel=false;s.openOutput()}
                        Button(SMAppService.mainApp.status == .enabled ? "Disable launch at login" : "Launch at login"){
                            s.native.login(SMAppService.mainApp.status != .enabled)
                        }.disabled(!Bundle.main.bundlePath.hasPrefix("/Applications/"))
                    }
                    if !Native.hasProfile && !s.cameraMessage.hasPrefix("Preview build") {
                        Text(s.cameraMessage).font(.caption)
                    }
                }.padding(.top,6)
            }
        }.padding(18).frame(width:410)
        .onAppear{link.refresh(force:true)}
        .onDisappear{link.stopTest()}
    }
}
