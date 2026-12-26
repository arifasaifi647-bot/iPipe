import Foundation
import SwiftUI

enum APIChainSlot: String, CaseIterable, Identifiable, Codable {
    case volumeUp = "Volume Up (Chain A)"
    case volumeDown = "Volume Down (Chain B)"
    
    var id: String { self.rawValue }
    
    var shortLabel: String {
        switch self {
        case .volumeUp: return "VOL UP"
        case .volumeDown: return "VOL DOWN"
        }
    }
}

enum APIProvider: String, CaseIterable, Identifiable, Codable {
    case openai = "OpenAI"
    case gemini = "Google Gemini"
    case openrouter = "OpenRouter"
    case groq = "Groq"
    case github = "GitHub Models"
    case custom = "Custom Endpoint"
    
    var id: String { self.rawValue }
    
    var defaultURL: String {
        switch self {
        case .openai:
            return "https://api.openai.com/v1/chat/completions"
        case .gemini:
            return "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"
        case .openrouter:
            return "https://openrouter.ai/api/v1/chat/completions"
        case .groq:
            return "https://api.groq.com/openai/v1/chat/completions"
        case .github:
            return "https://models.inference.ai.azure.com/chat/completions"
        case .custom:
            return "https://your-api-endpoint.com/v1/chat/completions"
        }
    }
    
    var defaultModel: String {
        switch self {
        case .openai:
            return "gpt-4o"
        case .gemini:
            return "gemini-2.5-flash"
        case .openrouter:
            return "openai/gpt-4o"
        case .groq:
            return "llama-3.2-90b-vision-preview"
        case .github:
            return "gpt-4o"
        case .custom:
            return "gpt-4o"
        }
    }
}

enum AnswerParseMode: String, CaseIterable, Identifiable, Codable {
    case onlyLetter = "Only Letter (A, B, C, D)"
    case smartOption = "Smart Option Extractor (Option A/B/C/D)"
    
    var id: String { self.rawValue }
}

enum VibrationIntensity: String, CaseIterable, Identifiable, Codable {
    case light = "Light"
    case medium = "Medium"
    case heavy = "Heavy"
    case rigid = "Rigid (Strongest)"
    
    var id: String { self.rawValue }
}
enum TokenLimitMode: String, CaseIterable, Identifiable, Codable {
    case maxTokens = "max_tokens"
    case maxCompletionTokens = "max_completion_tokens"
    case none = "None"
    
    var id: String { self.rawValue }
}

struct ChainConfiguration: Codable, Equatable {
    var provider: APIProvider
    var apiBaseURL: String
    var apiKey: String
    var modelName: String
    
    var systemPrompt: String
    var imageUserPrompt: String
    var textOnlyPrompt: String
    var isTemperatureEnabled: Bool = true
    var temperature: Double
    var maxTokens: Int
    var tokenLimitMode: TokenLimitMode = .maxTokens

    var topP: Double
    var customHeaderKey: String
    var customHeaderValue: String
    var customExtraJSON: String
    
    var parseMode: AnswerParseMode
    
    static func defaultForVolumeUp() -> ChainConfiguration {
        return ChainConfiguration(
            provider: .openai,
            apiBaseURL: APIProvider.openai.defaultURL,
            apiKey: "",
            modelName: APIProvider.openai.defaultModel,
            systemPrompt: "You are an expert assistant. Analyze the provided image carefully.",
            imageUserPrompt: "Solve the question in the image and reply strictly with the correct option letter: A, B, C, or D.",
            textOnlyPrompt: "Reply strictly with A, B, C, or D.",
            temperature: 0.1,
            isTemperatureEnabled: true,
            maxTokens: 300,
            tokenLimitMode: .maxTokens,
            topP: 1.0,
            customHeaderKey: "",
            customHeaderValue: "",
            customExtraJSON: "",
            parseMode: .smartOption
        )
    }
    
    static func defaultForVolumeDown() -> ChainConfiguration {
        return ChainConfiguration(
            provider: .gemini,
            apiBaseURL: APIProvider.gemini.defaultURL,
            apiKey: "",
            modelName: APIProvider.gemini.defaultModel,
            systemPrompt: "You are an expert assistant. Analyze the provided image carefully.",
            imageUserPrompt: "Solve the question in the image and reply strictly with the correct option letter: A, B, C, or D.",
            textOnlyPrompt: "Reply strictly with A, B, C, or D.",
            temperature: 0.1,
            isTemperatureEnabled: true,
            maxTokens: 300,
            tokenLimitMode: .maxTokens,
            topP: 1.0,
            customHeaderKey: "",
            customHeaderValue: "",
            customExtraJSON: "",
            parseMode: .smartOption
        )
    }
}

class AppSettings: ObservableObject {
    @Published var volumeUpConfig: ChainConfiguration {
        didSet { saveChain(volumeUpConfig, key: "chain_volume_up_v1") }
    }
    @Published var volumeDownConfig: ChainConfiguration {
        didSet { saveChain(volumeDownConfig, key: "chain_volume_down_v1") }
    }
    
    @AppStorage("captureDuration") var captureDuration: Double = 7.0
    @AppStorage("imageCompression") var imageCompression: Double = 0.85
    @AppStorage("zoomFactor") var zoomFactor: Double = 1.0
    @AppStorage("isZoomLocked") var isZoomLocked: Bool = true
    
    @AppStorage("vibrationIntensity") var vibrationIntensityRaw: String = VibrationIntensity.heavy.rawValue
    @AppStorage("vibrationGapSeconds") var vibrationGapSeconds: Double = 0.45
    @AppStorage("stealthBlackScreen") var stealthBlackScreen: Bool = false
    
    var intensity: VibrationIntensity {
        get { VibrationIntensity(rawValue: vibrationIntensityRaw) ?? .heavy }
        set { vibrationIntensityRaw = newValue.rawValue }
    }
    
    init() {
        self.volumeUpConfig = Self.loadChain(key: "chain_volume_up_v1") ?? ChainConfiguration.defaultForVolumeUp()
        self.volumeDownConfig = Self.loadChain(key: "chain_volume_down_v1") ?? ChainConfiguration.defaultForVolumeDown()
    }
    
    func config(for slot: APIChainSlot) -> ChainConfiguration {
        switch slot {
        case .volumeUp: return volumeUpConfig
        case .volumeDown: return volumeDownConfig
        }
    }
    
    private func saveChain(_ config: ChainConfiguration, key: String) {
        if let encoded = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(encoded, forKey: key)
        }
    }
    
    private static func loadChain(key: String) -> ChainConfiguration? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(ChainConfiguration.self, from: data) else {
            return nil
        }
        return decoded
    }
}
