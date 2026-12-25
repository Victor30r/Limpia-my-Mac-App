import Foundation

public enum CleanupCategory: String, CaseIterable, Identifiable, Sendable {
    case caches
    case logs
    case largeFiles
    case applications
    case duplicates
    case startup

    public static let cleaningCategories: [CleanupCategory] = [
        .caches,
        .logs,
        .largeFiles,
        .applications
    ]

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
        case .duplicates:
            return "Duplicados"
        case .startup:
            return "Inicio"
        }
    }

    public var defaultDirectory: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let library = home.appendingPathComponent("Library", isDirectory: true)
        switch self {
        case .caches:
            return library.appendingPathComponent("Caches", isDirectory: true)
        case .logs:
            return library.appendingPathComponent("Logs", isDirectory: true)
        case .largeFiles, .duplicates:
            return home.appendingPathComponent("Downloads", isDirectory: true)
        case .applications:
            return home.appendingPathComponent("Applications", isDirectory: true)
        case .startup:
            return library.appendingPathComponent("LaunchAgents", isDirectory: true)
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

public struct DuplicateGroup: Identifiable, Hashable, Sendable {
    public let id: String
    public let size: Int64
    public let files: [CleanupItem]

    public init(id: String, size: Int64, files: [CleanupItem]) {
        self.id = id
        self.size = size
        self.files = files
    }

    public var potentialSavings: Int64 {
        size * Int64(max(files.count - 1, 0))
    }
}

public struct SystemAnalysis: Sendable {
    public let totalVolumeSize: Int64
    public let freeVolumeSize: Int64
    public let items: [CleanupItem]

    public init(totalVolumeSize: Int64, freeVolumeSize: Int64, items: [CleanupItem]) {
        self.totalVolumeSize = totalVolumeSize
        self.freeVolumeSize = freeVolumeSize
        self.items = items
    }

    public var usedVolumeSize: Int64 {
        max(totalVolumeSize - freeVolumeSize, 0)
    }

    public var cleanableSize: Int64 {
        items.reduce(0) { $0 + $1.size }
    }

    public var itemCount: Int {
        items.count
    }
}

public struct UninstallResult: Sendable {
    public let movedURLs: [URL]
    public let errors: [String]

    public init(movedURLs: [URL], errors: [String]) {
        self.movedURLs = movedURLs
        self.errors = errors
    }
}

public enum CleanupError: Error, LocalizedError, Equatable {
    case directoryNotFound(URL)
    case notADirectory(URL)
    case itemNotFound(URL)
    case unsafeURL(URL)
    case notAnApplication(URL)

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
        case .notAnApplication(let url):
            return "El elemento no es una aplicación válida: \(url.path)"
        }
    }
}
