import Foundation
import UIKit
import AudioToolbox

final class HapticManager {
    static let shared = HapticManager()
    private init() {}
    
    func triggerSinglePulse(intensity: VibrationIntensity) {
        DispatchQueue.main.async {
            let style: UIImpactFeedbackGenerator.FeedbackStyle
            switch intensity {
            case .light: style = .light
            case .medium: style = .medium
            case .heavy: style = .heavy
            case .rigid: style = .rigid
            }
            let generator = UIImpactFeedbackGenerator(style: style)
            generator.prepare()
            generator.impactOccurred(intensity: 1.0)
            
            if intensity == .rigid {
                AudioServicesPlaySystemSound(1520)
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
        switch letter.uppercased() {
        case "A": count = 1
        case "B": count = 2
        case "C": count = 3
        case "D": count = 4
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
    
    func parseAnswerLetter(from responseText: String, mode: AnswerParseMode) -> String? {
        let trimmed = responseText.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if mode == .onlyLetter {
            let clean = trimmed.replacingOccurrences(of: ".", with: "")
                .replacingOccurrences(of: ")", with: "")
                .replacingOccurrences(of: "(", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
            if ["A", "B", "C", "D"].contains(clean) {
                return clean
            }
            if let first = clean.first, ["A", "B", "C", "D"].contains(String(first)), clean.count <= 3 {
                return String(first)
            }
            return nil
        } else {
            let patterns = [
                #"(?i)(?:correct\s*(?:option|answer)|answer|option)\s*(?:is|:|-|\s)*[\(\[\*]*([A-D])[\)\]\*\.]*"#,
                #"(?i)^\s*[\(\[\*]*([A-D])[\)\]\.\:\s]*$"#,
                #"\b([A-D])\b"#
            ]
            for pattern in patterns {
                if let regex = try? NSRegularExpression(pattern: pattern, options: []),
                   let match = regex.firstMatch(in: trimmed, options: [], range: NSRange(location: 0, length: trimmed.utf16.count)),
                   match.numberOfRanges > 1,
                   let range = Range(match.range(at: 1), in: trimmed) {
                    return String(trimmed[range]).uppercased()
                }
            }
            return nil
        }
    }
}
