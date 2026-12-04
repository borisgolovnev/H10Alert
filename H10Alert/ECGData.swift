//
//  ECGData.swift
//  H10ECG
//
//  Created by Boris Golovnev on 06/04/2021.
//

import Foundation
import PolarBleSdk
import UniformTypeIdentifiers

final class ECGData : Codable {

    enum CodingKeys: String, CodingKey {
        case heartRates
        case segments
        case notes
        case startDate
        case documentName
    }
    
    var heartRates = [UInt8]()
    var segments = [ECGDataFile]()
    var notes = [UInt64:String]()
    var startDate = Date()
    var documentName = NSUUID().uuidString.appending("." + ECGData.fileExtension)
    
    
    
    static let fileExtensionLegacy = "ecgdata"
    static let fileExtension = "ecgdata2"
    static let infoFilename = "info.json"
    static let timestampToSeconds = 1_000_000_000.000
    static let polarEpochUnixOffset: UInt64 = 946_684_800 // Unix seconds at 2000-01-01T00:00:00Z
    
    class func PolarTimestampForNow() -> UInt64 {
        let t = Date().timeIntervalSince1970
        let wholeSeconds = UInt64(t.rounded(.down))
        let nanos = UInt64( (t - Double(wholeSeconds)) * 1_000_000_000 )
        return (wholeSeconds - polarEpochUnixOffset) * 1_000_000_000 + nanos
    }
    
    
    var documentUrl:URL {
        get {
            URL.documentsDirectory().appendingPathComponent(documentName)
        }
    }
    
    var isComplete = true
    var isLive = true
    var isFromAlertApp = false
    
    var segmentsByStreamId: [String: [ECGDataFile]] = [:]
    var offsetsIntoStreamsInTimestamps: [String: Int] = [:]
    var offsetsIntoStreamsInSamples: [String: Int] = [:]
    
    //arrays for fixing device timestamps into real timestamps (devices clocks never set correctly)
    var streamFirstTimestampOriginal: [String: UInt64] = [:]
    var streamFirstTimestampReal: [String: UInt64] = [:]
    
    var firstTimestamp:UInt64 {
        get {
            guard segments.count(where: {$0.numSamples > 0}) > 0 else { return 0 }
            return segments.first(where: {$0.numSamples > 0})!.firstTimestamp
        }
    }
    var lastTimestamp:UInt64 {
        get {
            guard segments.count(where: {$0.numSamples > 0}) > 0 else { return UInt64.max }
            return segments.last(where: {$0.numSamples > 0})!.lastTimestamp
        }
    }
    
    init() {
        
    }
    
    func updateOffsets() {
        var minOffset:UInt64 = .max
        for streamSegments in segmentsByStreamId.values {
            guard let segment = streamSegments.first, segment.firstTimestamp > 0 else { continue }
            if segment.firstTimestamp < minOffset {
                minOffset = segment.firstTimestamp
            }
        }
        for (streamId, streamSegments) in segmentsByStreamId {
            guard let segment = streamSegments.first, segment.firstTimestamp > 0 else { continue }
            let offsetInTimestamps = Int(segment.firstTimestamp - minOffset)
            offsetsIntoStreamsInTimestamps[streamId] = offsetInTimestamps
        }
    }
    
    func checkFiles() {
        let fm = FileManager.default
        let pathPrefix = URL.documentsDirectory()
        var allFilesExist = true
        for segment in segments {
            let fullPath = pathPrefix.appendingPathComponent(segment.filePath)
            allFilesExist = allFilesExist && fm.fileExists(atPath: fullPath.path)
        }
        isComplete = allFilesExist
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        heartRates = try container.decode([UInt8].self, forKey: .heartRates)
        segments = try container.decode([ECGDataFile].self, forKey: .segments)
        notes = try container.decode([UInt64:String].self, forKey: .notes)
        startDate = try container.decode(Date.self, forKey: .startDate)
        
        documentName = try container.decode(String.self, forKey: .documentName)
        
        for segment in segments {
            segmentsByStreamId[segment.streamId, default:[]].append(segment)
        }
        updateOffsets()
        checkFiles()
    }
    
    
    
