import Foundation
import LimpiaMyMacCore
import SwiftUI

@MainActor
struct PerformanceView: View {
    @State private var analysis: SystemAnalysis?
    @State private var startupItems: [CleanupItem] = []
    @State private var selectedIDs: Set<String> = []
    @State private var isScanning = false
    @State private var statusMessage = "Actualiza para revisar el volumen y los elementos de inicio."
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Inicio y rendimiento")
                    .font(.title2)
                    .fontWeight(.semibold)
                Text("Estado del volumen, archivos limpiables y elementos de inicio")
                    .foregroundColor(.secondary)
            }

            HStack {
                Button("Actualizar rendimiento") {
                    scan()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isScanning)
                if isScanning {
                    ProgressView()
                }
                Spacer()
            }

            if let analysis {
                HStack(spacing: 12) {
                    StatisticCardView(
                        title: "Ocupado",
                        value: analysis.usedVolumeSize,
                        systemImage: "chart.bar"
                    )
                    StatisticCardView(
                        title: "Libre",
                        value: analysis.freeVolumeSize,
                        systemImage: "internaldrive"
                    )
                    StatisticCardView(
                        title: "Limpiable",
                        value: analysis.cleanableSize,
                        systemImage: "trash"
                    )
                }
            }

            Text("Elementos de inicio")
                .font(.headline)

            if startupItems.isEmpty {
                Text("No hay elementos de inicio para mostrar.")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(startupItems, id: \.id) { item in
                    Button(action: { toggleSelection(item.id) }) {
                        HStack(spacing: 12) {
                            Image(systemName: selectedIDs.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(selectedIDs.contains(item.id) ? Color.accentColor : Color.secondary)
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
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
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
                Button("Desactivar seleccionados") {
                    moveSelectedToTrash()
                }
                .disabled(selectedIDs.isEmpty || isScanning)
            }
            Text("Los archivos .plist de ~/Library/LaunchAgents se moverán a la Papelera para desactivarlos.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private func scan() {
        guard !isScanning else {
            return
        }
        isScanning = true
        errorMessage = nil
        selectedIDs = []
        statusMessage = "Actualizando información del sistema…"
        let startupURL = CleanupCategory.startup.defaultDirectory

        Task {
            let result: AsyncResult<PerformanceSnapshot> = await Task.detached {
                do {
                    let currentAnalysis = try CleanupService.analyzeSystem()
                    let currentStartupItems = (try? CleanupService.scan(
                        category: .startup,
                        in: startupURL
                    )) ?? []
                    return .success(
                        PerformanceSnapshot(
                            analysis: currentAnalysis,
                            startupItems: currentStartupItems
                        )
                    )
                } catch {
                    return .failure(error.localizedDescription)
                }
            }.value

            isScanning = false
            switch result {
            case .success(let snapshot):
                analysis = snapshot.analysis
                startupItems = snapshot.startupItems
                statusMessage = "Información actualizada."
            case .failure(let message):
                errorMessage = message
                statusMessage = "No se pudo actualizar la información."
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
        let selectedItems = startupItems.filter { selectedIDs.contains($0.id) }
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

        startupItems.removeAll { movedIDs.contains($0.id) }
        selectedIDs.subtract(movedIDs)
        if errors.isEmpty {
            errorMessage = nil
            statusMessage = "\(movedIDs.count) elementos de inicio movidos a la Papelera."
        } else {
            errorMessage = errors.joined(separator: "\n")
            statusMessage = "\(movedIDs.count) movidos; \(errors.count) errores."
        }
    }
}

private struct PerformanceSnapshot: Sendable {
    let analysis: SystemAnalysis
    let startupItems: [CleanupItem]
}
