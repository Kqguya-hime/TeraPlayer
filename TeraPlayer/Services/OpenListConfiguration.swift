import Foundation

enum OpenListConfiguration {
    private static let serverURLKey = "openListServerURL"
    static let defaultBaseURL = "http://192.168.0.9:5244"

    static var baseURL: String {
        UserDefaults.standard.string(forKey: serverURLKey) ?? defaultBaseURL
    }

    static func saveBaseURL(_ value: String) {
        UserDefaults.standard.set(value, forKey: serverURLKey)
    }

    static let rootPath = "/terabox"
    static let uploadFolderName = "TeraPlayer Upload"
    static let uploadDirectory = "\(rootPath)/\(uploadFolderName)"
}
