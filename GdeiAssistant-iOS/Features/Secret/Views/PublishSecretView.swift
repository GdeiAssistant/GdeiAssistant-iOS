import SwiftUI
import AVFoundation

struct PublishSecretView: View {
    @ObservedObject var listViewModel: SecretViewModel
    @StateObject private var publishViewModel: PublishSecretViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var recorder: AVAudioRecorder?
    @State private var player: AVAudioPlayer?
    @State private var voiceFileURL: URL?
    @State private var isRecording = false
    @State private var recordingDuration: TimeInterval = 0
    @State private var recordTimer: Timer?

    init(
        listViewModel: SecretViewModel,
        publishViewModel: PublishSecretViewModel
    ) {
        self.listViewModel = listViewModel
        _publishViewModel = StateObject(wrappedValue: publishViewModel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DSPageHeader(
                    eyebrow: localizedString("secret.title"),
                    title: localizedString("secret.publishTitle")
                )

                modeSelector

                VStack(alignment: .leading, spacing: 6) {
                    Text(localizedString("secret.colorPicker"))
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)

                    DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 14, cornerRadius: DSRadius.field) {
                        SecretThemePalette(selectedThemeID: $publishViewModel.selectedThemeID)
                    }
                }

                if publishViewModel.mode == .text {
                    DSFieldBlock(label: localizedString("secret.textTitle")) {
                        TextField(localizedString("secret.textPlaceholder"), text: $publishViewModel.content, axis: .vertical)
                            .lineLimit(5...8)
                    }
                } else {
                    voiceSection
                }

                DSFlatCard(horizontalPadding: 14, verticalPadding: 10, cornerRadius: DSRadius.field) {
                    Toggle(localizedString("secret.autoDelete"), isOn: $publishViewModel.deleteAfter24Hours)
                        .tint(DSColor.primary)
                }

                if let failureMessage = publishViewModel.failureMessage {
                    Text(failureMessage)
                        .font(.footnote)
                        .foregroundStyle(DSColor.danger)
                }

