import Foundation

/// The version of the program; the same as in .claude-plugin/plugin.json.
public let programVersion = "0.1.0"

extension Project {
    /// Copy the empty manuscript into a new folder. A folder that holds a file is left alone.
    public static func start(at folder: URL, template: URL) throws {
        let fm = FileManager.default
        var isFolder: ObjCBool = false
        if fm.fileExists(atPath: folder.path, isDirectory: &isFolder) {
            guard isFolder.boolValue else { throw ManuscriptError("\(folder.lastPathComponent) 是一個檔案，不是資料夾") }
            guard try fm.contentsOfDirectory(atPath: folder.path).isEmpty else { throw ManuscriptError("\(folder.lastPathComponent) 已經有檔案，不覆蓋") }
        }
        guard fm.fileExists(atPath: template.appendingPathComponent("manuscript.json").path) else { throw ManuscriptError("找不到範本：\(template.path)") }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        for item in try fm.contentsOfDirectory(atPath: template.path) {
            // The template keeps its ignore file under a plain name, so that it does not act on the plugin's own repository.
            try fm.copyItem(at: template.appendingPathComponent(item), to: folder.appendingPathComponent(item == "gitignore" ? ".gitignore" : item))
        }
    }
}
