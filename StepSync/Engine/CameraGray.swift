import CoreVideo

extension Gray {
    mutating func shrink(_ image: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0)?.assumingMemoryBound(to: UInt8.self) else { return }
        shrink(base, CVPixelBufferGetWidthOfPlane(image, 0), CVPixelBufferGetHeightOfPlane(image, 0), row: CVPixelBufferGetBytesPerRowOfPlane(image, 0))
    }
}
