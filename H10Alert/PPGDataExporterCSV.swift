//
//  ECGDataExporterCSV.swift
//  H10ECG
//
//  Created by Boris Golovnev on 24/10/2026.
//

import Foundation

class PPGDataExporterCSV: ECGDataExporter {
    
    override var filename:String {
        let dateString = ECGDataExporter.df.string(from: date)
        return dataStream + "_" + dateString + ".csv"
    }
    
    override func updateParams() {
        super.updateParams()
        exportInfo = String(format: "%ld samples", range.count)
        exportInfo.append("\nTimestamp epoch is 1st of January 2000")
    }
    
    override func doExport() {
        super.doExport()
        guard let outputURL else {return}
        
        FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        do {
            let fh = try FileHandle(forWritingTo: outputURL)
            
            let header = "Timestamp,PPG0,PPG1,PPG2,Ambient\r\n".data(using: .utf8)!
            try fh.write(contentsOf: header)
            
            let (fromSegment, fromIndex) = data.getSegmentAndOffset(of:dataStream, for: range.lowerBound)
            let (toSegment, toIndex) = data.getSegmentAndOffset(of:dataStream, for: range.upperBound)
            if let relevantSegments = data.segmentsByStreamId[dataStream] {
                for sIdx in fromSegment...toSegment {
                    if shouldCancel { break }
                    
                    var range:Range<Int>!
                    if fromSegment != toSegment {
                        if sIdx == fromSegment {
                            range = fromIndex..<relevantSegments[sIdx].numSamples
                        } else if sIdx == toSegment {
                            range = 0..<toIndex
                        } else {
                            range = 0..<relevantSegments[sIdx].numSamples
                        }
                    } else {
                        range = fromIndex..<toIndex
                    }
                    
                    let segment = relevantSegments[sIdx]
                    var timestampRange = 0..<segment.timestamps.count
                    if let startIndex = segment.indices.firstIndex(where: { $0 >= range.lowerBound }),
                       let endIndex = segment.indices.lastIndex(where: { $0 <= range.upperBound }),
                       endIndex > startIndex {
                        timestampRange = (startIndex-1)..<endIndex
                    }
                    
                    for i in timestampRange {
                        var block = ""
                        
                        let typicalTimestampDiff = segment.timestamps[1] - segment.timestamps[0]
                        
                        let startTimestamp = (i < 0) ? (segment.timestamps[0] - typicalTimestampDiff) : segment.timestamps[i]
                        let endTimestamp = segment.timestamps[i+1]
                        let timestampRange = Double(endTimestamp - startTimestamp)
                        
                        let startIndex = (i < 0) ? 0 : segment.indices[i]
                        let endIndex = segment.indices[i+1]
                        let indexRange = endIndex - startIndex
                        
                        assert(timestampRange > 0)
                        for ii in stride(from:0, to:indexRange, by:4) {
                            let rangePosition = Double(ii) / Double(indexRange - 1)
                            let ambient = segment.samples[startIndex + ii + 0]
                            let ppg0 = segment.samples[startIndex + ii + 1]
                            let ppg1 = segment.samples[startIndex + ii + 2]
                            let ppg2 = segment.samples[startIndex + ii + 3]
                            let ts = startTimestamp + UInt64(rangePosition * timestampRange)
                            block += "\(ts),\(ambient),\(ppg0),\(ppg1),\(ppg2)\r\n"
                        }
                        
                        try fh.write(contentsOf: block.data(using: .utf8)!)
                    }
                    
                    let progress = Double(sIdx) / Double(toSegment - fromSegment)
                    delegate?.dataExporterIsExporting(progress: progress)
                }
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
