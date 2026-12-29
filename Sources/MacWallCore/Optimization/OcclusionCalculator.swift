import Foundation
import CoreGraphics

public enum OcclusionCalculator {
    /// Computes the exact fraction (0.0...1.0) of `displayRect` covered by the union of `windowRects`
    /// using an exact vertical sweep-line rectangle union algorithm.
    public static func coverageRatio(of displayRect: CGRect, coveredBy windowRects: [CGRect]) -> Double {
        let displayArea = displayRect.width * displayRect.height
        guard displayArea > 0 else { return 0.0 }

        var clipped: [CGRect] = []
        clipped.reserveCapacity(windowRects.count)

        for rect in windowRects {
            let intersection = displayRect.intersection(rect)
            if !intersection.isNull && !intersection.isEmpty && intersection.width > 0 && intersection.height > 0 {
                clipped.append(intersection)
            }
        }

        guard !clipped.isEmpty else { return 0.0 }

        // Collect unique sorted X coordinates
        var xs: [CGFloat] = []
        xs.reserveCapacity(clipped.count * 2)
        for rect in clipped {
            xs.append(rect.minX)
            xs.append(rect.maxX)
        }
        xs.sort()

        var uniqueXs: [CGFloat] = []
        uniqueXs.reserveCapacity(xs.count)
        for x in xs {
            if let last = uniqueXs.last, abs(last - x) < 0.5 {
                continue
            }
            uniqueXs.append(x)
        }

        guard uniqueXs.count >= 2 else { return 0.0 }

        var totalCoveredArea: CGFloat = 0.0

        for i in 0..<(uniqueXs.count - 1) {
            let x0 = uniqueXs[i]
            let x1 = uniqueXs[i + 1]
            let stripWidth = x1 - x0
            guard stripWidth > 0 else { continue }

            let midX = (x0 + x1) * 0.5
            var yIntervals: [(CGFloat, CGFloat)] = []

            for rect in clipped where rect.minX <= midX && rect.maxX >= midX {
                yIntervals.append((rect.minY, rect.maxY))
            }

            guard !yIntervals.isEmpty else { continue }
            yIntervals.sort { $0.0 < $1.0 }

            var mergedHeight: CGFloat = 0.0
            var currentStart = yIntervals[0].0
            var currentEnd = yIntervals[0].1

            for interval in yIntervals.dropFirst() {
                if interval.0 <= currentEnd {
                    currentEnd = max(currentEnd, interval.1)
                } else {
                    mergedHeight += currentEnd - currentStart
                    currentStart = interval.0
                    currentEnd = interval.1
                }
            }
            mergedHeight += currentEnd - currentStart
            totalCoveredArea += stripWidth * mergedHeight
        }

        return min(1.0, max(0.0, Double(totalCoveredArea / displayArea)))
    }
}
