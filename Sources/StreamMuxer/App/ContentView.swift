import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = StreamMuxerViewModel()
    
    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 0) {
                DropZoneView(onDrop: viewModel.addFiles)
                    .frame(height: 120)
                
                Divider()
                
                FileStreamsListView(
                    files: viewModel.files,
                    selectedStreamIds: $viewModel.selectedStreamIds,
                    onRemoveFile: viewModel.removeFile,
                    onToggleStream: viewModel.toggleStream
                )
                .frame(minHeight: 200)
            }
            .frame(minWidth: 400)
            
            ExportPanelView(
                selectedStreamIds: viewModel.selectedStreamIds,
                selectedFormat: $viewModel.exportFormat,
                outputURL: Binding(
                    get: { viewModel.exportOutputURL },
                    set: { newValue in
                        viewModel.setExportOutputURL(newValue, userInitiated: true)
                    }
                ),
                isExporting: viewModel.isExporting,
                exportProgress: viewModel.exportProgress,
                exportError: viewModel.exportError,
                onExport: viewModel.export,
                selectedStreamCount: viewModel.selectedStreams.count
            )
            .frame(width: 280)
        }
        .alert("Export error", isPresented: $viewModel.showExportError) {
            Button("OK", role: .cancel) { viewModel.exportError = nil }
        } message: {
            if let err = viewModel.exportError {
                Text(err)
            }
        }
    }
}

#Preview {
    ContentView()
        .frame(width: 900, height: 600)
}
