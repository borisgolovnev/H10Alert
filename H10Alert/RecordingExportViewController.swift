//
//  RecordingExportViewController.swift
//  H10ECG
//
//  Created by Boris Golovnev on 21/09/2022.
//

import UIKit

public enum RecordingExportFormat {
    case pdf
    case csv
    case zip
    case gif
}

class RecordingExportViewController: UINavigationController {
    
    static var didExport = false
    
    var offset = 0
    var data:ECGData!
    var analysis:ECGAnalyserAnalysis? = nil
    var streamIds:[String] = []
    var format:RecordingExportFormat = .pdf
    var range = 0..<1
    var eventsOnly = false
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
    }
    
    func setRangeForWholeRecording() {
        if let streamId = streamIds.first {
            range = 0..<data.numValues(of: streamId)
        } else if let mainStreamId = data.mainStreamId() {
            range = 0..<data.numValues(of: mainStreamId)
        }
    }
    
    func setRangeForVisiblePart() {
        if let mainStreamId = data.mainStreamId() {
            let fifteenSeconds = Int(15.0 * data.samplesPerSecond(of: mainStreamId))
            let left = max(0, offset - fifteenSeconds)
            let right = min(data.numValues(of: mainStreamId), left + fifteenSeconds * 2 - 1)
            let dataStride = mainStreamId.polarDataType().stride
            range = (left / dataStride * dataStride)..<(right / dataStride * dataStride)
        }
    }
    
}
