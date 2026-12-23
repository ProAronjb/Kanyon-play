import SwiftUI
import UIKit

struct TrackColorPalette: Sendable, Equatable {
    let gradientTopRed: Double
    let gradientTopGreen: Double
    let gradientTopBlue: Double

    let miniPlayerRed: Double
    let miniPlayerGreen: Double
    let miniPlayerBlue: Double

    let lyricsCardRed: Double
    let lyricsCardGreen: Double
    let lyricsCardBlue: Double

    var gradientTop: Color { Color(red: gradientTopRed, green: gradientTopGreen, blue: gradientTopBlue) }
    var miniPlayerBg: Color { Color(red: miniPlayerRed, green: miniPlayerGreen, blue: miniPlayerBlue) }
    var lyricsCardBg: Color { Color(red: lyricsCardRed, green: lyricsCardGreen, blue: lyricsCardBlue) }

    nonisolated init(
        gradientTopRed: Double, gradientTopGreen: Double, gradientTopBlue: Double,
        miniPlayerRed: Double, miniPlayerGreen: Double, miniPlayerBlue: Double,
        lyricsCardRed: Double, lyricsCardGreen: Double, lyricsCardBlue: Double
    ) {
        self.gradientTopRed = gradientTopRed
        self.gradientTopGreen = gradientTopGreen
        self.gradientTopBlue = gradientTopBlue
        self.miniPlayerRed = miniPlayerRed
        self.miniPlayerGreen = miniPlayerGreen
        self.miniPlayerBlue = miniPlayerBlue
        self.lyricsCardRed = lyricsCardRed
        self.lyricsCardGreen = lyricsCardGreen
        self.lyricsCardBlue = lyricsCardBlue
    }

    nonisolated static let fallback = TrackColorPalette(
        gradientTopRed: 0x2A / 255.0, gradientTopGreen: 0x2A / 255.0, gradientTopBlue: 0x2A / 255.0,
        miniPlayerRed: 0x24 / 255.0, miniPlayerGreen: 0x24 / 255.0, miniPlayerBlue: 0x24 / 255.0,
        lyricsCardRed: 0x3A / 255.0, lyricsCardGreen: 0x52 / 255.0, lyricsCardBlue: 0x59 / 255.0
    )
}

actor ArtworkColorCache {
    static let shared = ArtworkColorCache()
    private var cache: [String: TrackColorPalette] = [:]

    func palette(for trackId: String, image: UIImage) -> TrackColorPalette {
        if let existing = cache[trackId] { return existing }
        let extracted = Self.extract(from: image)
        cache[trackId] = extracted
        return extracted
    }

    /// Fast 32x32 RGBA hue-bucket vibrancy scan (<2ms on CPU) that isolates the strongest focal color.
    private static func extract(from image: UIImage) -> TrackColorPalette {
        guard let cgImage = image.cgImage else { return .fallback }
        let width = 32
        let height = 32
        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        var rawData = [UInt8](repeating: 0, count: height * bytesPerRow)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: &rawData,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return .fallback
        }

        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        // 24 hue buckets (15 degrees each) weighted by saturation & brightness.
        let bucketCount = 24
        var scores = [Double](repeating: 0, count: bucketCount)
        var hueSums = [Double](repeating: 0, count: bucketCount)
        var satSums = [Double](repeating: 0, count: bucketCount)
        var briSums = [Double](repeating: 0, count: bucketCount)
        var counts = [Int](repeating: 0, count: bucketCount)

        for i in stride(from: 0, to: rawData.count, by: 4) {
            let r = Double(rawData[i]) / 255.0
            let g = Double(rawData[i + 1]) / 255.0
            let b = Double(rawData[i + 2]) / 255.0
            let a = Double(rawData[i + 3]) / 255.0
            if a < 0.5 { continue }

            let (h, s, v) = rgbToHSB(r: r, g: g, b: b)
            // Ignore near-black, near-white, and dull grey pixels.
            if v < 0.16 { continue }
            if v > 0.94 && s < 0.16 { continue }
            if s < 0.20 { continue }

            let weight = s * s * (0.4 + 0.6 * v)
            let bucket = min(bucketCount - 1, max(0, Int(h * Double(bucketCount))))
            scores[bucket] += weight
            hueSums[bucket] += h * weight
            satSums[bucket] += s * weight
            briSums[bucket] += v * weight
            counts[bucket] += 1
        }

        var bestBucket = -1
        var bestScore: Double = 0
        for b in 0..<bucketCount {
            if scores[b] > bestScore && counts[b] >= 2 {
                bestScore = scores[b]
                bestBucket = b
            }
        }

        guard bestBucket >= 0, bestScore > 0 else { return .fallback }

        let avgHue = hueSums[bestBucket] / bestScore
        let avgSat = satSums[bestBucket] / bestScore
        let avgBri = briSums[bestBucket] / bestScore

        // Clearly visible dynamic tint while keeping white text crisp.
        let clampedSat = min(0.75, max(0.45, avgSat))
        let clampedBri = min(0.48, max(0.30, avgBri))

        let top = hsbToRGB(h: avgHue, s: clampedSat, b: clampedBri)
        let mini = hsbToRGB(h: avgHue, s: min(0.68, clampedSat * 0.92), b: max(0.22, clampedBri * 0.68))
        let lyricsHue = (avgHue + 0.42).truncatingRemainder(dividingBy: 1.0)
        let lyrics = hsbToRGB(h: lyricsHue, s: 0.30, b: 0.46)

        return TrackColorPalette(
            gradientTopRed: top.0, gradientTopGreen: top.1, gradientTopBlue: top.2,
            miniPlayerRed: mini.0, miniPlayerGreen: mini.1, miniPlayerBlue: mini.2,
            lyricsCardRed: lyrics.0, lyricsCardGreen: lyrics.1, lyricsCardBlue: lyrics.2
        )
    }

    private static func rgbToHSB(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let maxVal = max(r, max(g, b))
        let minVal = min(r, min(g, b))
        let delta = maxVal - minVal
        let brightness = maxVal
        let saturation = maxVal == 0 ? 0 : delta / maxVal
        var hue: Double = 0
        if delta != 0 {
            if maxVal == r {
                hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
            } else if maxVal == g {
                hue = ((b - r) / delta) + 2
            } else {
                hue = ((r - g) / delta) + 4
            }
            hue /= 6
            if hue < 0 { hue += 1 }
        }
        return (hue, saturation, brightness)
    }

    private static func hsbToRGB(h: Double, s: Double, b: Double) -> (Double, Double, Double) {
        if s == 0 { return (b, b, b) }
        let sector = h * 6
        let i = Int(floor(sector)) % 6
        let f = sector - floor(sector)
        let p = b * (1 - s)
        let q = b * (1 - s * f)
        let t = b * (1 - s * (1 - f))
        switch i {
        case 0: return (b, t, p)
        case 1: return (q, b, p)
        case 2: return (p, b, t)
        case 3: return (p, q, b)
        case 4: return (t, p, b)
        default: return (b, p, q)
        }
    }
}
