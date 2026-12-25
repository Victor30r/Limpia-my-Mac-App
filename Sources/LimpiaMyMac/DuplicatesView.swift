import AppKit
import Foundation
import LimpiaMyMacCore
import SwiftUI

@MainActor
struct DuplicatesView: View {
    @State private var folderURL: URL = CleanupCategory.duplicates.defaultDirectory
    @State private var groups: [DuplicateGroup] = []
    @State private var selectedIDs: Set<String> = []
    @State private var isScanning = false
    @State private var statusMessage = "Selecciona una carpeta y busca duplicados."
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Archivos duplicados")
                    .font(.title2)
                    .fontWeight(.semibold)
                Text("Compara el contenido de los archivos con el mismo tamaño")
                    .foregroundColor(.secondary)
            }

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

            HStack {
                Button("Buscar duplicados") {
                    scan()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isScanning)
                if isScanning {
                    ProgressView()
                }
                Spacer()
                if !selectedIDs.isEmpty {
                    Button("Limpiar selección") {
                        selectedIDs = []
                    }
                }
            }

            if isScanning {
                ProgressView("Comparando archivos…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if groups.isEmpty {
                Text("No hay grupos de duplicados para mostrar.")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(groups, id: \.id) { group in
                    DuplicateGroupRow(
                        group: group,
                        selectedIDs: selectedIDs,
                        onToggle: toggleSelection
                    )
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(.red)
            }
            HStack {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button("Mover seleccionados a la Papelera") {
                    moveSelectedToTrash()
                }
                .disabled(selectedIDs.isEmpty || isScanning)
            }
        }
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
        groups = []
        selectedIDs = []
        errorMessage = nil
        statusMessage = "Carpeta seleccionada. Busca duplicados."
    }

    private func scan() {
        guard !isScanning else {
            return
        }
        isScanning = true
        errorMessage = nil
        selectedIDs = []
        statusMessage = "Comparando archivos…"
        let requestedFolder = folderURL

        Task {
            let result: AsyncResult<[DuplicateGroup]> = await Task.detached {
                do {
                    return .success(try CleanupService.findDuplicates(in: requestedFolder))
                } catch {
                    return .failure(error.localizedDescription)
                }
            }.value

            isScanning = false
            switch result {
            case .success(let foundGroups):
                groups = foundGroups
                statusMessage = foundGroups.isEmpty
                    ? "No se encontraron duplicados."
                    : "Se encontraron \(foundGroups.count) grupos de duplicados."
            case .failure(let message):
                groups = []
                errorMessage = message
                statusMessage = "No se pudo comparar la carpeta."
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

    private func moveSelectedToTrash() {
        let selectedFiles = groups.flatMap { $0.files }.filter { selectedIDs.contains($0.id) }
        guard !isScanning, !selectedFiles.isEmpty else {
            return
        }
        var movedIDs: Set<String> = []
        var errors: [String] = []

        for file in selectedFiles {
            do {
                try CleanupService.moveToTrash(file)
                movedIDs.insert(file.id)
            } catch {
                errors.append("\(file.name): \(error.localizedDescription)")
            }
        }

        groups = groups.compactMap { group in
            let remainingFiles = group.files.filter { !movedIDs.contains($0.id) }
            guard remainingFiles.count > 1 else {
                return nil
            }
            return DuplicateGroup(
                id: group.id,
                size: group.size,
                files: remainingFiles
            )
        }
        selectedIDs.subtract(movedIDs)
        if errors.isEmpty {
            errorMessage = nil
            statusMessage = "\(movedIDs.count) archivos movidos a la Papelera."
        } else {
            errorMessage = errors.joined(separator: "\n")
            statusMessage = "\(movedIDs.count) movidos; \(errors.count) errores."
        }
    }
}

private struct DuplicateGroupRow: View {
    let group: DuplicateGroup
    let selectedIDs: Set<String>
    let onToggle: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(group.files.count) archivos · \(Self.format(group.size)) cada uno")
                    .font(.headline)
                Spacer()
                Text("Ahorro: \(Self.format(group.potentialSavings))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            ForEach(group.files) { file in
                Button(action: { onToggle(file.id) }) {
                    HStack(spacing: 12) {
                        Image(systemName: selectedIDs.contains(file.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(selectedIDs.contains(file.id) ? Color.accentColor : Color.secondary)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(file.name)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(file.url.path)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Text(file.formattedSize)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8)
    }

    private static func format(_ size: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}
