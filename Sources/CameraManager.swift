import Foundation
import AVFoundation
import UIKit
import MediaPlayer
import Combine

enum PipelineStage: String {
    case idle = "Ready (Vol Up = Chain A | Vol Down = Chain B)"
    case capturing = "Capturing Photos..."
    case merging = "Merging Vertically..."
    case encoding = "Encoding Base64..."
    case callingAPI = "Calling API..."
    case vibrating = "Vibrating Result..."
}

final class CameraManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published var stage: PipelineStage = .idle
    @Published var activeSlot: APIChainSlot = .volumeUp
    @Published var capturedCount: Int = 0
    @Published var remainingSeconds: Double = 7.0
    @Published var lastRawResponse: String = ""
    @Published var lastParsedLetter: String = "-"
    @Published var lastUsedChainLabel: String = "-"
    @Published var lastErrorMessage: String = ""
    
    @Published var minZoom: CGFloat = 1.0
    @Published var maxZoom: CGFloat = 10.0
    @Published var currentZoom: CGFloat = 1.0
    @Published var availablePresets: [CGFloat] = [1.0, 2.0, 3.0, 5.0]
    
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private var videoDevice: AVCaptureDevice?
    private let sessionQueue = DispatchQueue(label: "com.ipipe.camera.session")
    
    private var capturedImages: [UIImage] = []
    private var captureTimer: Timer?
    private var countdownTimer: Timer?
    private var isPipelineBusy = false
    
    private var volumeObserver: NSKeyValueObservation?
    private var lastVolume: Float = 0.5
    private var isResettingVolume = false
    private var hiddenVolumeView: MPVolumeView?
    
    weak var settings: AppSettings?
    
    override init() {
        super.init()
    }
    
    func configure(with settings: AppSettings) {
        self.settings = settings
        setupCamera()
        setupVolumeButtonListener()
    }
    
    private func setupCamera() {
        sessionQueue.async {
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo
            
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                self.session.commitConfiguration()
                return
            }
            
            do {
                try device.lockForConfiguration()
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                if device.isAutoFocusRangeRestrictionSupported {
                    device.autoFocusRangeRestriction = .near
                }
                device.unlockForConfiguration()
            } catch {
                print("Focus config error: \(error)")
            }
            
            if self.session.canAddInput(input) {
                self.session.addInput(input)
            }
            
            if self.session.canAddOutput(self.photoOutput) {
                self.session.addOutput(self.photoOutput)
                self.photoOutput.isHighResolutionCaptureEnabled = true
                if #available(iOS 16.0, *) {
                    self.photoOutput.maxPhotoQualityPrioritization = .quality
                }
            }
            
            self.videoDevice = device
            self.session.commitConfiguration()
            
            let minZ = device.minAvailableVideoZoomFactor
            let maxZ = min(device.maxAvailableVideoZoomFactor, 10.0)
            
            var presets: [CGFloat] = [1.0]
            if maxZ >= 2.0 { presets.append(2.0) }
            if maxZ >= 3.0 { presets.append(3.0) }
            if maxZ >= 5.0 { presets.append(5.0) }
            if maxZ >= 10.0 { presets.append(10.0) }
            
            DispatchQueue.main.async {
                self.minZoom = minZ
                self.maxZoom = maxZ
                self.availablePresets = presets
                if let savedZoom = self.settings?.zoomFactor {
                    self.applyZoom(CGFloat(savedZoom))
                }
            }
            
            self.session.startRunning()
        }
    }
    
    func applyZoom(_ factor: CGFloat) {
        guard let device = videoDevice else { return }
        let clamped = max(minZoom, min(factor, maxZoom))
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = clamped
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.currentZoom = clamped
                    self.settings?.zoomFactor = Double(clamped)
                }
            } catch {
                print("Zoom lock error: \(error)")
            }
        }
    }
    
    private func setupVolumeButtonListener() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.ambient, options: .mixWithOthers)
            try audioSession.setActive(true)
            lastVolume = audioSession.outputVolume
            
            DispatchQueue.main.async {
                let volView = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 1, height: 1))
                volView.alpha = 0.01
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let window = windowScene.windows.first {
                    window.addSubview(volView)
                }
                self.hiddenVolumeView = volView
                self.resetSystemVolumeToMiddle()
            }
            
            volumeObserver = audioSession.observe(\.outputVolume, options: [.new]) { [weak self] _, change in
                guard let self = self, let newVal = change.newValue else { return }
                
                // Ignore programmatic resets back to 0.5
                if self.isResettingVolume {
                    self.lastVolume = newVal
                    return
                }
                
                if newVal > self.lastVolume + 0.001 || newVal >= 0.99 {
                    DispatchQueue.main.async {
                        self.handleTrigger(for: .volumeUp)
                    }
                } else if newVal < self.lastVolume - 0.001 || newVal <= 0.01 {
                    DispatchQueue.main.async {
                        self.handleTrigger(for: .volumeDown)
                    }
                }
                self.resetSystemVolumeToMiddle()
            }
        } catch {
            print("Audio session error: \(error)")
        }
    }
    
    private func resetSystemVolumeToMiddle() {
        isResettingVolume = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            if let slider = self.hiddenVolumeView?.subviews.first(where: { $0 is UISlider }) as? UISlider {
                slider.value = 0.5
                self.lastVolume = 0.5
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self.isResettingVolume = false
            }
        }
    }
    
    func handleTrigger(for slot: APIChainSlot) {
        guard !isPipelineBusy else { return }
        
        if stage == .idle {
            startSevenSecondCaptureWindow(for: slot)
        }
        
        if stage == .capturing {
            // Update active chain slot to whichever button was pressed
            self.activeSlot = slot
            captureSinglePhoto()
        }
    }
    
    private func startSevenSecondCaptureWindow(for slot: APIChainSlot) {
        let duration = settings?.captureDuration ?? 7.0
        capturedImages.removeAll()
        capturedCount = 0
        remainingSeconds = duration
        lastErrorMessage = ""
        activeSlot = slot
        stage = .capturing
        
        if slot == .volumeUp {
            HapticManager.shared.triggerSinglePulse(intensity: .light)
        } else {
            HapticManager.shared.triggerDoubleConfirmPulse(intensity: .light)
        }
        
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] t in
            guard let self = self else { return }
            self.remainingSeconds = max(0, self.remainingSeconds - 0.1)
            if self.remainingSeconds <= 0 {
                t.invalidate()
            }
        }
        
        captureTimer?.invalidate()
        captureTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.finishCaptureAndRunPipeline()
        }
    }
    
    func captureSinglePhoto() {
        sessionQueue.async {
            let photoSettings = AVCapturePhotoSettings()
            photoSettings.isHighResolutionPhotoEnabled = true
            photoSettings.photoQualityPrioritization = .quality
            self.photoOutput.capturePhoto(with: photoSettings, delegate: self)
        }
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil,
              let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data) else {
            return
        }
        let fixed = image.normalizedOrientation()
        DispatchQueue.main.async {
            if self.stage == .capturing {
                self.capturedImages.append(fixed)
                self.capturedCount = self.capturedImages.count
            }
        }
    }
    
    private func finishCaptureAndRunPipeline() {
        countdownTimer?.invalidate()
        isPipelineBusy = true
        
        let imagesToMerge = self.capturedImages
        let chosenSlot = self.activeSlot
        guard !imagesToMerge.isEmpty, let settings = self.settings else {
            self.stage = .idle
            self.isPipelineBusy = false
            return
        }
        
        let chainConfig = settings.config(for: chosenSlot)
        self.lastUsedChainLabel = "\(chosenSlot.shortLabel) (\(chainConfig.provider.rawValue))"
        
        // STEP 2: Vertical Merge
        self.stage = .merging
        let compression = CGFloat(settings.imageCompression)
        
        DispatchQueue.global(qos: .userInitiated).async {
            guard let mergedImage = self.mergeImagesVertically(images: imagesToMerge) else {
                DispatchQueue.main.async {
                    self.lastErrorMessage = "[\(chosenSlot.shortLabel)] Vertical merge failed."
                    self.stage = .idle
                    self.isPipelineBusy = false
                }
                return
            }
            
            // Save merged photo to iPhone Gallery
            DispatchQueue.main.async {
                UIImageWriteToSavedPhotosAlbum(mergedImage, nil, nil, nil)
            }
            
            // STEP 3: Base64 Encode
            DispatchQueue.main.async { self.stage = .encoding }
            guard let jpegData = mergedImage.jpegData(compressionQuality: compression) else {
                DispatchQueue.main.async {
                    self.lastErrorMessage = "[\(chosenSlot.shortLabel)] JPEG encoding failed."
                    self.stage = .idle
                    self.isPipelineBusy = false
                }
                return
            }
            let base64String = jpegData.base64EncodedString()
            
            // STEP 4: API Call on Selected Chain
            DispatchQueue.main.async { self.stage = .callingAPI }
            APIService.shared.sendImagePipeline(base64Image: base64String, config: chainConfig) { result in
                DispatchQueue.main.async {
                    switch result {
                    case .success(let responseText):
                        self.lastRawResponse = responseText
                        let parsed = HapticManager.shared.parseAnswerLetter(from: responseText, mode: chainConfig.parseMode)
                        self.lastParsedLetter = parsed ?? "?"
                        
                        // STEP 5: Vibrate 1-4 times for A/B/C/D
                        if let letter = parsed {
                            self.stage = .vibrating
                            HapticManager.shared.vibrateForAnswer(
                                letter,
                                intensity: settings.intensity,
                                gap: settings.vibrationGapSeconds
                            ) {
                                self.stage = .idle
                                self.isPipelineBusy = false
                            }
                        } else {
                            self.lastErrorMessage = "[\(chosenSlot.shortLabel)] No A/B/C/D found in response"
                            self.stage = .idle
                            self.isPipelineBusy = false
                        }
                        
                    case .failure(let error):
                        self.lastErrorMessage = "[\(chosenSlot.shortLabel)] \(error.localizedDescription)"
                        self.stage = .idle
                        self.isPipelineBusy = false
                    }
                }
            }
        }
    }
    
        private func mergeImagesVertically(images: [UIImage]) -> UIImage? {
        guard !images.isEmpty else { return nil }
        
        // 3024px की जगह width को 1080px पर fix करें (ताकि 3 फ़ोटो merge होकर भी height ~4000px रहे)
        let targetWidth: CGFloat = 1080.0
        var scaledHeights: [CGFloat] = []
        var totalHeight: CGFloat = 0
        
        for img in images {
            let ratio = targetWidth / img.size.width
            let h = img.size.height * ratio
            scaledHeights.append(h)
            totalHeight += h
        }
        
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: targetWidth, height: totalHeight), format: format)
        
        return renderer.image { _ in
            var currentY: CGFloat = 0
            for (index, img) in images.enumerated() {
                let h = scaledHeights[index]
                img.draw(in: CGRect(x: 0, y: currentY, width: targetWidth, height: h))
                currentY += h
            }
        }
    }

}

extension UIImage {
    func normalizedOrientation() -> UIImage {
        if imageOrientation == .up { return self }
        UIGraphicsBeginImageContextWithOptions(size, false, scale)
        draw(in: CGRect(origin: .zero, size: size))
        let normalized = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return normalized ?? self
    }
}
