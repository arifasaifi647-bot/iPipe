import Foundation
import UIKit

final class APIService {
    static let shared = APIService()
    private init() {}
    
    func sendImagePipeline(base64Image: String, config: ChainConfiguration, completion: @escaping (Result<String, Error>) -> Void) {
        let urlString = config.apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: urlString) else {
            completion(.failure(NSError(domain: "iPipeAPI", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid API URL"])))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 45.0
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let trimmedKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let isGeminiNative = urlString.contains("generativelanguage.googleapis.com")
        
        if !trimmedKey.isEmpty {
            if isGeminiNative {
                request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
            } else {
                request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
            }
        }
        
        if config.provider == .openrouter {
            request.setValue("https://ipipe.local", forHTTPHeaderField: "HTTP-Referer")
            request.setValue("iPipe iOS", forHTTPHeaderField: "X-Title")
        }
        
        let customHKey = config.customHeaderKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let customHVal = config.customHeaderValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !customHKey.isEmpty && !customHVal.isEmpty {
            request.setValue(customHVal, forHTTPHeaderField: customHKey)
        }
        
        var payload: [String: Any] = [:]
        
        if isGeminiNative {
            payload = [
                "systemInstruction": [
                    "parts": [
                        ["text": config.systemPrompt]
                    ]
                ],
                "contents": [
                    [
                        "parts": [
                            ["text": config.imageUserPrompt],
                            [
                                "inline_data": [
                                    "mime_type": "image/jpeg",
                                    "data": base64Image
                                ]
                            ]
                        ]
                    ]
                ],
                "generationConfig": [
                    "maxOutputTokens": config.maxTokens
                ]
            ]
            
            if config.isTemperatureEnabled, var genConfig = payload["generationConfig"] as? [String: Any] {
                genConfig["temperature"] = config.temperature
                genConfig["topP"] = config.topP
                payload["generationConfig"] = genConfig
            }
        } else {
            payload = [
                "model": config.modelName.trimmingCharacters(in: .whitespacesAndNewlines),
                "messages": [
                    [
                        "role": "system",
                        "content": config.systemPrompt
                    ],
                    [
                        "role": "user",
                        "content": [
                            [
                                "type": "text",
                                "text": config.imageUserPrompt
                            ],
                            [
                                "type": "image_url",
                                "image_url": [
                                    "url": "data:image/jpeg;base64,\(base64Image)",
                                    "detail": "high"
                                ]
                            ]
                        ]
                    ]
                ]
            ]
            switch config.tokenLimitMode {
            case .maxTokens:
                payload["max_tokens"] = config.maxTokens
            case .maxCompletionTokens:
                payload["max_completion_tokens"] = config.maxTokens
            case .none:
                break
            }
            if config.isTemperatureEnabled {
                payload["temperature"] = config.temperature
                payload["top_p"] = config.topP
            }
        }
        
        if !config.customExtraJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let extraData = config.customExtraJSON.data(using: .utf8),
           let extraDict = try? JSONSerialization.jsonObject(with: extraData) as? [String: Any] {
            for (k, v) in extraDict {
                payload[k] = v
            }
        }
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])
        } catch {
            completion(.failure(error))
            return
        }
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let data = data else {
                completion(.failure(NSError(domain: "iPipeAPI", code: -2, userInfo: [NSLocalizedDescriptionKey: "Empty response from server"])))
                return
            }
            
            if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
                let rawErr = String(data: data, encoding: .utf8) ?? "HTTP \(httpResponse.statusCode)"
                completion(.failure(NSError(domain: "iPipeAPI", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: rawErr])))
                return
            }
            
            if let extracted = self.extractTextFromResponse(data: data), !extracted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                self.saveResponseToFile(text: extracted, model: config.modelName)
                completion(.success(extracted))
            } else {

                let raw = String(data: data, encoding: .utf8) ?? "Unparseable response"
                completion(.failure(NSError(domain: "iPipeAPI", code: -3, userInfo: [NSLocalizedDescriptionKey: raw])))
            }
        }.resume()
    }
    
    func sendTestTextRequest(config: ChainConfiguration, completion: @escaping (Result<String, Error>) -> Void) {
        let urlString = config.apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: urlString) else {
            completion(.failure(NSError(domain: "iPipeAPI", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid API URL"])))
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30.0
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let trimmedKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let isGeminiNative = urlString.contains("generativelanguage.googleapis.com")
        if !trimmedKey.isEmpty {
            if isGeminiNative {
                request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
            } else {
                request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
            }
        }
        
        if config.provider == .openrouter {
            request.setValue("https://ipipe.local", forHTTPHeaderField: "HTTP-Referer")
            request.setValue("iPipe iOS", forHTTPHeaderField: "X-Title")
        }
        
        let customHKey = config.customHeaderKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let customHVal = config.customHeaderValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !customHKey.isEmpty && !customHVal.isEmpty {
            request.setValue(customHVal, forHTTPHeaderField: customHKey)
        }
        
        var payload: [String: Any] = [:]
        if isGeminiNative {
            payload = [
                "systemInstruction": [
                    "parts": [
                        ["text": config.systemPrompt]
                    ]
                ],
                "contents": [["parts": [["text": config.textOnlyPrompt]]]],
                "generationConfig": [
                    "maxOutputTokens": config.maxTokens
                ]
            ]
            if config.isTemperatureEnabled, var genConfig = payload["generationConfig"] as? [String: Any] {
                genConfig["temperature"] = config.temperature
                genConfig["topP"] = config.topP
                payload["generationConfig"] = genConfig
            }
        } else {
            payload = [
                "model": config.modelName.trimmingCharacters(in: .whitespacesAndNewlines),
                "messages": [
                    ["role": "system", "content": config.systemPrompt],
                    ["role": "user", "content": config.textOnlyPrompt]
                ]
            ]
            switch config.tokenLimitMode {
            case .maxTokens:
                payload["max_tokens"] = config.maxTokens
            case .maxCompletionTokens:
                payload["max_completion_tokens"] = config.maxTokens
            case .none:
                break
            }
            if config.isTemperatureEnabled {
                payload["temperature"] = config.temperature
                payload["top_p"] = config.topP
            }
        }
        
        if !config.customExtraJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let extraData = config.customExtraJSON.data(using: .utf8),
           let extraDict = try? JSONSerialization.jsonObject(with: extraData) as? [String: Any] {
            for (k, v) in extraDict {
                payload[k] = v
            }
        }
        
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
                let rawErr = data.flatMap { String(data: $0, encoding: .utf8) } ?? "HTTP \(httpResponse.statusCode)"
                completion(.failure(NSError(domain: "iPipeAPI", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: rawErr])))
                return
            }
            guard let data = data,
                  let text = self.extractTextFromResponse(data: data),
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                let raw = data.flatMap { String(data: $0, encoding: .utf8) } ?? "No response"
                completion(.failure(NSError(domain: "iPipeAPI", code: -4, userInfo: [NSLocalizedDescriptionKey: raw])))
                return
            }

            self.saveResponseToFile(text: text, model: config.modelName)
            completion(.success(text))
        }.resume()
    }
    
    private func extractTextFromResponse(data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return String(data: data, encoding: .utf8)
        }
        if let choices = json["choices"] as? [[String: Any]],
           let first = choices.first,
           let message = first["message"] as? [String: Any],
           let content = message["content"] as? String {
            return content
        }
        if let candidates = json["candidates"] as? [[String: Any]],
           let first = candidates.first,
           let content = first["content"] as? [String: Any],
           let parts = content["parts"] as? [[String: Any]],
           let text = parts.first?["text"] as? String {
            return text
        }
        if let answer = json["answer"] as? String {
            return answer
        }
        return nil
    }
        
    private func saveResponseToFile(text: String, model: String) {
        guard let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let fileURL = documentsDirectory.appendingPathComponent("api_responses.txt")
        
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let timestamp = formatter.string(from: Date())
        let entry = "[\(timestamp)] (\(model))\n\(text)\n----------------------------------------\n"
        
        if let data = entry.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                if let fileHandle = try? FileHandle(forWritingTo: fileURL) {
                    fileHandle.seekToEndOfFile()
                    fileHandle.write(data)
                    fileHandle.closeFile()
                }
            } else {
                try? data.write(to: fileURL, options: .atomic)
            }
        }
    }

}
