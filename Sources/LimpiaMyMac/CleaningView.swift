import AppKit
import Foundation
import LimpiaMyMacCore
import SwiftUI

@MainActor
struct CleaningView: View {
    @State private var selectedCategory: CleanupCategory = .caches
    @State private var folderURL: URL = CleanupCategory.caches.defaultDirectory
    @State private var items: [CleanupItem] = []
    @State private var selectedIDs: Set<String> = []
    @State private var isScanning = false
    @State private var statusMessage = "Selecciona una carpeta y pulsa Escanear."
    @State private var errorMessage: String?

    private var selectedItems: [CleanupItem] {
        items.filter { selectedIDs.contains($0.id) }
    }

    private var formattedTotalSelectedSize: String {
        let total = selectedItems.reduce(0) { $0 + $1.size }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    private var actionButtonTitle: String {
        selectedCategory == .applications ? "Desinstalar seleccionados" : "Mover a la Papelera"
    }

    private var actionHint: String {
        selectedCategory == .applications
            ? "La app y sus archivos de soporte se moverán a la Papelera"
            : "Los elementos se moverán a la Papelera"
    }

    var body: some View {
        VStack(spacing: 18) {
            categorySelector
            folderRow
            results
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
    }

    private var categorySelector: some View {
        HStack(spacing: 12) {
            ForEach(CleanupCategory.cleaningCategories) { category in
                CategoryCardView(
                    category: category,
                    isSelected: selectedCategory == category,
                    action: { selectCategory(category) }
                )
            }
        }
    }

    private var folderRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder")
                .foregroundColor(.accentColor)
            Text(folderURL.path)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button("Cambiar carpeta") {
                chooseFolder()
            }
            .disabled(isScanning)
        }
        .padding()
        .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Resultados")
                    .font(.headline)
                Spacer()
                if !items.isEmpty {
                    Button("Seleccionar todos") {
                        selectedIDs = Set(items.map(\.id))
                    }
                    Button("Limpiar selección") {
                        selectedIDs = []
                    }
                }
            }

