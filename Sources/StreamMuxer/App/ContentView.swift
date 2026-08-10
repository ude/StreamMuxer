import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel: StreamMuxerViewModel

    @MainActor
    init(viewModel: @autoclosure @escaping @MainActor () -> StreamMuxerViewModel = StreamMuxerViewModel()) {
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error = viewModel.capabilitiesError {
                capabilitiesBanner(error)
                Divider()
            }
            if let warning = viewModel.tempDirectoryStatus?.warning {
                tempDirectoryBanner(warning)
                Divider()
            }
            HSplitView {
                VStack(alignment: .leading, spacing: 0) {
                    DropZoneView(onDrop: viewModel.addFiles)
                        .frame(height: 120)

                    Divider()

                    FileStreamsListView(viewModel: viewModel)
                        .frame(minHeight: 200)
                }
                .frame(minWidth: 440)

                ExportPanelView(viewModel: viewModel)
                    .frame(width: 300)
            }
        }
        .alert("Export error", isPresented: $viewModel.showExportError) {
            Button("OK", role: .cancel) { viewModel.exportError = nil }
            if viewModel.ffmpegLog != nil {
                Button("Show FFmpeg Log") {
                    viewModel.exportError = nil
                    viewModel.showLog = true
                }
            }
        } message: {
            if let err = viewModel.exportError {
                Text(err)
            }
        }
        .sheet(isPresented: $viewModel.showLog) {
            FFmpegLogView(log: viewModel.ffmpegLog ?? "(empty log)")
        }
    }

    private func capabilitiesBanner(_ error: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(error)
                .font(.callout)
            Spacer()
            Button("Retry") {
                Task { await viewModel.checkEnvironment() }
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.red.opacity(0.12))
    }

    private func tempDirectoryBanner(_ warning: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.orange)
            Text(warning)
                .font(.callout)
                .lineLimit(2)
            Spacer()
            Button("Choose…") {
                TempDirectoryPicker.present { url in
                    viewModel.chooseTempDirectory(url)
                }
            }
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.orange.opacity(0.12))
    }
}

enum TempDirectoryPicker {
    @MainActor
    static func present(onPick: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Use as Temp Directory"
        panel.message = "Choose a temporary directory for FFmpeg operations."
        if panel.runModal() == .OK, let url = panel.url {
            onPick(url)
        }
    }
}

struct FFmpegLogView: View {
    let log: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("FFmpeg Log")
                .font(.headline)
            ScrollView([.vertical, .horizontal]) {
                Text(log)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .textBackgroundColor))
            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 640, height: 420)
    }
}
