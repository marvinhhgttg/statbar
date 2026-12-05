import AppKit
import SwiftUI

@MainActor
struct SBHSVWatermarkBackdrop: View {
    @AppStorage(SBHSVWatermarkPolicy.enabledKey) private var enabled = true
    @AppStorage(SBHSVWatermarkPolicy.strengthKey) private var strength = SBHSVWatermarkPolicy.initialStrength
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        GeometryReader { proxy in
            if let image = SBHSVWatermarkImage.image {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                    .frame(width: max(0,min(proxy.size.width * 0.88,560)))
                    .opacity(SBHSVWatermarkPolicy.opacity(strength,enabled:enabled,reduced:reduced,contrast:contrast == .increased))
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
            }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}
@MainActor
struct SBHSVWatermarkSettings: View {
    @AppStorage(SBHSVWatermarkPolicy.enabledKey) private var enabled = true
    @AppStorage(SBHSVWatermarkPolicy.strengthKey) private var value = SBHSVWatermarkPolicy.initialStrength
    @Environment(\.accessibilityReduceTransparency) private var reduced
    private var strength: Binding<Double> {
        Binding(get:{ SBHSVWatermarkPolicy.strength(value) },set:{ value = SBHSVWatermarkPolicy.strength($0) })
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("HSV-Wasserzeichen").sbFont(22,weight:.semibold)
            Toggle("HSV-Raute im Hintergrund anzeigen",isOn:$enabled)
            HStack {
                Text("Logo-Stärke")
                Spacer()
                Text("\(Int((SBHSVWatermarkPolicy.strength(value)*100).rounded())) %").monospacedDigit()
            }
            Slider(value:strength,in:SBHSVWatermarkPolicy.range,step:0.01)
                .accessibilityLabel("Logo-Stärke").disabled(!enabled || reduced)
            Text("Das Wasserzeichen liegt hinter Mein HSV, Spiele und Tabellen – im Menüleisten-Popup, im Notch-Dropdown und im großen Fenster. Menüleisten-Symbol und kleine Notch-Anzeige bleiben unverändert.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            ZStack {
                RoundedRectangle(cornerRadius:12).fill(Color.primary.opacity(0.035))
                SBHSVWatermarkBackdrop()
                Text("Vorschau").sbFont(16).foregroundStyle(.secondary)
            }.frame(height:170).clipShape(RoundedRectangle(cornerRadius:12))
            if reduced {
                Text("„Transparenz reduzieren“ ist im System aktiv. Das dekorative Wasserzeichen bleibt ausgeblendet; deine Auswahl bleibt gespeichert.")
                    .sbFont(14).foregroundStyle(.secondary)
            }
            Text("Deine vorhandene Hintergrundfarbe, Milchglas- und Transparenzeinstellung bleiben erhalten. Nur die Raute wird zusätzlich eingeblendet.")
                .sbFont(14).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Button("Logo-Stärke auf 8 % zurücksetzen") { value = SBHSVWatermarkPolicy.initialStrength }
        }.padding(24).frame(width:450).sbInterface()
    }
}
@MainActor
final class SBHSVWatermarkWindow {
    static let shared = SBHSVWatermarkWindow()
    private var window: NSWindow?
    func show() {
        AppDelegate.dismissTransientInterface()
        if window == nil {
            let host = NSHostingController(rootView:SBHSVWatermarkSettings().matchdayScreen())
            let window = NSWindow(contentViewController:host)
            window.title = "StatBar – HSV-Wasserzeichen"
            window.styleMask = [.titled,.closable,.miniaturizable]
            window.isReleasedWhenClosed = false
            window.center();self.window = window
        }
        NSApp.activate(ignoringOtherApps:true)
        window?.makeKeyAndOrderFront(nil)
    }
}
@MainActor
enum SBHSVWatermarkImage {
    static let data = Data(base64Encoded:encoded,options:.ignoreUnknownCharacters)
    static let image = data.flatMap { NSImage(data:$0) }
    private static let encoded = """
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
"""
}