            if isScanning {
                ProgressView("Analizando archivos…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if items.isEmpty {
                Text("Escanea la carpeta para ver elementos aquí.")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(items, id: \.id) { item in
                    CleanupRowView(
                        item: item,
                        isSelected: selectedIDs.contains(item.id),
                        onToggle: { toggleSelection(item.id) }
                    )
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                if !selectedIDs.isEmpty {
                    Text("\(selectedIDs.count) seleccionados · \(formattedTotalSelectedSize)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(.red)
            }
            HStack {
                Button("Escanear carpeta") {
                    scan()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isScanning)
                Button(actionButtonTitle) {
                    performSelectedAction()
                }
                .disabled(selectedIDs.isEmpty || isScanning)
                Spacer()
                Text(actionHint)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private func selectCategory(_ category: CleanupCategory) {
        guard !isScanning else {
            return
        }
        selectedCategory = category
        folderURL = category.defaultDirectory
        items = []
        selectedIDs = []
        errorMessage = nil
        statusMessage = "Carpeta predeterminada para \(category.title.lowercased())."
    }

    private func chooseFolder() {
        guard !isScanning else {
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = folderURL
        panel.title = "Selecciona una carpeta"
        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }
        folderURL = url
        items = []
        selectedIDs = []
        errorMessage = nil
        statusMessage = "Carpeta seleccionada. Pulsa Escanear."
    }

    private func scan() {
        guard !isScanning else {
            return
        }
        isScanning = true
        errorMessage = nil
        selectedIDs = []
        statusMessage = "Analizando \(folderURL.lastPathComponent)…"
        let requestedFolder = folderURL
        let requestedCategory = selectedCategory

        Task {
            let result: AsyncResult<[CleanupItem]> = await Task.detached {
                do {
                    let scanned = try CleanupService.scan(
                        category: requestedCategory,
                        in: requestedFolder
                    )
                    return .success(scanned)
                } catch {
                    return .failure(error.localizedDescription)
                }
            }.value

            isScanning = false
            switch result {
            case .success(let scanned):
                items = scanned
                statusMessage = scanned.isEmpty
                    ? "No se encontraron elementos."
                    : "Se encontraron \(scanned.count) elementos."
            case .failure(let message):
                items = []
                errorMessage = message
                statusMessage = "No se pudo escanear la carpeta."
            }
        }
    }

    private func toggleSelection(_ id: String) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    private func performSelectedAction() {
        if selectedCategory == .applications {
            uninstallSelected()
        } else {
            moveSelectedToTrash()
        }
    }

    private func moveSelectedToTrash() {
        guard !isScanning, !selectedItems.isEmpty else {
            return
        }
        var movedIDs: Set<String> = []
        var errors: [String] = []

        for item in selectedItems {
            do {
                try CleanupService.moveToTrash(item)
                movedIDs.insert(item.id)
            } catch {
                errors.append("\(item.name): \(error.localizedDescription)")
            }
        }

        items.removeAll { movedIDs.contains($0.id) }
        selectedIDs.subtract(movedIDs)
        if errors.isEmpty {
            errorMessage = nil
            statusMessage = "\(movedIDs.count) elementos movidos a la Papelera."
        } else {
            errorMessage = errors.joined(separator: "\n")
            statusMessage = "\(movedIDs.count) movidos; \(errors.count) no se pudieron mover."
        }
    }

    private func uninstallSelected() {
        guard !isScanning, !selectedItems.isEmpty else {
            return
        }
        var uninstalledIDs: Set<String> = []
        var errors: [String] = []
        var supportCount = 0

        for item in selectedItems {
            do {
                let result = try CleanupService.uninstall(item)
                uninstalledIDs.insert(item.id)
                supportCount += result.movedURLs.filter { $0 != item.url }.count
                errors.append(contentsOf: result.errors)
            } catch {
                errors.append("\(item.name): \(error.localizedDescription)")
            }
        }

        items.removeAll { uninstalledIDs.contains($0.id) }
        selectedIDs.subtract(uninstalledIDs)
        if errors.isEmpty {
            errorMessage = nil
            statusMessage = "\(uninstalledIDs.count) apps desinstaladas; \(supportCount) archivos de soporte movidos a la Papelera."
        } else {
            errorMessage = errors.joined(separator: "\n")
            statusMessage = "\(uninstalledIDs.count) apps procesadas; \(errors.count) errores."
        }
    }
}

private struct CategoryCardView: View {
    let category: CleanupCategory
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: category.systemImage)
                    .font(.title2)
                    .foregroundColor(isSelected ? Color.white : Color.accentColor)
                Text(category.title)
                    .font(.headline)
                    .foregroundColor(isSelected ? Color.white : Color.primary)
                Text(category.subtitle)
                    .font(.caption)
                    .multilineTextAlignment(.leading)
                    .foregroundColor(isSelected ? Color.white.opacity(0.82) : Color.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
            .padding(14)
            .background(
                isSelected ? Color.accentColor : Color.gray.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 16)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct CleanupRowView: View {
    let item: CleanupItem
    let isSelected: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? Color.accentColor : Color.secondary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(item.url.path)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Text(item.formattedSize)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }
}

private extension CleanupCategory {
    var systemImage: String {
        switch self {
        case .caches:
            return "arrow.triangle.2.circlepath"
        case .logs:
            return "doc.text"
        case .largeFiles:
            return "folder"
        case .applications:
            return "app"
        case .duplicates:
            return "square.on.square"
        case .startup:
            return "power"
        }
    }

    var subtitle: String {
        switch self {
        case .caches:
            return "Revisa cachés locales"
        case .logs:
            return "Localiza registros antiguos"
        case .largeFiles:
            return "Encuentra archivos pesados"
        case .applications:
            return "Revisa apps instaladas"
        case .duplicates:
            return "Compara archivos por contenido"
        case .startup:
            return "Revisa elementos de inicio"
        }
    }
}
