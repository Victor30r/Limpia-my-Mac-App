import Foundation
import LimpiaMyMacCore
import SwiftUI

@MainActor
struct AnalysisView: View {
    @State private var analysis: SystemAnalysis?
    @State private var isScanning = false
    @State private var statusMessage = "Analiza el volumen y las ubicaciones predeterminadas."
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Análisis completo")
                    .font(.title2)
                    .fontWeight(.semibold)
                Text("Volumen, espacio ocupado y elementos limpiables")
                    .foregroundColor(.secondary)
            }

            HStack {
                Button("Analizar sistema") {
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
                Text("\(analysis.itemCount) elementos limpiables detectados en cachés, registros, descargas y aplicaciones.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(.red)
            }
            Text(statusMessage)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer(minLength: 0)
        }
    }

    private func scan() {
        guard !isScanning else {
            return
        }
        isScanning = true
        errorMessage = nil
        statusMessage = "Analizando el sistema…"

        Task {
            let result: AsyncResult<SystemAnalysis> = await Task.detached {
                do {
                    return .success(try CleanupService.analyzeSystem())
                } catch {
                    return .failure(error.localizedDescription)
                }
            }.value

            isScanning = false
            switch result {
            case .success(let scannedAnalysis):
                analysis = scannedAnalysis
                statusMessage = "Análisis completado."
            case .failure(let message):
                errorMessage = message
                statusMessage = "No se pudo completar el análisis."
            }
        }
    }
}

struct StatisticCardView: View {
    let title: String
    let value: Int64
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundColor(.accentColor)
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(formattedValue)
                .font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var formattedValue: String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
}
