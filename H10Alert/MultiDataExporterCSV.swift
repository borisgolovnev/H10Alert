//
//  MultiDataExporterCSV.swift
//  H10ECG
//
//  Created by Boris Golovnev on 25/11/2026.
//

import Foundation
import PolarBleSdk

class MultiDataExporterCSV: ECGDataExporter {

    override var filename:String {
        let dateString = ECGDataExporter.df.string(from: date)
        return "Rec_" + dateString + ".csv"
    }

    var dataStreams:[String]!
    var timelines = [(times:[Int64], values:[Int32], width:Int)]()
    var cursors = [Int]()
    
    init(data: ECGData, streamIds:[String]) {
        super.init(data: data, streamId: streamIds.first!)
        dataStreams = streamIds
    }

    override func updateParams() {
        super.updateParams()
        exportInfo = String(format: "%ld samples", range.count)
        exportInfo.append("\nTimestamp epoch is 1st of January 2000")
    }

    func getHeader() -> String {
        let haveDifferentDevices = dataStreams.contains { $0.polarDeviceId() != dataStreams[0].polarDeviceId() }
        let columns = dataStreams.flatMap { stream -> [String] in
            let names:[String]
            switch stream.polarDataType() {
                case .ecg: names = ["ECG"]
                case .ppg: names = ["PPG0", "PPG1", "PPG2", "Ambient"]
                default: names = ["X", "Y", "Z"]
            }
            return haveDifferentDevices ? names.map { "\($0)(\(stream.polarDeviceId()))" } : names
        }
        return (["Timestamp"] + columns).joined(separator: ",") + "\r\n"
    }

    /// Timestamp of every frame of the stream and all its values, across segments.
    func timeline(_ stream:String) -> (times:[Int64], values:[Int32], width:Int) {
        let width = stream.polarDataType().stride
        let isEcg = stream.hasSuffix("ecg")
        var times = [Int64]()
        var values = [Int32]()
        for segment in data.segmentsByStreamId[stream] ?? [] {
            var rate = segment.samplesPerSecond
            if rate == 0 { rate = Double(data.samplesPerSecond(of: stream)) }
            let ns = rate > 0 ? ECGData.timestampToSeconds * Double(width) / rate : 0
            var start = 0
            for (b, end) in segment.indices.enumerated() {
                let n = (end - start) / width
                // ecg batch timestamps mark the last sample, ppg/acc the first one
                let first = Int64(segment.timestamps[b]) - (isEcg ? Int64(Double(n - 1) * ns) : 0)
                times += (0..<n).map { first + Int64(Double($0) * ns) }
                start = end
            }
            values += segment.samples
        }
        return (times, values, width)
    }

    func getRow(_ frame:Int) -> String {
        let t = timelines[0].times[frame]
        var cells = ["\(t)"]
        for (i, (times, values, width)) in timelines.enumerated() {
            if i == 0 {
                cells += values[frame * width ..< (frame + 1) * width].map { "\($0)" }
                continue
            }
            var c = cursors[i]
            while c + 1 < times.count && times[c + 1] <= t { c += 1 }
            cursors[i] = c
            if c + 1 < times.count && times[c] <= t {
                let f = Double(t - times[c]) / Double(times[c + 1] - times[c])
                for k in 0..<width {
                    let a = Double(values[c * width + k])
                    let b = Double(values[(c + 1) * width + k])
                    cells.append("\(Int((a + f * (b - a)).rounded()))")
                }
            } else {
                cells += [String](repeating: "0", count: width)
            }
        }
        return cells.joined(separator: ",") + "\r\n"
    }

    override func doExport() {
        super.doExport()
        guard let outputURL else {return}

        timelines = dataStreams.map(timeline)
        cursors = [Int](repeating: 0, count: dataStreams.count)

        let offset = data.offsetsIntoStreamsInSamples[dataStream] ?? 0
        let width = timelines[0].width
        let frames = ((range.lowerBound - offset) / width ..< (range.upperBound - offset) / width)
            .clamped(to: 0..<timelines[0].times.count)

        FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        do {
            let fh = try FileHandle(forWritingTo: outputURL)
            try fh.write(contentsOf: Data(getHeader().utf8))

            for start in stride(from: frames.lowerBound, to: frames.upperBound, by: 4096) {
                if shouldCancel { break }
                
                let block = (start ..< min(start + 4096, frames.upperBound)).map(getRow).joined()
                try fh.write(contentsOf: Data(block.utf8))
                delegate?.dataExporterIsExporting(progress: Double(start - frames.lowerBound) / Double(frames.count))
            }

            try fh.close()
        } catch {
            print("⚠️ \(error)")
        }

        if !shouldCancel {
            delegate?.dataExporterDidFinish(dataUrl: outputURL)
        }
    }

}
