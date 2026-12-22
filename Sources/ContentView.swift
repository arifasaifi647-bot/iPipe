import SwiftUI

struct ContentView: View {
    @StateObject private var settings = AppSettings()
    @StateObject private var cameraManager = CameraManager()
    @State private var showSettings = false
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if !settings.stealthBlackScreen {
                CameraPreviewView(session: cameraManager.session)
                    .ignoresSafeArea()
            }
            
            VStack {
                // Top Status Bar
                HStack {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 10, height: 10)
                        Text(cameraManager.stage == .idle ? cameraManager.stage.rawValue : "[\(cameraManager.activeSlot.shortLabel)] \(cameraManager.stage.rawValue)")
                            .font(.caption.bold())
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.65))
                    .cornerRadius(20)
                    
                    Spacer()
                    
                    Button(action: { showSettings = true }) {
                        Image(systemName: "gearshape.fill")
                            .font(.title3)
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.black.opacity(0.65))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                
                // Active Capture Timer Badge
                if cameraManager.stage == .capturing {
                    VStack(spacing: 4) {
                        Text(cameraManager.activeSlot.rawValue)
                            .font(.caption.bold())
                            .foregroundColor(cameraManager.activeSlot == .volumeUp ? .cyan : .orange)
                        Text(String(format: "%.1fs", cameraManager.remainingSeconds))
                            .font(.system(size: 36, weight: .heavy, design: .monospaced))
                            .foregroundColor(.yellow)
                        Text("Photos Captured: \(cameraManager.capturedCount)")
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                    }
                    .padding()
                    .background(Color.black.opacity(0.75))
                    .cornerRadius(16)
                    .padding(.top, 12)
                }
                
                Spacer()
                
                // Last Result / Error Banner
                if !cameraManager.lastErrorMessage.isEmpty {
                    Text(cameraManager.lastErrorMessage)
                        .font(.caption)
                        .foregroundColor(.red)
                        .padding(8)
                        .background(Color.black.opacity(0.8))
                        .cornerRadius(8)
                        .padding(.horizontal)
                } else if cameraManager.lastParsedLetter != "-" {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            Text("Result: \(cameraManager.lastParsedLetter)")
                                .font(.headline.bold())
                                .foregroundColor(.green)
                            Text(cameraManager.lastUsedChainLabel)
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.2))
                                .foregroundColor(.yellow)
                                .cornerRadius(4)
                        }
                        Text(cameraManager.lastRawResponse)
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.85))
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.75))
                    .cornerRadius(12)
                    .padding(.horizontal)
                }
                
                // Zoom Lock Controls
                VStack(spacing: 10) {
                    HStack {
                        Image(systemName: settings.isZoomLocked ? "lock.fill" : "lock.open")
                            .foregroundColor(settings.isZoomLocked ? .yellow : .white)
                        Text(String(format: "Zoom: %.1fx", cameraManager.currentZoom))
                            .font(.caption.bold())
                            .foregroundColor(.white)
                        Spacer()
                        Button(settings.isZoomLocked ? "Locked" : "Unlocked") {
                            settings.isZoomLocked.toggle()
                        }
                        .font(.caption.bold())
                        .foregroundColor(settings.isZoomLocked ? .yellow : .gray)
                    }
                    
                    if !settings.isZoomLocked {
                        Slider(
                            value: Binding(
                                get: { Double(cameraManager.currentZoom) },
                                set: { cameraManager.applyZoom(CGFloat($0)) }
                            ),
                            in: Double(cameraManager.minZoom)...Double(cameraManager.maxZoom)
                        )
                        .tint(.yellow)
                    }
                    
                    HStack(spacing: 10) {
                        ForEach(cameraManager.availablePresets, id: \.self) { preset in
                            Button(action: {
                                if !settings.isZoomLocked {
                                    cameraManager.applyZoom(preset)
                                }
                            }) {
                                Text(preset < 1.0 ? String(format: "%.1fx", preset) : "\(Int(preset))x")
                                    .font(.caption.bold())
                                    .foregroundColor(abs(cameraManager.currentZoom - preset) < 0.15 ? .black : .white)
                                    .frame(width: 44, height: 32)
                                    .background(abs(cameraManager.currentZoom - preset) < 0.15 ? Color.yellow : Color.white.opacity(0.2))
                                    .cornerRadius(8)
                            }
                            .disabled(settings.isZoomLocked)
                        }
                    }
                }
                .padding()
                .background(Color.black.opacity(0.7))
                .cornerRadius(16)
                .padding(.horizontal)
                
                // Dual On-Screen Backup Shutter Buttons (Chain A & Chain B)
                HStack(spacing: 24) {
                    Button(action: {
                        cameraManager.handleTrigger(for: .volumeUp)
                    }) {
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.title2)
                            Text("Chain A (Up)")
                                .font(.caption2.bold())
                        }
                        .foregroundColor(.black)
                        .frame(width: 120, height: 52)
                        .background(cameraManager.stage == .capturing && cameraManager.activeSlot == .volumeUp ? Color.red : Color.cyan)
                        .cornerRadius(26)
                    }
                    
                    Button(action: {
                        cameraManager.handleTrigger(for: .volumeDown)
                    }) {
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.title2)
                            Text("Chain B (Down)")
                                .font(.caption2.bold())
                        }
                        .foregroundColor(.black)
                        .frame(width: 120, height: 52)
                        .background(cameraManager.stage == .capturing && cameraManager.activeSlot == .volumeDown ? Color.red : Color.orange)
                        .cornerRadius(26)
                    }
                }
                .padding(.vertical, 12)
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            cameraManager.configure(with: settings)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(settings: settings)
        }
    }
    
    private var statusColor: Color {
        switch cameraManager.stage {
        case .idle: return .green
        case .capturing: return .yellow
        case .merging, .encoding, .callingAPI: return .orange
        case .vibrating: return .blue
        }
    }
}
