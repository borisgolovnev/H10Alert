//
//  ECGDataExporter.swift
//  H10ECG
//
//  Created by Boris Golovnev on 20/09/2022.
//

import Foundation

enum AccelerometerDisplayStyle {
    case xyz
    case motionAndPose
}

enum H10BodyPose: String {
    case back = "Laying on back"
    case stomach = "Laying on stomach"
    case rightTilt = "Right tilt"
    case rightSide = "Laying on right side"
    case leftTilt = "Left tilt"
    case leftSide = "Laying on left side"
    case standing = "Standing"
    case unknown = "Unknown/other"
}

protocol ECGExporterDelegate : AnyObject {
    func dataExporterDidFinish(dataUrl:URL?)
    func dataExporterIsExporting(progress:Double)
}

class ECGDataExporter {
    
    static let df:DateFormatter = {
        let result = DateFormatter()
        result.locale = Locale(identifier: "en_US_POSIX")
        result.dateFormat = "yyyyMMdd'T'HHmmss"
        return result
    }()
    
    static let dfFull:DateFormatter = {
        let result = DateFormatter()
        result.locale = Locale.current
        result.dateStyle = .medium
        result.timeStyle = .medium
        return result
    }()
    
    let data:ECGData
    let dataStream:String
    var dataSlice:[Int32]!
    var date = Date()
    
    var combineStreams = false
    var withNotes = false
    var notesOnly = false
    var analysis:ECGAnalyserAnalysis? = nil
    
    var shouldCancel = false
    
    var range:Range<Int>! {
        didSet {
            updateParams()
        }
    }
    
    var exportInfo = ""
    var progress = 0.0
    var outputURL:URL? = nil
    weak var delegate:ECGExporterDelegate?
    
    var filename:String {
        let dateString = ECGDataExporter.df.string(from: date)
        return "ECG "+dateString
    }
    
    init(data: ECGData, streamId:String) {
        self.data = data
        self.range = 0..<data.numValues(of: streamId)
        self.dataStream = streamId
    }
    
    func updateParams() {
        self.date = data.startDate.addingTimeInterval(Double(range.lowerBound) / data.samplesPerSecond(of: dataStream))
    }
    
    func startExport() {
        updateParams()
        DispatchQueue.global(qos: .userInitiated).async {
            self.doExport()
        }
    }
    
    func doExport() {
        outputURL = URL(fileURLWithPath: NSTemporaryDirectory().appending(filename))
        dataSlice = data.getData(range, of: dataStream)
        guard let outputURL = outputURL,
              dataSlice.count > 1
        else { return }
        try? FileManager.default.removeItem(at: outputURL)
    }
    
}