    func markNow(_ eventName:String) -> Bool {
        guard let lastSegment = segments.last else { return false }
        let numNotesWithThisName = notes.values.filter{ $0.hasPrefix(eventName) }.count
        notes[lastSegment.lastTimestamp] = "\(eventName) \(numNotesWithThisName+1)"
        return true
    }
    
    func resetTimestampAdjustment(for stream:String) {
        streamFirstTimestampOriginal[stream] = nil
        streamFirstTimestampReal[stream] = nil
    }
    
    func append(newData:PolarEcgData, for stream:String) {
        guard newData.samples.count > 0 else { return }
        
        if streamFirstTimestampOriginal[stream] == nil {
            streamFirstTimestampOriginal[stream] = newData.timeStamp
            streamFirstTimestampReal[stream] = ECGData.PolarTimestampForNow()
        }
        var dataWithFixedTimestamp = newData
        dataWithFixedTimestamp.timeStamp = streamFirstTimestampReal[stream]! + dataWithFixedTimestamp.timeStamp - streamFirstTimestampOriginal[stream]!
        
        let newDataTimeStamp = dataWithFixedTimestamp.timeStamp
        var added = false
        let currentSegment = segmentsByStreamId[stream]?.last
        if currentSegment?.canAppend(data: dataWithFixedTimestamp) ?? false {
            let lastTimestamp = min(newDataTimeStamp, currentSegment!.timestamps.last ?? newDataTimeStamp)
            let timestampDifference = newDataTimeStamp - lastTimestamp
            let timeDifference = Double(timestampDifference) / ECGData.timestampToSeconds
            if timeDifference < 5.0 {
                currentSegment?.append(newData: dataWithFixedTimestamp)
                added = true
            }
        }
        if !added {
            if let currentSegment = currentSegment {
                self.saveToFile(writeSegmentsToDisk: false)
                currentSegment.dumpToFile()
            }
            
            let newSegment = ECGDataFile()
            newSegment.streamId = stream
            let fileName = "\(stream)_\(newDataTimeStamp).dat"
            newSegment.filePath = documentName + "/" + fileName
            newSegment.append(newData: dataWithFixedTimestamp)
            segments.append(newSegment)
            segmentsByStreamId[stream, default:[]].append(newSegment)
            if segmentsByStreamId.count == 1 {
                updateOffsets()
            }
            
            print("new segment! \(fileName)")
        }
    }
    
    func append(newData:PolarPpgData, for stream:String) {
        guard newData.samples.count > 0 else { return }
        
        if streamFirstTimestampOriginal[stream] == nil {
            streamFirstTimestampOriginal[stream] = newData.samples.first!.timeStamp
            streamFirstTimestampReal[stream] = ECGData.PolarTimestampForNow()
        }
        var dataWithFixedTimestamp = newData
        for i in 0..<dataWithFixedTimestamp.samples.count {
            dataWithFixedTimestamp.samples[i].timeStamp = streamFirstTimestampReal[stream]! + dataWithFixedTimestamp.samples[i].timeStamp - streamFirstTimestampOriginal[stream]!
        }
        
        let newDataTimeStamp = dataWithFixedTimestamp.samples.first!.timeStamp
        var added = false
        let currentSegment = segments.last(where: { $0.streamId == stream })
        if currentSegment?.canAppend(data: dataWithFixedTimestamp) ?? false {
            let lastTimestamp = min(newDataTimeStamp, currentSegment!.timestamps.last ?? newDataTimeStamp)
            let timestampDifference = newDataTimeStamp - lastTimestamp
            let timeDifference = Double(timestampDifference) / ECGData.timestampToSeconds
            if timeDifference < 5.0 {
                currentSegment?.append(newData: dataWithFixedTimestamp)
                added = true
            }
        }
        if !added {
            if let currentSegment = currentSegment {
                self.saveToFile(writeSegmentsToDisk: false)
                currentSegment.dumpToFile()
            }
            
            let newSegment = ECGDataFile()
            newSegment.streamId = stream
            let fileName = "\(stream)_\(newDataTimeStamp).dat"
            newSegment.filePath = documentName + "/" + fileName
            newSegment.append(newData: dataWithFixedTimestamp)
            segments.append(newSegment)
            segmentsByStreamId[stream, default:[]].append(newSegment)
            if segmentsByStreamId.count == 1 {
                updateOffsets()
            }
            
            print("new segment! \(fileName)")
        }
    }
    
