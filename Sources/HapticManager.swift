import Foundation
import UIKit
import AudioToolbox

final class HapticManager {
    static let shared = HapticManager()
    private init() {}
    
    func triggerSinglePulse(intensity: VibrationIntensity) {
        if intensity == .rigid {
            DispatchQueue.main.async {
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            }
            return
        }
        
        let style: UIImpactFeedbackGenerator.FeedbackStyle
        switch intensity {
        case .light: style = .light
        case .medium: style = .medium
        case .heavy: style = .heavy
        case .rigid: style = .rigid
        }
        
        DispatchQueue.global(qos: .userInitiated).async {
            for _ in 0..<4 {
                DispatchQueue.main.async {
                    let generator = UIImpactFeedbackGenerator(style: style)
                    generator.prepare()
                    generator.impactOccurred(intensity: 1.0)
                }
                Thread.sleep(forTimeInterval: 0.05)
            }
        }
    }
    
    func triggerDoubleConfirmPulse(intensity: VibrationIntensity) {
        DispatchQueue.global(qos: .userInitiated).async {
            self.triggerSinglePulse(intensity: intensity)
            Thread.sleep(forTimeInterval: 0.12)
            self.triggerSinglePulse(intensity: intensity)
        }
    }
    
    func vibrateForAnswer(_ letter: String, intensity: VibrationIntensity, gap: Double, completion: @escaping () -> Void) {
        let count: Int
        switch letter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "A", "1", "I": count = 1
        case "B", "2", "II": count = 2
        case "C", "3", "III": count = 3
        case "D", "4", "IV": count = 4
        default:
            completion()
            return
        }
        
        DispatchQueue.global(qos: .userInitiated).async {
            for i in 0..<count {
                self.triggerSinglePulse(intensity: intensity)
                if i < count - 1 {
                    Thread.sleep(forTimeInterval: max(0.2, gap))
                }
            }
            DispatchQueue.main.async {
                completion()
            }
        }
    }
    
    private func normalizeOption(_ raw: String) -> String? {
        let upper = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch upper {
        case "A", "1", "I": return "A"
        case "B", "2", "II": return "B"
        case "C", "3", "III": return "C"
        case "D", "4", "IV": return "D"
        default: return nil
        }
    }
    
    func parseAnswerLetter(from responseText: String, mode: AnswerParseMode) -> String? {
        let trimmed = responseText.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if mode == .onlyLetter {
            let clean = trimmed.replacingOccurrences(of: ".", with: "")
                .replacingOccurrences(of: ")", with: "")
                .replacingOccurrences(of: "(", with: "")
                .replacingOccurrences(of: "[", with: "")
                .replacingOccurrences(of: "]", with: "")
                .replacingOccurrences(of: "*", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
            
            if let mapped = normalizeOption(clean) {
                return mapped
            }
            
            let tokens = clean.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
            if let firstToken = tokens.first, clean.count <= 5, let mapped = normalizeOption(firstToken) {
                return mapped
            }
            return nil
        } else {
            let patterns = [
                "(?i)(?:correct\\s*(?:option|answer)|answer|option)\\s*(?:is|:|-)?\\s*[\\(\\[\\*]*(IV|III|II|I|[A-D1-4])[\\)\\]\\*]*\\b",
                "(?i)^\\s*[\\(\\[\\*]*(IV|III|II|I|[A-D1-4])[\\)\\]\\*\\.\\:]\\s*",
                "(?i)\\b(IV|III|II|I|[A-D1-4])\\b"
            ]
            for pattern in patterns {
                if let regex = try? NSRegularExpression(pattern: pattern, options: []),
                   let match = regex.firstMatch(in: trimmed, options: [], range: NSRange(location: 0, length: trimmed.utf16.count)),
                   match.numberOfRanges > 1,
                   let range = Range(match.range(at: 1), in: trimmed) {
                    let matchedStr = String(trimmed[range])
                    if let mapped = normalizeOption(matchedStr) {
                        return mapped
                    }
                }
            }
            return nil
        }
    }
}