                DSButton(
                    title: localizedString("secret.publish"),
                    isLoading: publishViewModel.submitState.isSubmitting,
                    isDisabled: publishViewModel.submitState.isSubmitting || !canSubmit,
                    cornerRadius: DSRadius.tile
                ) {
                    Task { await publish() }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(localizedString("secret.publishTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await publish() }
                } label: {
                    if publishViewModel.submitState.isSubmitting {
                        ProgressView()
                    } else {
                        Text(localizedString("secret.publish"))
                    }
                }
                .foregroundStyle(DSColor.primary)
                .disabled(publishViewModel.submitState.isSubmitting || !canSubmit)
            }
        }
        .alert(localizedString("secret.notice"), isPresented: Binding(
            get: {
                if case .success = publishViewModel.submitState { return true }
                return false
            },
            set: { isPresented in
                if !isPresented {
                    publishViewModel.submitState = .idle
                }
            }
        )) {
            Button(localizedString("secret.understood")) {
                publishViewModel.submitState = .idle
                dismiss()
            }
        } message: {
            Text(publishViewModel.submitState.message ?? "")
        }
        .onDisappear {
            stopRecording(resetRecorder: true)
            player?.stop()
            player = nil
        }
    }

    private var modeSelector: some View {
        HStack(spacing: DSSpacing.xs) {
            modePill(title: localizedString("secret.modeText"), mode: .text)
            modePill(title: localizedString("secret.modeVoice"), mode: .voice)
            Spacer(minLength: 0)
        }
    }

    private func modePill(title: String, mode: SecretDraftMode) -> some View {
        let isSelected = publishViewModel.mode == mode
        return Button {
            publishViewModel.mode = mode
        } label: {
            Text(title)
                .font(.subheadline.weight(isSelected ? .medium : .regular))
                .foregroundStyle(isSelected ? DSColor.onPrimary : DSColor.subtitle)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    isSelected ? DSColor.primary : DSColor.background,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? DSColor.primary : DSColor.border, lineWidth: 1)
                )
        }
        .buttonStyle(DSPressableButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var voiceSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localizedString("secret.voiceTitle"))
                .font(.footnote)
                .foregroundStyle(DSColor.subtitle)

            DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: 14, cornerRadius: DSRadius.field, spacing: DSSpacing.sm) {
                HStack(spacing: DSSpacing.sm) {
                    Button(isRecording ? localizedString("secret.stopRecording") : localizedString("secret.startRecording")) {
                        Task { await toggleRecording() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(DSColor.primary)

                    if voiceFileURL != nil {
                        Button(player?.isPlaying == true ? localizedString("secret.stopPreview") : localizedString("secret.previewVoice")) {
                            togglePreviewPlayback()
                        }
                        .buttonStyle(.bordered)
                        .tint(DSColor.primary)
                    }
                }

                if isRecording {
                    Label("\(localizedString("secret.recording")) · \(formatDuration(recordingDuration))", systemImage: "waveform.circle")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.primary)
                } else if voiceFileURL != nil {
                    Label("\(localizedString("secret.recorded")) · \(formatDuration(recordingDuration))", systemImage: "checkmark.circle")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.primary)
                } else {
                    Text(localizedString("secret.recordingHint"))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                }
            }

            Text(localizedString("secret.voiceNote"))
                .font(.caption)
                .foregroundStyle(DSColor.subtitle)
        }
    }

    private var canSubmit: Bool {
        switch publishViewModel.mode {
        case .text:
            return publishViewModel.isFormValid
        case .voice:
            return voiceFileURL != nil
        }
    }

    private func publish() async {
        let voiceDraft: SecretVoiceDraft?
        if publishViewModel.mode == .voice {
            guard let voiceFileURL,
                  let data = try? Data(contentsOf: voiceFileURL) else {
                publishViewModel.submitState = .failure(localizedString("secret.noRecording"))
                return
            }
            voiceDraft = SecretVoiceDraft(fileData: data, fileName: voiceFileURL.lastPathComponent, mimeType: "audio/m4a")
        } else {
            voiceDraft = nil
        }

        guard let draft = publishViewModel.buildDraft(voice: voiceDraft) else { return }

        publishViewModel.submitState = .submitting

        do {
            try await listViewModel.publish(draft: draft)
            publishViewModel.submitState = .success(localizedString("secret.published"))
        } catch {
            publishViewModel.submitState = .failure((error as? LocalizedError)?.errorDescription ?? localizedString("secret.publishFailed"))
        }
    }

    private func toggleRecording() async {
        if isRecording {
            stopRecording(resetRecorder: false)
        } else {
            await startRecording()
        }
    }

    private func startRecording() async {
        let granted = await requestMicrophonePermission()
        guard granted else {
            publishViewModel.submitState = .failure(localizedString("secret.micDenied"))
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)

            let url = FileManager.default.temporaryDirectory.appendingPathComponent("secret-voice-\(UUID().uuidString).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.record(forDuration: 60)
            self.recorder = recorder
            self.voiceFileURL = url
            self.recordingDuration = 0
            self.isRecording = true
            self.player?.stop()
            self.player = nil
            self.recordTimer?.invalidate()
            self.recordTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                recordingDuration += 1
                if recordingDuration >= 60 {
                    stopRecording(resetRecorder: false)
                }
            }
        } catch {
            publishViewModel.submitState = .failure(localizedString("secret.recordFailed"))
        }
    }

    private func stopRecording(resetRecorder: Bool) {
        recordTimer?.invalidate()
        recordTimer = nil
        recorder?.stop()
        isRecording = false
        if resetRecorder {
            recorder = nil
        }
    }

    private func togglePreviewPlayback() {
        guard let voiceFileURL else { return }
        if let player, player.isPlaying {
            player.stop()
            self.player = nil
            return
        }
        do {
            let player = try AVAudioPlayer(contentsOf: voiceFileURL)
            player.play()
            self.player = player
        } catch {
            publishViewModel.submitState = .failure(localizedString("secret.previewFailed"))
        }
    }

    private func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            if #available(iOS 17.0, *) {
                AVAudioApplication.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            } else {
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        }
    }

    private func formatDuration(_ value: TimeInterval) -> String {
        let total = Int(value)
        let minute = String(format: "%02d", total / 60)
        let second = String(format: "%02d", total % 60)
        return "\(minute):\(second)"
    }
}

private struct SecretThemePalette: View {
    @Binding var selectedThemeID: Int

    private let columns = Array(repeating: GridItem(.flexible(), spacing: DSSpacing.sm), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: DSSpacing.sm) {
            ForEach(SecretRemoteMapper.themeIDs, id: \.self) { themeID in
                Button {
                    selectedThemeID = themeID
                } label: {
                    Circle()
                        .fill(DSSecretPalette.palette(for: themeID).background)
                        .frame(width: 42, height: 42)
                        .overlay {
                            if selectedThemeID == themeID {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(DSSecretPalette.palette(for: themeID).textColor)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
    }
}
