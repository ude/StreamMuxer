import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ExportPanelView: View {
    @ObservedObject var viewModel: StreamMuxerViewModel
    @State private var manualOutputPath: String = ""
    @State private var showCommandPreview = false

    private var outputURL: URL? {
        viewModel.exportOutputURL
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Export")
                    .font(.headline)

                Text("\(viewModel.includedStreams.count) stream(s) included")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("Format", selection: $viewModel.exportFormat) {
                    ForEach(OutputFormat.allCases, id: \.self) { format in
                        Text(format.rawValue).tag(format)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(viewModel.isExporting)

                outputSection

                if let issue = viewModel.configurationIssue {
                    Label(issue, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if let preview = viewModel.commandPreview {
                    commandPreviewSection(preview)
                }

                if viewModel.isExporting {
                    progressSection
                }

                if let status = viewModel.statusMessage, !viewModel.isExporting {
                    Label(status, systemImage: "checkmark.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if viewModel.ffmpegLog != nil, !viewModel.isExporting {
                    Button("Show FFmpeg Log") {
                        viewModel.showLog = true
                    }
                    .controlSize(.small)
                }

                Spacer(minLength: 8)

                exportButton

                ffmpegInfoFooter
            }
            .padding()
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear {
            manualOutputPath = outputURL?.path ?? ""
        }
        .onChange(of: viewModel.exportOutputURL) { newValue in
            manualOutputPath = newValue?.path ?? ""
        }
    }

    // MARK: - Output

    private var outputSection: some View {
        VStack(alignment: .leading, spacing: 8) {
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
                .disabled(viewModel.isExporting)
                .onSubmit { applyManualOutputPath() }

            HStack {
                Button("Use typed path") {
                    applyManualOutputPath()
                }
                .disabled(viewModel.isExporting || manualOutputPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("Choose…") {
                    chooseOutputFile()
                }
                .disabled(viewModel.isExporting)
            }
            .controlSize(.small)
        }
    }

    // MARK: - Command preview

    private func commandPreviewSection(_ preview: String) -> some View {
        DisclosureGroup("FFmpeg command", isExpanded: $showCommandPreview) {
            VStack(alignment: .trailing, spacing: 4) {
                ScrollView([.vertical, .horizontal]) {
                    Text(preview)
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 140)
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(preview.replacingOccurrences(of: " \\\n  ", with: " "), forType: .string)
                }
                .controlSize(.small)
            }
        }
        .font(.subheadline)
    }

    // MARK: - Progress

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            let progress = viewModel.exportProgress
            if let fraction = progress?.fraction {
                ProgressView(value: fraction, total: 1)
                Text("Encoding… \(Int(fraction * 100))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
                Text("Encoding…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let progress {
                if let out = progress.outTimeSeconds, let total = progress.totalDurationSeconds {
                    Text("\(TimeFormat.hms(out)) / \(TimeFormat.hms(total))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    if let speed = progress.speed {
                        Text(String(format: "%.2gx", speed))
                    }
                    if let fps = progress.fps, fps > 0 {
                        Text(String(format: "%.0f fps", fps))
                    }
                    if let eta = progress.etaSeconds {
                        Text("ETA \(TimeFormat.brief(eta))")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            Button("Cancel") {
                viewModel.cancelExport()
            }
            .controlSize(.small)
        }
    }

    // MARK: - Export button

    private var exportButton: some View {
        Button {
            viewModel.export()
        } label: {
            Text(viewModel.isExporting ? "Exporting…" : "Export")
                .frame(maxWidth: .infinity)
        }
        .disabled(!viewModel.canExport)
        .buttonStyle(.borderedProminent)
    }

    // MARK: - FFmpeg info

    @ViewBuilder
    private var ffmpegInfoFooter: some View {
        Divider()
        if let capabilities = viewModel.capabilities {
            VStack(alignment: .leading, spacing: 2) {
                Text("FFmpeg \(capabilities.shortVersion)\(capabilities.hasVideoToolbox ? " · VideoToolbox" : "")")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(capabilities.ffmpegPath)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("\(capabilities.availableVideoEncoders.count) video / \(capabilities.availableAudioEncoders.count) audio encoders usable")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                tempDirectoryInfo
            }
        } else if let error = viewModel.capabilitiesError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .font(.caption2)
                .foregroundStyle(.red)
        } else {
            HStack(spacing: 6) {
                ProgressView()
                    .scaleEffect(0.5)
                Text("Checking FFmpeg…")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var tempDirectoryInfo: some View {
        if let status = viewModel.tempDirectoryStatus {
            HStack(spacing: 4) {
                Text("Temp: \(status.path) (\(status.source.displayName))")
                    .font(.caption2)
                    .foregroundStyle(status.warning == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Color.orange))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Button("Change…") {
                    TempDirectoryPicker.present { url in
                        viewModel.chooseTempDirectory(url)
                    }
                }
                .buttonStyle(.link)
                .font(.caption2)
                if status.source == .userChosen {
                    Button("Reset") {
                        viewModel.resetTempDirectory()
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                }
            }
        }
    }

    // MARK: - Actions

    private func chooseOutputFile() {
        let panel = NSSavePanel()
        switch viewModel.exportFormat {
        case .mp4:
            panel.allowedContentTypes = [.mpeg4Movie]
        case .mov:
            panel.allowedContentTypes = [.quickTimeMovie]
        case .mkv:
            panel.allowedContentTypes = [UTType(filenameExtension: "mkv") ?? .data]
        }
        panel.canSelectHiddenExtension = true
        panel.isExtensionHidden = false
        panel.showsTagField = false
        panel.nameFieldStringValue = outputURL?.lastPathComponent ?? "output.\(viewModel.exportFormat.fileExtension)"
        panel.canCreateDirectories = true
        if let current = outputURL {
            panel.directoryURL = current.deletingLastPathComponent()
        }
        if let window = NSApplication.shared.keyWindow {
            panel.beginSheetModal(for: window) { response in
                if response == .OK, let url = panel.url {
                    viewModel.setExportOutputURL(url, userInitiated: true)
                }
            }
        } else if panel.runModal() == .OK, let url = panel.url {
            viewModel.setExportOutputURL(url, userInitiated: true)
        }
    }

    private func applyManualOutputPath() {
        let trimmed = manualOutputPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let expanded = (trimmed as NSString).expandingTildeInPath
        viewModel.setExportOutputURL(URL(fileURLWithPath: expanded), userInitiated: true)
    }
}
