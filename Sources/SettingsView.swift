import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @Environment(\.dismiss) var dismiss
    @State private var selectedTab: APIChainSlot = .volumeUp
    @State private var testStatus: String = ""
    @State private var isTesting: Bool = false
    
    private var activeBinding: Binding<ChainConfiguration> {
        selectedTab == .volumeUp ? $settings.volumeUpConfig : $settings.volumeDownConfig
    }
    
    var body: some View {
        NavigationView {
            Form {
                // CHAIN SELECTOR (VOLUME UP vs VOLUME DOWN)
                Section(header: Text("Select Hardware Button API Chain")) {
                    Picker("Configure Chain", selection: $selectedTab) {
                        ForEach(APIChainSlot.allCases) { slot in
                            Text(slot.rawValue).tag(slot)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: selectedTab) { _ in
                        testStatus = ""
                    }
                    
                    Text(selectedTab == .volumeUp
                         ? "Volume Up photos will route strictly to Chain A."
                         : "Volume Down photos will route strictly to Chain B (Backup/Failover).")
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
                
                // CHAIN SPECIFIC: API PROVIDER
                Section(header: Text("1. [\(selectedTab.shortLabel)] API Provider & Keys")) {
                    Picker("Provider", selection: Binding(
                        get: { activeBinding.wrappedValue.provider },
                        set: { newProvider in
                            activeBinding.wrappedValue.provider = newProvider
                            activeBinding.wrappedValue.apiBaseURL = newProvider.defaultURL
                            activeBinding.wrappedValue.modelName = newProvider.defaultModel
                        }
                    )) {
                        ForEach(APIProvider.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("API Endpoint URL").font(.caption).foregroundColor(.secondary)
                        TextField("https://...", text: activeBinding.apiBaseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.footnote, design: .monospaced))
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("API Key").font(.caption).foregroundColor(.secondary)
                        SecureField("sk-... / AIza...", text: activeBinding.apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Model Name").font(.caption).foregroundColor(.secondary)
                        TextField("gpt-4o / gemini-2.5-flash", text: activeBinding.modelName)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.footnote, design: .monospaced))
                    }
                }
                
                // CHAIN SPECIFIC: PROMPTS
                Section(header: Text("2. [\(selectedTab.shortLabel)] Prompts (Image & Text)")) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("System Prompt").font(.caption).foregroundColor(.secondary)
                        TextEditor(text: activeBinding.systemPrompt)
                            .frame(height: 60)
                            .font(.footnote)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Image Analysis Prompt (Sent with Merged Photo)").font(.caption).foregroundColor(.secondary)
                        TextEditor(text: activeBinding.imageUserPrompt)
                            .frame(height: 75)
                            .font(.footnote)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Text-Only Test Prompt").font(.caption).foregroundColor(.secondary)
                        TextEditor(text: activeBinding.textOnlyPrompt)
                            .frame(height: 50)
                            .font(.footnote)
                    }
                }
                
                // CHAIN SPECIFIC: ANSWER PARSE & ADVANCED PARAMS
                Section(header: Text("3. [\(selectedTab.shortLabel)] Parsing & Parameters")) {
                    Picker("Selection Mode", selection: activeBinding.parseMode) {
                        ForEach(AnswerParseMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                                        // TEMPERATURE TOGGLE & SLIDER
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: activeBinding.isTemperatureEnabled) {
                            Text(activeBinding.wrappedValue.isTemperatureEnabled
                                 ? "Temperature: \(String(format: "%.2f", activeBinding.wrappedValue.temperature))"
                                 : "Temperature: None (Disabled)")
                        }
                        
                        if activeBinding.wrappedValue.isTemperatureEnabled {
                            Slider(value: activeBinding.temperature, in: 0.0...1.5, step: 0.05)
                        }
                    }
                    
                    // TOKEN PARAMETER & 0 - 10,000 INPUT
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Token Limit Parameter")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Picker("Token Limit Mode", selection: activeBinding.tokenLimitMode) {
                            ForEach(TokenLimitMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        
                        if activeBinding.wrappedValue.tokenLimitMode != .none {
                            HStack {
                                Text("Tokens:")
                                TextField("0 - 10000", value: activeBinding.maxTokens, format: .number)
                                    .keyboardType(.numberPad)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 90)
                                Spacer()
                                Stepper("", value: activeBinding.maxTokens, in: 0...10000, step: 50)
                                    .labelsHidden()
                            }
                        }
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Custom Header Key (Optional)").font(.caption).foregroundColor(.secondary)
                        TextField("e.g. X-Custom-Auth", text: activeBinding.customHeaderKey)
                            .textInputAutocapitalization(.never)

                    
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Custom Header Value (Optional)").font(.caption).foregroundColor(.secondary)
                        TextField("Header value", text: activeBinding.customHeaderValue)
                            .textInputAutocapitalization(.never)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Extra JSON Body Fields (Optional)").font(.caption).foregroundColor(.secondary)
                        TextField("{\"seed\": 42}", text: activeBinding.customExtraJSON)

                            .textInputAutocapitalization(.never)
                            .font(.system(.footnote, design: .monospaced))
                    }
                }
                
                // CHAIN SPECIFIC: LIVE TEST
                Section(header: Text("4. Test [\(selectedTab.shortLabel)] Now")) {
                    Button(action: runAPITest) {
                        HStack {
                            Text(isTesting ? "Testing \(selectedTab.shortLabel)..." : "Test \(selectedTab.shortLabel) API & Vibrate")
                            Spacer()
                            if isTesting { ProgressView() }
                        }
                    }
                    .disabled(isTesting)
                    
                    if !testStatus.isEmpty {
                        Text(testStatus)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
                
                // SHARED HARDWARE SETTINGS (VIBRATION, TIMER, STEALTH)
                Section(header: Text("5. Global Vibration & Hardware Settings")) {
                    Picker("Vibration Strength", selection: Binding(
                        get: { settings.intensity },
                        set: { settings.intensity = $0 }
                    )) {
                        ForEach(VibrationIntensity.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    
                    VStack(alignment: .leading) {
                        Text("Gap Between Pulses: \(String(format: "%.2f", settings.vibrationGapSeconds))s")
                        Slider(value: $settings.vibrationGapSeconds, in: 0.25...1.0, step: 0.05)
                    }
                    
                    HStack {
                        Button("A (1x)") {
                            HapticManager.shared.vibrateForAnswer("A", intensity: settings.intensity, gap: settings.vibrationGapSeconds) {}
                        }
                        Spacer()
                        Button("B (2x)") {
                            HapticManager.shared.vibrateForAnswer("B", intensity: settings.intensity, gap: settings.vibrationGapSeconds) {}
                        }
                        Spacer()
                        Button("C (3x)") {
                            HapticManager.shared.vibrateForAnswer("C", intensity: settings.intensity, gap: settings.vibrationGapSeconds) {}
                        }
                        Spacer()
                        Button("D (4x)") {
                            HapticManager.shared.vibrateForAnswer("D", intensity: settings.intensity, gap: settings.vibrationGapSeconds) {}
                        }
                    }
                    .buttonStyle(.bordered)
                    .font(.caption)
                    
                    VStack(alignment: .leading) {
                        Text("Capture Window Timer: \(Int(settings.captureDuration)) seconds")
                        Slider(value: $settings.captureDuration, in: 3...15, step: 1)
                    }
                    
                    VStack(alignment: .leading) {
                        Text("JPEG Quality: \(Int(settings.imageCompression * 100))%")
                        Slider(value: $settings.imageCompression, in: 0.3...1.0, step: 0.05)
                    }
                    
                    Toggle("Stealth Black Screen Mode", isOn: $settings.stealthBlackScreen)
                }
            }
            .navigationTitle("iPipe Dual-Chain Settings")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
    
    private func runAPITest() {
        isTesting = true
        testStatus = "Sending request to \(selectedTab.shortLabel)..."
        let cfg = activeBinding.wrappedValue
        APIService.shared.sendTestTextRequest(config: cfg) { result in
            DispatchQueue.main.async {
                isTesting = false
                switch result {
                case .success(let text):
                    let parsed = HapticManager.shared.parseAnswerLetter(from: text, mode: cfg.parseMode)
                    testStatus = "[\(selectedTab.shortLabel)] Response: \(text) | Parsed: \(parsed ?? "None")"
                    if let letter = parsed {
                        HapticManager.shared.vibrateForAnswer(letter, intensity: settings.intensity, gap: settings.vibrationGapSeconds) {}
                    }
                case .failure(let err):
                    testStatus = "[\(selectedTab.shortLabel)] Error: \(err.localizedDescription)"
                }
            }
        }
    }
}