    func append(newData:PolarAccData, for stream:String) {
        guard newData.samples.count > 0 else { return }
        
        if streamFirstTimestampOriginal[stream] == nil {
            streamFirstTimestampOriginal[stream] = newData.samples.first!.timeStamp
            streamFirstTimestampReal[stream] = ECGData.PolarTimestampForNow()
        }
        var dataWithFixedTimestamp = newData
        for i in 0..<dataWithFixedTimestamp.samples.count {
            dataWithFixedTimestamp.samples[i].timeStamp = streamFirstTimestampReal[stream]! + dataWithFixedTimestamp.samples[i].timeStamp - streamFirstTimestampOriginal[stream]!
        }
        
        let newDataTimeStamp = dataWithFixedTimestamp.samples.first!.timeStamp
        var added = false
        let currentSegment = segments.last(where: { $0.streamId == stream })
        if currentSegment?.canAppend(data: dataWithFixedTimestamp) ?? false {
            let lastTimestamp = min(newDataTimeStamp, currentSegment!.timestamps.last ?? newDataTimeStamp)
            let timestampDifference = newDataTimeStamp - lastTimestamp
            let timeDifference = Double(timestampDifference) / ECGData.timestampToSeconds
            if timeDifference < 15.0 {
                currentSegment?.append(newData: dataWithFixedTimestamp)
                added = true
            }
        }
        if !added {
            if let currentSegment = currentSegment {
                self.saveToFile(writeSegmentsToDisk: false)
                currentSegment.dumpToFile()
            }
            
            let newSegment = ECGDataFile()
            newSegment.streamId = stream
            let fileName = "\(stream)_\(newDataTimeStamp).dat"
            newSegment.filePath = documentName + "/" + fileName
            newSegment.append(newData: dataWithFixedTimestamp)
            segments.append(newSegment)
            segmentsByStreamId[stream, default:[]].append(newSegment)
            if segmentsByStreamId.count == 1 {
                updateOffsets()
            }
            
            print("new segment! \(fileName)")
        }
    }
    
    func append(heartRate:UInt8) {
        heartRates.append(heartRate)
    }
    
    func hasStream(ofType type:PolarDeviceDataType) -> Bool {
        for streamId in segmentsByStreamId.keys {
            if streamId.polarDataType() == type {
                return true
            }
        }
        return false
    }
    
    func allStreams() -> [String] {
        Array(segmentsByStreamId.keys)
    }
    
    func sortedStreams() -> [String] {
        Array(segmentsByStreamId.keys).sorted { streamId1, streamId2 in
            let type1 = streamId1.polarDataType()
            let type2 = streamId2.polarDataType()
            if type1 == type2 {
                return streamId1.polarDeviceId() < streamId2.polarDeviceId()
            }
            if type1 == .ecg { //ecg goes first
                return true
            }
            if type1 == .acc { //acc goes last
                return false
            }
            if type1 == .ppg {
                if type2 == .ecg { //ppg after ecg
                    return false
                } else if type2 == .acc { //and before acc
                    return true
                }
            }
            return false
        }
    }
    
    func ecgDataStreamId() -> String? {
        for streamId in segmentsByStreamId.keys {
            if streamId.hasSuffix("ecg") {
                return streamId
            }
        }
        return nil
    }
    
