import AppKit
import SwiftUI

enum AppSection: String, CaseIterable, Identifiable {
    case cleaning = "Limpieza"
    case analysis = "Análisis"
    case duplicates = "Duplicados"
    case performance = "Rendimiento"

    var id: String {
        rawValue
    }
}

@MainActor
struct ContentView: View {
    @State private var selectedSection: AppSection = .cleaning

    var body: some View {
        VStack(spacing: 16) {
            header
            Picker("Sección", selection: $selectedSection) {
                ForEach(AppSection.allCases) { section in
                    Text(section.rawValue).tag(section)
                }
            }
            .pickerStyle(.segmented)
            currentView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(24)
        .frame(minWidth: 820, minHeight: 600)
        .background(Color(NSColor.windowBackgroundColor))
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Limpia Local")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text("Limpieza segura y local en tu Mac")
                    .foregroundColor(.secondary)
            }
            Spacer()
            Label("Solo en tu Mac", systemImage: "lock.shield")
                .font(.caption)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.gray.opacity(0.12), in: Capsule())
        }
    }

    @ViewBuilder
    private var currentView: some View {
        if selectedSection == .cleaning {
            CleaningView()
        } else if selectedSection == .analysis {
            AnalysisView()
        } else if selectedSection == .duplicates {
            DuplicatesView()
        } else {
            PerformanceView()
        }
    }
}
