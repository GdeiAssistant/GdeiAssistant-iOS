import SwiftUI

enum ProfileEditorField: String, Identifiable {
    case nickname, birthday, college, major, grade, bio
    var id: String { rawValue }

    var title: String {
        switch self {
        case .nickname: return localizedString("profile.nickname")
        case .birthday: return localizedString("profile.birthday")
        case .college: return localizedString("profile.faculty")
        case .major: return localizedString("profile.major")
        case .grade: return localizedString("profile.enrollment")
        case .bio: return localizedString("profile.bio")
        }
    }

    var needsManualSave: Bool {
        self == .nickname || self == .birthday || self == .bio
    }
}

enum ProfileLocationPickerField: String, Identifiable {
    case location
    case hometown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .location: return localizedString("profile.selectCountry")
        case .hometown: return localizedString("profile.selectHometown")
        }
    }
}

struct ProfileFieldEditorSheet: View {
    let field: ProfileEditorField
    @ObservedObject var viewModel: ProfileViewModel
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var selectedDate = Date()
    @State private var hadExistingBirthday = false
    @State private var didChangeBirthdaySelection = false
    @State private var didRequestBirthdayClear = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                switch field {
                case .nickname:
                    Section {
                        TextField(localizedString("profile.nicknamePlaceholder"), text: $text)
                    } header: {
                        Text(localizedString("profile.nickname"))
                    }

                case .birthday:
                    Section {
                        DatePicker("", selection: $selectedDate, in: ...Date(), displayedComponents: .date)
                            .labelsHidden()
                            .datePickerStyle(.wheel)
                            .onChange(of: selectedDate) { _, _ in
                                didChangeBirthdaySelection = true
                                didRequestBirthdayClear = false
                            }
                        Button(localizedString("profile.clearBirthday"), role: .destructive) {
                            didRequestBirthdayClear = true
                            Task { await save() }
                        }
                    } header: {
                        Text(localizedString("profile.birthday"))
                    }

                case .college:
                    Section {
                        ForEach(viewModel.facultyOptions) { option in
                            Button {
                                viewModel.selectFaculty(code: option.code)
                                Task { await save() }
                            } label: {
                                HStack {
                                    Text(viewModel.facultyDisplayName(for: option.code, localeIdentifier: locale.identifier))
                                        .foregroundStyle(DSColor.title)
                                    Spacer()
                                    if viewModel.facultyCode == option.code {
                                        Image(systemName: "checkmark").foregroundStyle(DSColor.primary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text(localizedString("profile.faculty"))
                    }

                case .major:
                    Section {
                        if !viewModel.canSelectMajor {
                            Text(localizedString("profile.selectFacultyFirst"))
                                .foregroundStyle(DSColor.subtitle)
                        } else {
                            ForEach(viewModel.majorOptions) { option in
                                Button {
                                    viewModel.selectMajor(code: option.code)
                                    Task { await save() }
                                } label: {
                                    HStack {
                                        Text(viewModel.majorDisplayName(for: option.code, localeIdentifier: locale.identifier))
                                            .foregroundStyle(DSColor.title)
                                        Spacer()
                                        if (viewModel.majorCode ?? ProfileViewModel.unselectedMajorCode) == option.code {
                                            Image(systemName: "checkmark").foregroundStyle(DSColor.primary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } header: {
                        Text(localizedString("profile.major"))
                    }

                case .grade:
                    Section {
                        ForEach(viewModel.enrollmentOptions, id: \.self) { option in
                            Button {
                                viewModel.selectEnrollment(option)
                                Task { await save() }
                            } label: {
                                HStack {
                                    Text(viewModel.enrollmentDisplayName(for: option, localeIdentifier: locale.identifier))
                                        .foregroundStyle(DSColor.title)
                                    Spacer()
                                    if viewModel.isEnrollmentOptionSelected(option) {
                                        Image(systemName: "checkmark").foregroundStyle(DSColor.primary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text(localizedString("profile.enrollment"))
                    }

                case .bio:
                    Section {
                        TextField(localizedString("profile.bioPlaceholder"), text: $text, axis: .vertical)
                            .lineLimit(4...8)
                    } header: {
                        Text(localizedString("profile.bio"))
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(DSColor.danger)
                            .font(.footnote)
                    }
                }
            }
            .dsListBackground()
            .navigationTitle(field.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(localizedString("common.cancel")) { dismiss() }
                }
                if field.needsManualSave {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(isSaving ? localizedString("common.saving") : localizedString("common.save")) {
                            Task { await save() }
                        }
                        .disabled(isSaving)
                        .fontWeight(.semibold)
                    }
                }
            }
            .onAppear { syncInitialValues() }
        }
    }

    private func syncInitialValues() {
        switch field {
        case .nickname:
            text = viewModel.nickname
        case .birthday:
            hadExistingBirthday = !FormValidationSupport.trimmed(viewModel.birthday).isEmpty
            didChangeBirthdaySelection = false
            selectedDate = viewModel.birthdayDate
            didRequestBirthdayClear = false
        case .bio:
            text = viewModel.bio
        default:
            break
        }
    }

    private func save() async {
        switch field {
        case .nickname:
            viewModel.nickname = text
        case .birthday:
            viewModel.applyBirthdayEditorChange(
                selectedDate: selectedDate,
                hadExistingBirthday: hadExistingBirthday,
                didChangeSelection: didChangeBirthdaySelection,
                didRequestClear: didRequestBirthdayClear
            )
        case .bio:
            viewModel.bio = text
        default:
            break
        }

        isSaving = true
        errorMessage = nil
        let result = ProfileSaveResult.from(
            didSave: await viewModel.saveProfile(),
            errorMessage: viewModel.saveErrorMessage
        )
        isSaving = false
        switch result {
        case .success:
            dismiss()
        case .failure(let message):
            errorMessage = message
        }
    }
}

struct ProfileLocationPickerSheet: View {
    let title: String
    let regions: [ProfileLocationRegion]
    let currentSelection: ProfileLocationSelection?
    let onConfirm: (ProfileLocationSelection) async -> ProfileSaveResult

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var selectedRegionCode = ""
    @State private var selectedStateCode = ""
    @State private var selectedCityCode = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if localizedRegions.isEmpty {
                    DSEmptyStateView(
                        icon: "globe.asia.australia",
                        category: .life,
                        title: localizedString("profile.noLocationData"),
                        message: localizedString("profile.emptyMsg")
                    )
                } else {
                    Form {
                        Picker(localizedString("profile.regionPicker"), selection: $selectedRegionCode) {
                            ForEach(localizedRegions) { region in
                                Text(region.name).tag(region.code)
                            }
                        }

                        if !currentStates.isEmpty {
                            Picker(localizedString("profile.statePicker"), selection: $selectedStateCode) {
                                ForEach(currentStates) { state in
                                    Text(state.name).tag(state.code)
                                }
                            }
                        }

                        if !currentCities.isEmpty {
                            Picker(localizedString("profile.cityPicker"), selection: $selectedCityCode) {
                                ForEach(currentCities) { city in
                                    Text(city.name).tag(city.code)
                                }
                            }
                        }

                        if let errorMessage {
                            Section {
                                Text(errorMessage)
                                    .foregroundStyle(DSColor.danger)
                                    .font(.footnote)
                            }
                        }
                    }
                    .dsListBackground()
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(localizedString("common.cancel")) { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isSaving ? localizedString("common.saving") : localizedString("profile.confirm")) {
                        guard let selection = selectedLocation else { return }
                        Task { await confirm(selection) }
                    }
                    .disabled(selectedLocation == nil || isSaving)
                    .fontWeight(.semibold)
                }
            }
            .onAppear { syncSelectionIfNeeded() }
            .onChange(of: selectedRegionCode) { _, _ in syncStateAndCity() }
            .onChange(of: selectedStateCode) { _, _ in syncCityIfNeeded() }
        }
    }

    private var localizedRegions: [ProfileLocationRegion] {
        ProfileLocationCatalog.localizing(regions, localeIdentifier: locale.identifier)
    }

    private var currentRegion: ProfileLocationRegion? {
        localizedRegions.first(where: { $0.code == selectedRegionCode }) ?? localizedRegions.first
    }

    private var currentStates: [ProfileLocationState] {
        currentRegion?.states ?? []
    }

    private var currentState: ProfileLocationState? {
        currentStates.first(where: { $0.code == selectedStateCode }) ?? currentStates.first
    }

    private var currentCities: [ProfileLocationCity] {
        currentState?.cities ?? []
    }

    private var currentCity: ProfileLocationCity? {
        currentCities.first(where: { $0.code == selectedCityCode }) ?? currentCities.first
    }

    private var selectedLocation: ProfileLocationSelection? {
        guard let currentRegion else { return nil }
        return ProfileLocationSelection(
            displayName: ProfileFormSupport.makeLocationDisplay(
                region: currentRegion.name,
                state: currentState?.name ?? "",
                city: currentCity?.name ?? "",
                localeIdentifier: locale.identifier
            ),
            regionCode: currentRegion.code,
            stateCode: currentState?.code ?? "",
            cityCode: currentCity?.code ?? ""
        )
    }

    private func syncSelectionIfNeeded() {
        if selectedRegionCode.isEmpty {
            selectedRegionCode = resolvedSelection?.regionCode ?? regions.first?.code ?? ""
        }
        if selectedStateCode.isEmpty {
            selectedStateCode = resolvedSelection?.stateCode ?? ""
        }
        if selectedCityCode.isEmpty {
            selectedCityCode = resolvedSelection?.cityCode ?? ""
        }
        syncStateAndCity()
    }

    private func syncStateAndCity() {
        if !currentStates.contains(where: { $0.code == selectedStateCode }) {
            selectedStateCode = currentStates.first?.code ?? ""
        }
        syncCityIfNeeded()
    }

    private func syncCityIfNeeded() {
        if !currentCities.contains(where: { $0.code == selectedCityCode }) {
            selectedCityCode = currentCities.first?.code ?? ""
        }
    }

    private func confirm(_ selection: ProfileLocationSelection) async {
        isSaving = true
        errorMessage = nil
        let result = await onConfirm(selection)
        isSaving = false

        switch result {
        case .success:
            dismiss()
        case .failure(let message):
            errorMessage = message
        }
    }

    private var resolvedSelection: ProfileLocationSelection? {
        guard let currentSelection else { return nil }
        guard let region = localizedRegions.first(where: { $0.code == currentSelection.regionCode }) else {
            return nil
        }
        if currentSelection.stateCode.isEmpty {
            return currentSelection
        }
        guard let state = region.states.first(where: { $0.code == currentSelection.stateCode }) else {
            return nil
        }
        if currentSelection.cityCode.isEmpty {
            return currentSelection
        }
        guard state.cities.contains(where: { $0.code == currentSelection.cityCode }) else {
            return nil
        }
        return currentSelection
    }
}