    func mainStreamId() -> String? {
        ecgDataStreamId() ?? ppgDataStreamId() ?? allStreams().first ?? nil
    }
    
    func ppgDataStreamId() -> String? {
        for streamId in segmentsByStreamId.keys {
            if streamId.hasSuffix("ppg") {
                return streamId
            }
        }
        return nil
    }
    
    var maxValues:Int {
        var result = 0
        for streamId in segmentsByStreamId.keys {
            result = max(numValues(of: streamId), result)
        }
        return result
    }
    
    var recordedDuration:TimeInterval { //slightly incorrect as first timestamp is the end of first batch of samples
        let duration = lastTimestamp - firstTimestamp
        return Double(duration) / ECGData.timestampToSeconds
    }
    
    
    var totalSamples:Int {
        segments.map(\.numSamples).reduce(0, +)
    }
    
    func samplesPerSecond(of stream:String) -> CGFloat {
        let segmentsCount = segmentsByStreamId[stream]?.count ?? 0
        if segmentsCount == 0 {
            return 0
        }
        var result = segmentsByStreamId[stream]!.last!.samplesPerSecond
        if result == 0 && segmentsCount > 1 {
            result = segmentsByStreamId[stream]![segmentsCount - 1].samplesPerSecond
        }
        return result
    }
    
    func numValues(of stream:String) -> Int {
        guard segmentsByStreamId[stream]?.count ?? 0 > 0 else { return 0 }
        let offset = offsetsIntoStreamsInSamples[stream] ?? 0
        return offset + segmentsByStreamId[stream]!.map({$0.numSamples}).reduce(0, +)
    }
    
    var numTimestamps: Int {
        segments.map({$0.timestamps.count}).reduce(0, +)
    }
    
    /// Estimates the offset in `targetStream` recorded at the same moment as `sourceOffset`
    /// in `sourceStream`, going through timestamps.
    ///
    /// Offsets use the same space as `numValues(of:)` / `getData(of:from:to:)`
    /// (they include `offsetsIntoStreamsInSamples`). Returns nil if either stream has no
    /// loaded segments or no known sample rate. The result is clamped to `0...numValues(of:)`.
    func estimatedSampleOffset(in targetStream: String, forOffset sourceOffset: Int, of sourceStream: String) -> Int? {
 
        // Flattens a stream's segments into batches with global sample ranges and the timestamp
        // of their first sample. ECG batch timestamps mark the *last* sample of a batch,
        // ppg/acc mark the *first*.
        func batches(of stream: String) -> [(start: Int, end: Int, t0: Int64, ns: Double)] {
            let isEcg = stream.hasSuffix("ecg")
            let fallbackRate = Double(samplesPerSecond(of: stream))
            var result = [(start: Int, end: Int, t0: Int64, ns: Double)]()
            var base = offsetsIntoStreamsInSamples[stream] ?? 0
            for segment in segmentsByStreamId[stream] ?? [] {
                let rate = segment.samplesPerSecond > 0 ? segment.samplesPerSecond : fallbackRate
                if rate > 0 && segment.timestamps.count == segment.indices.count {
                    let ns = ECGData.timestampToSeconds / rate
                    for (b, timestamp) in segment.timestamps.enumerated() {
                        let start = base + (b == 0 ? 0 : segment.indices[b - 1])
                        let end = base + segment.indices[b]
                        let lead = isEcg ? Int64((Double(end - start - 1) * ns).rounded()) : 0
                        result.append((start, end, Int64(timestamp) - lead, ns))
                    }
                }
                base += segment.numSamples
            }
            return result
        }
 
        let source = batches(of: sourceStream)
        let target = batches(of: targetStream)
        guard let lastSourceBatch = source.last, !target.isEmpty else { return nil }
 
        // source offset -> timestamp (extrapolates outside the recording)
        let sb = source.first { $0.end > sourceOffset } ?? lastSourceBatch
        let time = sb.t0 + Int64((Double(sourceOffset - sb.start) * sb.ns).rounded())
 
        // timestamp -> target offset
        let i = target.lastIndex { $0.t0 <= time } ?? 0
        let tb = target[i]
        var offset = Double(tb.start) + Double(time - tb.t0) / tb.ns
        if i < target.count - 1 { offset = min(offset, Double(tb.end)) } // time is in a gap: snap to the boundary
 
        return min(max(Int(offset.rounded()), 0), numValues(of: targetStream))
    }
    
