import SwiftUI

struct GesturePanel: View {
    @ObservedObject var s: Studio
    var body: some View {
        VStack(alignment:.leading, spacing:13) {
            HStack {
                Label("Gesture sensitivity", systemImage:"hand.raised.fill").font(.headline)
                Spacer()
                Button("Reset") { s.tuning = GestureSettings() }.controlSize(.small)
                    .help("Restore sensitivity and hold time. Your saved signs are unchanged.")
            }
            Divider()
            VStack(spacing:5) {
                HStack {
                    Text("Sensitivity").fontWeight(.medium)
                    Spacer()
                    Text("\(Int(s.tuning.sensitivity))%").monospacedDigit()
                }
                Slider(value:$s.tuning.sensitivity, in:0...100, step:5)
                    .accessibilityLabel("Gesture sensitivity")
                HStack { Text("Stricter"); Spacer(); Text("More forgiving") }
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(spacing:5) {
                HStack {
                    Text("Hold time").fontWeight(.medium)
                    Spacer()
                    Text(s.tuning.durationText).monospacedDigit()
                }
                Slider(value:$s.tuning.seconds, in:0.25...0.90, step:0.05)
                    .accessibilityLabel("Hold time")
                HStack { Text("Faster"); Spacer(); Text("More deliberate") }
                    .font(.caption).foregroundStyle(.secondary)
            }
            if s.mode == .camera {
                VStack(alignment:.leading, spacing:8) {
                    HStack {
                        Image(systemName:s.practicePassed ? "checkmark.circle.fill" : "hand.raised")
                            .foregroundStyle(s.practicePassed ? Color.green : accent)
                        Text(s.practiceText).font(.headline)
                    }
                    ProgressView(value:s.progress).tint(s.practicePassed ? Color.green : accent)
                    Text("Try either saved sign. Effects are paused here. Lower your hands before closing.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                    .background(.quaternary,in:RoundedRectangle(cornerRadius:10))
            } else {
                Text("Start your camera to try both signs here without triggering the effect.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            HStack {
                Text("Saved on this Mac").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Done") { s.gesturePanel = false }.buttonStyle(.borderedProminent)
            }
        }
        .padding(18).frame(width:340).tint(accent)
    }
}
