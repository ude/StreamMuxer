import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ExportPanelView: View {
    let selectedStreamIds: Set<String>
    @Binding var selectedFormat: OutputFormat
    @Binding var outputURL: URL?
    let isExporting: Bool
    let exportProgress: Double?
    let exportError: String?
    let onExport: () -> Void
    let selectedStreamCount: Int
    @State private var manualOutputPath: String = ""
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Export")
                .font(.headline)
            
            Text("\(selectedStreamCount) stream(s) selected")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            Picker("Format", selection: $selectedFormat) {
                ForEach(OutputFormat.allCases, id: \.self) { format in
                    Text(format.rawValue).tag(format)
                }
            }
            .pickerStyle(.segmented)
            
            HStack {
                Text("Output:")
                    .font(.subheadline)
                Spacer()
                if let url = outputURL {
                    Text(url.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                }
            }

            TextField("Write output path…", text: $manualOutputPath)
                .textFieldStyle(.roundedBorder)
                .disabled(isExporting)
                .onSubmit {
                    applyManualOutputPath()
                }

            Button("Use typed path") {
                applyManualOutputPath()
            }
            .disabled(isExporting || manualOutputPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            
            Button("Choose output file…") {
                chooseOutputFile()
            }
            .disabled(isExporting)

            if isExporting {
                VStack(alignment: .leading, spacing: 6) {
                    if let progress = exportProgress {
                        ProgressView(value: progress, total: 1)
                        Text("Exporting… \(Int(progress * 100))%")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                        Text("Exporting…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            
            Spacer()
            
            Button(action: onExport) {
                if isExporting {
                    Text("Exporting…")
                        .frame(maxWidth: .infinity)
                } else {
                    Text("Export")
                        .frame(maxWidth: .infinity)
                }
            }
            .disabled(selectedStreamCount == 0 || outputURL == nil || isExporting)
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear {
            manualOutputPath = outputURL?.path ?? ""
        }
        .onChange(of: outputURL) { newValue in
            manualOutputPath = newValue?.path ?? ""
        }
    }
    
    private func chooseOutputFile() {
        let panel = NSSavePanel()
        if selectedFormat == .mp4 {
            panel.allowedContentTypes = [.mpeg4Movie]
        } else if let mkv = UTType(filenameExtension: "mkv") {
            panel.allowedContentTypes = [mkv]
        } else {
            panel.allowedContentTypes = [.data]
        }
        panel.canSelectHiddenExtension = true
        panel.isExtensionHidden = false
        panel.showsTagField = false
        panel.nameFieldStringValue = outputURL?.lastPathComponent ?? "output.\(selectedFormat.fileExtension)"
        panel.canCreateDirectories = true
        if let current = outputURL {
            panel.directoryURL = current.deletingLastPathComponent()
        }
        if let window = NSApplication.shared.keyWindow {
            panel.beginSheetModal(for: window) { response in
                if response == .OK, let url = panel.url {
                    outputURL = url
                }
            }
        } else if panel.runModal() == .OK, let url = panel.url {
            outputURL = url
        }
    }

    private func applyManualOutputPath() {
        let trimmed = manualOutputPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let expanded = (trimmed as NSString).expandingTildeInPath
        outputURL = URL(fileURLWithPath: expanded)
    }
}
