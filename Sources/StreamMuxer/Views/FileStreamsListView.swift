import SwiftUI

struct FileStreamsListView: View {
    @ObservedObject var viewModel: StreamMuxerViewModel

    var body: some View {
        List {
            ForEach(viewModel.files) { file in
                Section {
                    if file.isProbing {
                        HStack {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Reading streams…")
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    } else if let err = file.probeError {
                        Label(err, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                            .font(.caption)
                    } else {
                        ForEach(file.streams) { stream in
                            StreamRowView(stream: stream, viewModel: viewModel)
                        }
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(file.fileName)
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Button(role: .destructive) {
                                viewModel.removeFile(id: file.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.body)
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.isExporting)
                        }
                        if !file.summaryLine.isEmpty {
                            Text(file.summaryLine)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
    }
}

struct StreamRowView: View {
    let stream: MediaStream
    @ObservedObject var viewModel: StreamMuxerViewModel
    @State private var isExpanded = false

    private var settings: StreamSettings {
        viewModel.settings(for: stream)
    }

    private var availableDispositions: [StreamDisposition] {
        let canTranscode = viewModel.capabilities != nil
            && (stream.type == .video || stream.type == .audio)
        return canTranscode ? StreamDisposition.allCases : [.copy, .discard]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                dispositionPicker
                    .frame(width: 118)
                VStack(alignment: .leading, spacing: 2) {
                    Text(stream.displayLabel)
                        .font(.system(.body, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if !stream.detailLine.isEmpty {
                        Text(stream.detailLine)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                Spacer()
                dispositionBadges
                if !stream.expandedDetailRows.isEmpty {
                    Button {
                        withAnimation { isExpanded.toggle() }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            if isExpanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(stream.expandedDetailRows.enumerated()), id: \.offset) { _, row in
                        Text(row)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.tail)
                    }
                }
                .padding(.leading, 128)
            }
            if settings.disposition == .transcode {
                transcodeOptions
                    .padding(.leading, 128)
            }
            if settings.disposition == .copy,
               let note = FFmpegCommandBuilder.compatibilityNote(for: stream, format: viewModel.exportFormat) {
                Label(note, systemImage: "info.circle")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .padding(.leading, 128)
            }
        }
        .padding(.vertical, 4)
        .opacity(settings.disposition == .discard ? 0.45 : 1)
    }

    private var dispositionPicker: some View {
        Picker("", selection: Binding(
            get: { settings.disposition },
            set: { viewModel.setDisposition($0, for: stream) }
        )) {
            ForEach(availableDispositions) { disposition in
                Text(disposition.displayName).tag(disposition)
            }
        }
        .pickerStyle(.menu)
        .controlSize(.small)
        .labelsHidden()
        .disabled(viewModel.isExporting)
    }

    @ViewBuilder
    private var dispositionBadges: some View {
        if stream.isDefault {
            badge("default")
        }
        if stream.isForced {
            badge("forced")
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
            .foregroundStyle(Color.accentColor)
    }

    @ViewBuilder
    private var transcodeOptions: some View {
        if stream.type == .video {
            videoTranscodeOptions
        } else if stream.type == .audio {
            audioTranscodeOptions
        }
    }

    // MARK: - Video options

    @ViewBuilder
    private var videoTranscodeOptions: some View {
        if let capabilities = viewModel.capabilities, let options = settings.video {
            let currentEncoder = VideoEncoderInfo.known(id: options.encoderId)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    Picker("Codec", selection: videoFamilyBinding) {
                        ForEach(capabilities.availableVideoFamilies) { family in
                            Text(family.displayName).tag(family)
                        }
                    }
                    .fixedSize()
                    Picker("Encoder", selection: videoEncoderBinding) {
                        ForEach(capabilities.videoEncoders(for: currentEncoder?.family ?? .hevc)) { encoder in
                            Text(encoder.displayName).tag(encoder.id)
                        }
                    }
                    .fixedSize()
                }
                HStack(spacing: 12) {
                    Picker("Quality", selection: videoQualityBinding) {
                        ForEach(QualityLevel.allCases) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                    .fixedSize()
                    if currentEncoder?.supportsSpeedPreset == true {
                        Picker("Speed", selection: videoPresetBinding) {
                            ForEach(SpeedPreset.allCases) { preset in
                                Text(preset.displayName).tag(preset)
                            }
                        }
                        .fixedSize()
                    }
                }
            }
            .controlSize(.small)
            .font(.caption)
            .disabled(viewModel.isExporting)
        }
    }

    private var videoFamilyBinding: Binding<VideoCodecFamily> {
        Binding(
            get: {
                guard let id = settings.video?.encoderId,
                      let info = VideoEncoderInfo.known(id: id) else { return .hevc }
                return info.family
            },
            set: { newFamily in
                guard let capabilities = viewModel.capabilities,
                      let encoder = capabilities.videoEncoders(for: newFamily).first else { return }
                viewModel.updateSettings(for: stream.id) { $0.video?.encoderId = encoder.id }
            }
        )
    }

    private var videoEncoderBinding: Binding<String> {
        Binding(
            get: { settings.video?.encoderId ?? "" },
            set: { newId in
                viewModel.updateSettings(for: stream.id) { $0.video?.encoderId = newId }
            }
        )
    }

    private var videoQualityBinding: Binding<QualityLevel> {
        Binding(
            get: { settings.video?.quality ?? .balanced },
            set: { newValue in
                viewModel.updateSettings(for: stream.id) { $0.video?.quality = newValue }
            }
        )
    }

    private var videoPresetBinding: Binding<SpeedPreset> {
        Binding(
            get: { settings.video?.preset ?? .balanced },
            set: { newValue in
                viewModel.updateSettings(for: stream.id) { $0.video?.preset = newValue }
            }
        )
    }

    // MARK: - Audio options

    @ViewBuilder
    private var audioTranscodeOptions: some View {
        if let capabilities = viewModel.capabilities, let options = settings.audio {
            let currentEncoder = AudioEncoderInfo.known(id: options.encoderId)
            HStack(spacing: 12) {
                Picker("Codec", selection: audioEncoderBinding) {
                    ForEach(capabilities.availableAudioEncoders) { encoder in
                        Text(encoder.displayName).tag(encoder.id)
                    }
                }
                .fixedSize()
                if let currentEncoder, currentEncoder.supportsBitrate {
                    Picker("Bitrate", selection: audioBitrateBinding) {
                        ForEach(currentEncoder.bitrateOptionsKbps, id: \.self) { kbps in
                            Text("\(kbps) kbps").tag(kbps)
                        }
                    }
                    .fixedSize()
                }
            }
            .controlSize(.small)
            .font(.caption)
            .disabled(viewModel.isExporting)
        }
    }

    private var audioEncoderBinding: Binding<String> {
        Binding(
            get: { settings.audio?.encoderId ?? "" },
            set: { newId in
                let encoder = AudioEncoderInfo.known(id: newId)
                viewModel.updateSettings(for: stream.id) {
                    $0.audio?.encoderId = newId
                    $0.audio?.bitrateKbps = encoder?.defaultBitrateKbps
                }
            }
        )
    }

    private var audioBitrateBinding: Binding<Int> {
        Binding(
            get: {
                settings.audio?.bitrateKbps
                    ?? AudioEncoderInfo.known(id: settings.audio?.encoderId ?? "")?.defaultBitrateKbps
                    ?? 192
            },
            set: { newValue in
                viewModel.updateSettings(for: stream.id) { $0.audio?.bitrateKbps = newValue }
            }
        )
    }
}