    func getData(_ range:Range<Int>, of streamId:String) -> [Int32] {
        return getData(of:streamId, from: range.lowerBound, to: range.upperBound)
    }
    
    func getData(of streamId:String, from:Int, to:Int) -> [Int32] {
        var result = [Int32]()
        let offsetAdjustedFrom = from - (offsetsIntoStreamsInSamples[streamId] ?? 0)
        let offsetAdjustedTo = to - (offsetsIntoStreamsInSamples[streamId] ?? 0)
        if offsetAdjustedTo < 0 {
            return [Int32](repeating: 0, count: offsetAdjustedTo - offsetAdjustedFrom)
        }
        
        if offsetAdjustedFrom < offsetAdjustedTo {
            let (fromSegment, fromIndex) = getSegmentAndOffset(of:streamId, for: max(0, offsetAdjustedFrom))
            let (toSegment, toIndex) = getSegmentAndOffset(of:streamId, for: min(numValues(of: streamId), offsetAdjustedTo))
            if let relevantSegments = segmentsByStreamId[streamId] {
                for sIdx in fromSegment...toSegment {
                    var range:Range<Int>!
                    if fromSegment != toSegment {
                        if sIdx == fromSegment {
                            range = fromIndex..<relevantSegments[fromSegment].numSamples
                        } else if sIdx == toSegment {
                            range = 0..<toIndex
                        } else {
                            range = 0..<relevantSegments[sIdx].numSamples
                        }
                    } else {
                        range = fromIndex..<toIndex
                    }
                    for idx in range {
                        result.append(relevantSegments[sIdx].samples[idx])
                    }
                }
            }
        }
        
        if offsetAdjustedFrom < 0 {
            result = [Int32](repeating: 0, count: -offsetAdjustedFrom) + result
        }
        return result
    }
    
    func getRelativePosition(of timestamp:UInt64) -> Double {
        let span = self.lastTimestamp - self.firstTimestamp
        assert(span > 0)
        let relative = timestamp - self.firstTimestamp
        return Double(relative) / Double(span)
    }
    
    func getSampleNumberAt(timestamp:UInt64, in streamId:String) -> Int {
        if timestamp < self.firstTimestamp || timestamp >= self.lastTimestamp {
            return -1
        }
        
        guard let streamSegments = segmentsByStreamId[streamId] else { return -1 }
        
        var sum = 0
        for i in 0..<streamSegments.count {
            let segment = streamSegments[i]
            if timestamp >= segment.lastTimestamp {
                sum += segment.numSamples
                continue
            } else {
                let lastSegmentSampleIndex = segment.nearestSampleIndexFor(timestamp: timestamp)
                return sum + lastSegmentSampleIndex
            }
        }
        return -1
    }
    
    func getSegmentAndOffset(of streamId:String, for globalOffset:Int) -> (Int, Int) {
        guard let relevantSegments = segmentsByStreamId[streamId] else { return (0, 0) }
        var sum = 0
        for i in 0 ..< relevantSegments.count {
            let segment = relevantSegments[i]
            if globalOffset < (sum + segment.numSamples) {
                return (i, globalOffset - sum)
            }
            sum += segment.numSamples
        }
        return (max(0, relevantSegments.count - 1), relevantSegments.last?.numSamples ?? 0)
    }
    
