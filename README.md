# iPipe v1.2 - Dual-Chain Failover Edition (Volume Up = Chain A | Volume Down = Chain B)

## Naye Features (v1.2):
1. **Volume Up -> API Chain A:** Volume Up dabane par khinchi gayi photos merge hokar Chain A ke API provider, model, aur prompt par jayengi (1 halka confirmation pulse).
2. **Volume Down -> API Chain B:** Volume Down dabane par khinchi gayi photos merge hokar Chain B ke alag API provider, model, aur prompt par jayengi (2 halke confirmation pulses).
3. **Independent Settings:** Settings screen mein upar segmented tab se aap **Volume Up (Chain A)** aur **Volume Down (Chain B)** dono ke liye alag-alag Provider (OpenAI, Gemini, OpenRouter, Groq, GitHub Models, Custom), API Keys, Models, Prompts, aur Parameters set kar sakte hain.

## GitHub Build Instructions:
1. Is ZIP ko unzip karein aur saari files (`project.yml`, `Sources/`, `.github/`) apni GitHub repository mein upload karein.
2. **Actions** tab mein **"Build iPipe Unsigned IPA"** complete hone ke baad **Artifacts** se `iPipe-unsigned.ipa` download karke Sideloadly/AltStore se install karein.
