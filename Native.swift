import AppKit
import SystemExtensions
import ServiceManagement

final class Native: NSObject, OSSystemExtensionRequestDelegate {
    var report: ((String)->Void)?
    static var hasProfile:Bool {
        Bundle.main.url(forResource:"embedded",withExtension:"provisionprofile",subdirectory:nil) != nil ||
        FileManager.default.fileExists(atPath:Bundle.main.bundleURL.appendingPathComponent("Contents/embedded.provisionprofile").path)
    }
    func configure(remove:Bool=false) {
        guard Self.hasProfile else{
            report?("Local preview build. Camera installation needs Apple signing and profiles.");return
        }
        guard Bundle.main.bundlePath.hasPrefix("/Applications/") else{
            report?("Move the signed app to Applications and reopen it first.");return
        }
        guard let host=Bundle.main.bundleIdentifier else{return}
        let id=host+".Camera"
        let r=remove ? OSSystemExtensionRequest.deactivationRequest(forExtensionWithIdentifier:id,queue:.main) : OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier:id,queue:.main)
        r.delegate=self
        report?(remove ? "Removing camera…" : "Requesting camera activation…")
        OSSystemExtensionManager.shared.submitRequest(r)
    }
    func requestNeedsUserApproval(_ request:OSSystemExtensionRequest){
        report?("Approve Crowfall in System Settings → General → Login Items & Extensions → Camera Extensions.")
    }
    func request(_ r:OSSystemExtensionRequest,actionForReplacingExtension existing:OSSystemExtensionProperties,withExtension ext:OSSystemExtensionProperties)->OSSystemExtensionRequest.ReplacementAction{.replace}
    func request(_ r:OSSystemExtensionRequest,didFinishWithResult result:OSSystemExtensionRequest.Result){
        report?(result == .completed ? "Request completed. Start output to test the camera." : "Restart your Mac to complete the change.")
    }
    func request(_ r:OSSystemExtensionRequest,didFailWithError error:Error){report?(error.localizedDescription)}
    func login(_ enable:Bool) {
        do {
            if enable {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()}
            report?(SMAppService.mainApp.status == .requiresApproval ? "Allow Crowfall under Login Items in System Settings." : "Login preference updated.")
        } catch {report?(error.localizedDescription)}
    }
}
