import Foundation

public enum CleanupCategory: String, CaseIterable, Identifiable, Sendable {
    case caches
    case logs
    case largeFiles
    case applications

    public var id: String {
        rawValue
    }

    public var title: String {
        switch self {
        case .caches:
            return "Cachés"
        case .logs:
            return "Registros"
        case .largeFiles:
            return "Archivos grandes"
        case .applications:
            return "Aplicaciones"
        }
    }

    public var defaultDirectory: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch self {
        case .caches:
            return home
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Caches", isDirectory: true)
        case .logs:
            return home
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Logs", isDirectory: true)
        case .largeFiles:
            return home.appendingPathComponent("Downloads", isDirectory: true)
        case .applications:
            return home.appendingPathComponent("Applications", isDirectory: true)
        }
    }
}

public struct CleanupItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let url: URL
    public let category: CleanupCategory
    public let size: Int64

    public init(
        id: String? = nil,
        name: String,
        url: URL,
        category: CleanupCategory,
        size: Int64
    ) {
        self.id = id ?? url.absoluteString
        self.name = name
        self.url = url
        self.category = category
        self.size = size
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}

public enum CleanupError: Error, LocalizedError, Equatable {
    case directoryNotFound(URL)
    case notADirectory(URL)
    case itemNotFound(URL)
    case unsafeURL(URL)

    public var errorDescription: String? {
        switch self {
        case .directoryNotFound(let url):
            return "La carpeta no existe: \(url.path)"
        case .notADirectory(let url):
            return "La ruta seleccionada no es una carpeta: \(url.path)"
        case .itemNotFound(let url):
            return "El elemento ya no existe: \(url.path)"
        case .unsafeURL(let url):
            return "No se puede mover a la Papelera una ubicación protegida: \(url.path)"
        }
    }
}