    func loadAllSegments() {
        let pathPrefix = URL.documentsDirectory()
        segments.forEach { $0.loadFromFile(basePath:pathPrefix) }
        segments.removeAll { $0.saved != true }
        
        for (streamId, streamSegments) in segmentsByStreamId {
            guard   let offsetInTimestamps = offsetsIntoStreamsInTimestamps[streamId],
                    let segment = streamSegments.first,
                        segment.firstTimestamp > 0 else { continue }
            
            let offsetInSeconds = Double(offsetInTimestamps) / ECGData.timestampToSeconds
            let offsetInSamples = Int(offsetInSeconds * samplesPerSecond(of: streamId))
            //print("\(streamId) ~~~ \(Double(offsetInTimestamps)) !!! \(samplesPerSecond(of: streamId)) @@@ \(offsetInSamples)")
            offsetsIntoStreamsInSamples[streamId] = offsetInSamples
        }
    }
    
    
    class func readFromFile(file:URL) throws -> ECGData? {
        let fileData = try Data(contentsOf: file.appendingPathComponent(ECGData.infoFilename, conformingTo: .data))
        let data = try JSONDecoder().decode(ECGData.self, from: fileData)
        data.isLive = false
        return data
    }
    
    class func readFromLegacyFile(file:URL) -> ECGData? {
        print("reading \(file)")
        
        do {
            let handle = try FileHandle(forReadingFrom: file)
            
            let tsLengthData = handle.readData(ofLength: MemoryLayout<Int>.size)
            let tsLength = tsLengthData.withUnsafeBytes { $0.load(as: Int.self) }
            let tsData = handle.readData(ofLength: tsLength)
            
            let ixLengthData = handle.readData(ofLength: MemoryLayout<Int>.size)
            let ixLength = ixLengthData.withUnsafeBytes { $0.load(as: Int.self) }
            let ixData = handle.readData(ofLength: ixLength)
            
            let sdLengthData = handle.readData(ofLength: MemoryLayout<Int>.size)
            let sdLength = sdLengthData.withUnsafeBytes { $0.load(as: Int.self) }
            let sdData = handle.readData(ofLength: sdLength)
            
            let result = ECGData()
            let segment = ECGDataFile()
            
            do {
                let classes = [NSArray.self, NSNumber.self]
                
                let timestampsArray = try NSKeyedUnarchiver.unarchivedObject(ofClasses: classes, from: tsData) as? [NSNumber] ?? []
                segment.timestamps = timestampsArray.map { $0.uint64Value }
                
                let indicesArray = try NSKeyedUnarchiver.unarchivedObject(ofClasses: classes, from: ixData) as? [NSNumber] ?? []
                segment.indices = indicesArray.map { $0.intValue }
                
                let samplesArray = try NSKeyedUnarchiver.unarchivedObject(ofClasses: classes, from: sdData) as? [NSNumber] ?? []
                segment.samples = samplesArray.map { $0.int32Value }
            } catch let err {
                print("could not deserialize data \(err)")
            }
            result.segments.append(segment)
            result.isLive = false
            try? result.startDate = file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? Date()
            return result
            
        } catch let err {
            print("\(err)")
            return nil
        }
    }
    
    func saveToFile(writeSegmentsToDisk writeSegments:Bool = true) {
        if totalSamples < 10 {
            print("Not saving at this time as there aren't enough samples")
            return
        }
        
        let rootUrl = URL.documentURL(documentName)
        let url = rootUrl.appendingPathComponent(ECGData.infoFilename, conformingTo: .data)
        print("Saving to \(url.path)")
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        do {
            var isDirectory:ObjCBool = false
            if !FileManager.default.fileExists(atPath: rootUrl.path, isDirectory: &isDirectory) || !(isDirectory.boolValue) {
                try? FileManager.default.removeItem(at: rootUrl)
                try FileManager.default.createDirectory(at: rootUrl, withIntermediateDirectories: true)
            }
            try? FileManager.default.removeItem(at: url)
            let data = try encoder.encode(self)
            try data.write(to:url)
            
            if writeSegments {
                for segment in segments {
                    segment.dumpToFile()
                }
            }
        } catch {
            print("could not \(error)")
        }
    }
    
    
}
